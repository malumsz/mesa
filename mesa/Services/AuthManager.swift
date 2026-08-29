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

/// Mantém o estado da conta sincronizado entre o Supabase e o SwiftUI.
@MainActor
final class AuthManager: ObservableObject {
    @Published private(set) var state: AuthenticationState = .checkingSession

    private let client: SupabaseClient
    private var authStateTask: Task<Void, Never>?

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

    func signIn(email: String, password: String) async throws {
        try await client.auth.signIn(email: email, password: password)
    }

    func signUp(email: String, password: String) async throws -> SignUpResult {
        let response = try await client.auth.signUp(
            email: email,
            password: password,
            redirectTo: SupabaseService.authCallbackURL
        )
        return response.session == nil ? .emailConfirmationRequired : .signedIn
    }

    /// Entrega ao Supabase links de confirmação, recuperação e login abertos pelo iOS.
    func handleOpenURL(_ url: URL) {
        guard url.scheme == SupabaseService.authCallbackURL.scheme else { return }
        client.auth.handle(url)
    }

    private func observeAuthenticationChanges() {
        authStateTask = Task { [weak self, client] in
            for await (_, session) in client.auth.authStateChanges {
                guard !Task.isCancelled else { return }

                if let user = session?.user {
                    self?.state = .signedIn(user)
                } else {
                    self?.state = .signedOut
                }
            }
        }
    }

    deinit {
        authStateTask?.cancel()
    }
}
