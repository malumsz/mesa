import Foundation
import Combine
import Supabase

/// Estados de autenticação que a interface do Mesa precisa conhecer.
enum AuthenticationState {
    /// O Supabase ainda está verificando se existe uma sessão salva no aparelho.
    case checkingSession

    /// Não existe uma conta conectada neste aparelho.
    case signedOut

    /// Existe uma sessão válida ou em processo de renovação para este usuário.
    case signedIn(User)
}

enum SignUpResult {
    case signedIn
    case emailConfirmationRequired
}

enum AuthCallbackNotice: Equatable {
    case emailConfirmed
    case confirmationFailed
    case passwordResetFailed
}

/// Mantém o estado da conta sincronizado entre o Supabase e o SwiftUI.
@MainActor
final class AuthManager: ObservableObject {
    @Published private(set) var state: AuthenticationState = .checkingSession
    @Published private(set) var callbackNotice: AuthCallbackNotice?
    @Published private(set) var isPasswordResetReady = false
    @Published private(set) var displayName: String?

    private let client: SupabaseClient
    private var authStateTask: Task<Void, Never>?
    private var lastSyncedProfileUserID: UUID?
    private let passwordRecoveryKey = "pendingPasswordRecovery"

    init(client: SupabaseClient? = nil) {
        self.client = client ?? SupabaseService.client
        observeAuthenticationChanges()
    }

    var currentUser: User? {
        guard case .signedIn(let user) = state else { return nil }
        return user
    }

    var isAuthenticated: Bool {
        currentUser != nil
    }

    var avatarConfiguration: AvatarConfiguration? {
        guard let user = currentUser else { return nil }
        return avatarConfiguration(for: user)
    }

    private func avatarConfiguration(for user: User) -> AvatarConfiguration {
        let configuration = AvatarConfiguration.defaultConfiguration(userID: user.id.uuidString)
        return AvatarConfiguration(
            seed: user.userMetadata["avatar_seed"]?.stringValue ?? configuration.seed,
            hair: validMetadata("avatar_hair", in: AvatarConfiguration.hairOptions, user: user) ?? configuration.hair,
            eyes: validMetadata("avatar_eyes", in: AvatarConfiguration.eyesOptions, user: user) ?? configuration.eyes,
            eyebrows: validMetadata("avatar_eyebrows", in: AvatarConfiguration.eyebrowsOptions, user: user) ?? configuration.eyebrows,
            mouth: validMetadata("avatar_mouth", in: AvatarConfiguration.mouthOptions, user: user) ?? configuration.mouth,
            nose: validMetadata("avatar_nose", in: AvatarConfiguration.noseOptions, user: user) ?? configuration.nose,
            head: validMetadata("avatar_head", in: AvatarConfiguration.headOptions, user: user) ?? configuration.head,
            glasses: optionalMetadata("avatar_glasses", in: AvatarConfiguration.glassesOptions, user: user),
            earrings: optionalMetadata("avatar_earrings", in: AvatarConfiguration.earringsOptions, user: user),
            beard: optionalMetadata("avatar_beard", in: AvatarConfiguration.beardOptions, user: user),
            hasFreckles: user.userMetadata["avatar_freckles"]?.boolValue ?? false,
            hasHairAccessory: user.userMetadata["avatar_hair_accessory"]?.boolValue ?? false
        )
    }

    func signIn(email: String, password: String) async throws {
        try await client.auth.signIn(email: email, password: password)
        UserDefaults.standard.removeObject(forKey: passwordRecoveryKey)
    }

    func requestPasswordReset(email: String) async throws {
        try await client.auth.resetPasswordForEmail(
            email,
            redirectTo: SupabaseService.passwordRecoveryURL
        )
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: passwordRecoveryKey)
    }

    func updateRecoveredPassword(_ password: String) async throws {
        guard isPasswordResetReady else { throw CocoaError(.userCancelled) }
        _ = try await client.auth.update(user: UserAttributes(password: password))
    }

    func finishPasswordRecovery() {
        isPasswordResetReady = false
    }

    func cancelPasswordRecovery() async {
        isPasswordResetReady = false
        try? await client.auth.signOut(scope: .local)
    }

    func signUp(email: String, password: String, displayName: String, language: String) async throws -> SignUpResult {
        let response = try await client.auth.signUp(
            email: email,
            password: password,
            data: [
                "display_name": .string(displayName),
                "language": .string(language)
            ],
            redirectTo: SupabaseService.emailConfirmationURL
        )
        return response.session == nil ? .emailConfirmationRequired : .signedIn
    }

    /// Encerra somente a sessão deste aparelho.
    func signOut() async throws {
        try await client.auth.signOut(scope: .local)
    }

    /// Salva somente os parâmetros necessários para reconstruir o avatar.
    func updateAvatar(_ configuration: AvatarConfiguration) async throws {
        let updatedUser = try await client.auth.update(
            user: UserAttributes(data: [
                "avatar_provider": .string("dicebear"),
                "avatar_style": .string(AvatarConfiguration.style),
                "avatar_preset": .string(AvatarConfiguration.preset),
                "avatar_seed": .string(configuration.seed),
                "avatar_hair": .string(configuration.hair),
                "avatar_eyes": .string(configuration.eyes),
                "avatar_eyebrows": .string(configuration.eyebrows),
                "avatar_mouth": .string(configuration.mouth),
                "avatar_nose": .string(configuration.nose),
                "avatar_head": .string(configuration.head),
                "avatar_glasses": .string(configuration.glasses ?? ""),
                "avatar_earrings": .string(configuration.earrings ?? ""),
                "avatar_beard": .string(configuration.beard ?? ""),
                "avatar_freckles": .bool(configuration.hasFreckles),
                "avatar_hair_accessory": .bool(configuration.hasHairAccessory)
            ])
        )
        state = .signedIn(updatedUser)
        try await ProfileService.upsert(
            userID: updatedUser.id,
            avatar: configuration,
            client: client
        )
        lastSyncedProfileUserID = updatedUser.id
    }

    func updateDisplayName(_ name: String) async throws {
        guard let user = currentUser else { return }
        let normalizedName = name.trimmingCharacters(in: .whitespacesAndNewlines)

        let updatedUser = try await client.auth.update(
            user: UserAttributes(data: ["display_name": .string(normalizedName)])
        )
        try await ProfileService.updateDisplayName(
            normalizedName,
            userID: user.id,
            client: client
        )
        state = .signedIn(updatedUser)
        displayName = normalizedName
    }

    private func validMetadata(_ key: String, in options: [String], user: User) -> String? {
        guard let value = user.userMetadata[key]?.stringValue,
              options.contains(value) else { return nil }
        return value
    }

    private func optionalMetadata(_ key: String, in options: [String], user: User) -> String? {
        validMetadata(key, in: options, user: user)
    }

    /// Entrega ao Supabase links de confirmação, recuperação e login abertos pelo iOS.
    func handleOpenURL(_ url: URL) {
        guard url.scheme == SupabaseService.appCallbackURL.scheme,
              url.host == SupabaseService.appCallbackURL.host else { return }

        let parameters = callbackParameters(from: url)
        let hasError = parameters["error"] != nil || parameters["error_code"] != nil
        let requestedAt = UserDefaults.standard.double(forKey: passwordRecoveryKey)
        let recentRecoveryRequest = requestedAt > 0
            && Date().timeIntervalSince1970 - requestedAt < 60 * 60
        let isRecovery = url.fragment == "recovery"
            || parameters["type"] == "recovery"
            || (hasError && recentRecoveryRequest)
        if hasError {
            callbackNotice = isRecovery ? .passwordResetFailed : .confirmationFailed
            if isRecovery { UserDefaults.standard.removeObject(forKey: passwordRecoveryKey) }
            return
        }

        if isRecovery, parameters["code"] != nil || parameters["access_token"] != nil {
            Task {
                do {
                    _ = try await client.auth.session(from: url)
                    UserDefaults.standard.removeObject(forKey: passwordRecoveryKey)
                    isPasswordResetReady = true
                } catch {
                    UserDefaults.standard.removeObject(forKey: passwordRecoveryKey)
                    callbackNotice = .passwordResetFailed
                }
            }
            return
        }
        client.auth.handle(url)
        callbackNotice = .emailConfirmed
    }

    func dismissCallbackNotice() {
        callbackNotice = nil
    }

    private func callbackParameters(from url: URL) -> [String: String] {
        var parameters: [String: String] = [:]

        if let components = URLComponents(url: url, resolvingAgainstBaseURL: false) {
            for item in components.queryItems ?? [] {
                parameters[item.name] = item.value
            }

            if let fragment = components.fragment,
               let fragmentComponents = URLComponents(string: "?\(fragment)") {
                for item in fragmentComponents.queryItems ?? [] {
                    parameters[item.name] = item.value
                }
            }
        }

        return parameters
    }

    private func observeAuthenticationChanges() {
        authStateTask = Task { [weak self, client] in
            for await (_, session) in client.auth.authStateChanges {
                guard !Task.isCancelled else { return }

                if let user = session?.user {
                    self?.state = .signedIn(user)
                    self?.displayName = user.userMetadata["display_name"]?.stringValue
                    if self?.lastSyncedProfileUserID != user.id {
                        do {
                            try await ProfileService.upsert(
                                userID: user.id,
                                avatar: self?.avatarConfiguration(for: user)
                                    ?? AvatarConfiguration.defaultConfiguration(userID: user.id.uuidString),
                                client: client
                            )
                            self?.displayName = try await ProfileService.fetchDisplayName(
                                userID: user.id,
                                client: client
                            ) ?? self?.displayName
                            self?.lastSyncedProfileUserID = user.id
                        } catch {
                            print("[AuthManager] Não foi possível sincronizar o perfil:", error)
                        }
                    }
                } else {
                    self?.state = .signedOut
                    self?.displayName = nil
                    self?.lastSyncedProfileUserID = nil
                }
            }
        }
    }

    deinit {
        authStateTask?.cancel()
    }
}
