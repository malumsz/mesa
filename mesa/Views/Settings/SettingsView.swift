import SwiftUI
import Supabase

enum AppLanguage: String, CaseIterable, Identifiable {
    case portugueseBrazil = "pt-BR"
    case english = "en"

    var id: String { rawValue }
    var title: LocalizedStringKey {
        switch self {
        case .portugueseBrazil: "language.portuguese_brazil"
        case .english: "language.english"
        }
    }
}

enum AppAppearance: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }
    var title: LocalizedStringKey {
        switch self {
        case .system: "appearance.system"
        case .light: "appearance.light"
        case .dark: "appearance.dark"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject private var store: RecipeStore
    @EnvironmentObject private var authManager: AuthManager
    @Environment(\.locale) private var locale
    @AppStorage("appLanguage") private var appLanguage = AppLanguage.portugueseBrazil.rawValue
    @AppStorage("appAppearance") private var appAppearance = AppAppearance.system.rawValue
    @State private var isShowingAuthentication = false
    @State private var isShowingProfileEditor = false
    @State private var isShowingSignOutConfirmation = false
    @State private var isShowingFeedback = false
    @State private var isSigningOut = false
    @State private var signOutError: String?

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 22) {
                Text("Configurações")
                    .font(.largeTitle.bold())
                    .foregroundStyle(Color.appTextPrimary)

                accountSection

                settingsSection("Preferências") {
                    menuRow(
                        icon: "globe",
                        title: "Idioma do app",
                        selection: $appLanguage,
                        options: AppLanguage.allCases.map { ($0.rawValue, $0.title) }
                    )

                    divider

                    menuRow(
                        icon: "circle.lefthalf.filled",
                        title: "Aparência",
                        selection: $appAppearance,
                        options: AppAppearance.allCases.map { ($0.rawValue, $0.title) }
                    )
                }

                settingsSection("Dados") {
                    storageRow
                }

                settingsSection("Ajuda") {
                    NavigationLink {
                        HelpSupportView()
                    } label: {
                        navigationRow(icon: "questionmark.circle", title: "Ajuda e suporte")
                    }
                    .buttonStyle(.plain)

                    divider

                    Button {
                        isShowingFeedback = true
                    } label: {
                        navigationRow(icon: "bubble.left.and.bubble.right", title: "Feedback e contato")
                    }
                    .buttonStyle(.plain)

                    divider
                    versionRow
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 120)
        }
        .background(Color.appBackground)
        .sheet(isPresented: $isShowingAuthentication) {
            AuthenticationView()
                .environmentObject(authManager)
                .environment(\.locale, Locale(identifier: appLanguage))
        }
        .sheet(isPresented: $isShowingProfileEditor) {
            ProfileEditorView()
                .environmentObject(authManager)
                .environment(\.locale, Locale(identifier: appLanguage))
        }
        .sheet(isPresented: $isShowingFeedback) {
            FeedbackContactView()
                .environment(\.locale, Locale(identifier: appLanguage))
                .presentationDetents([.medium])
                .presentationDragIndicator(.hidden)
                .presentationBackground(Color.appBackground)
        }
        .confirmationDialog(
            localized("Sair da conta?", fallback: "Sign out?"),
            isPresented: $isShowingSignOutConfirmation,
            titleVisibility: .visible
        ) {
            Button(localized("Sair", fallback: "Sign out"), role: .destructive) {
                Task { await signOut() }
            }
            Button(localized("Cancelar", fallback: "Cancel"), role: .cancel) {}
        } message: {
            Text(localized(
                "Você poderá entrar novamente com seu e-mail e senha.",
                fallback: "You can sign in again with your email and password."
            ))
        }
        .alert(
            localized("Não foi possível sair", fallback: "Unable to sign out"),
            isPresented: Binding(
                get: { signOutError != nil },
                set: { if !$0 { signOutError = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(signOutError ?? "")
        }
    }

    private var accountSection: some View {
        VStack(spacing: 10) {
            accountCard

            if authManager.isAuthenticated {
                Button {
                    isShowingSignOutConfirmation = true
                } label: {
                    HStack(spacing: 10) {
                        if isSigningOut {
                            ProgressView().tint(.red)
                        } else {
                            Image(systemName: "rectangle.portrait.and.arrow.right")
                        }

                        Text("Sair da conta")
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(RoundedRectangle(cornerRadius: 16).fill(Color.appSurface))
                }
                .buttonStyle(.plain)
                .disabled(isSigningOut)
            }
        }
    }

    private var accountCard: some View {
        Button {
            if authManager.isAuthenticated {
                isShowingProfileEditor = true
            } else {
                isShowingAuthentication = true
            }
        } label: {
            HStack(spacing: 14) {
                ProfileAvatarView(
                    configuration: authManager.avatarConfiguration,
                    size: 48
                )

                VStack(alignment: .leading, spacing: 3) {
                    Text(authManager.displayName ?? localized("Sua conta", fallback: "Your account"))
                        .font(.headline)
                        .foregroundStyle(Color.appTextPrimary)
                        .lineLimit(1)
                    accountSubtitle
                        .font(.subheadline)
                        .foregroundStyle(Color.appTextSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                Spacer(minLength: 8)

                accountStatus
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 22).fill(Color.appSurface))
    }

    @ViewBuilder
    private var accountSubtitle: some View {
        switch authManager.state {
        case .checkingSession:
            Text("Verificando sessão...")
        case .signedOut:
            Text("Entre ou crie uma conta")
        case .signedIn(let user):
            Text(user.email ?? AppLocalization.string("Conta conectada", defaultValue: "Connected account", locale: locale))
        }
    }

    @ViewBuilder
    private var accountStatus: some View {
        switch authManager.state {
        case .checkingSession:
            ProgressView().tint(Color.appAccent)
        case .signedOut, .signedIn:
            Image(systemName: "chevron.right")
                .font(.caption.bold())
                .foregroundStyle(Color.appTextSecondary)
        }
    }

    private func settingsSection<Content: View>(
        _ title: LocalizedStringKey,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.caption.weight(.semibold))
                .textCase(.uppercase)
                .foregroundStyle(Color.appTextSecondary)
                .padding(.leading, 4)

            VStack(spacing: 0) { content() }
                .padding(.horizontal, 16)
                .background(RoundedRectangle(cornerRadius: 20).fill(Color.appSurface))
        }
    }

    private func menuRow(
        icon: String,
        title: LocalizedStringKey,
        selection: Binding<String>,
        options: [(value: String, title: LocalizedStringKey)]
    ) -> some View {
        HStack(spacing: 12) {
            settingIcon(icon)

            Text(title)
                .foregroundStyle(Color.appTextPrimary)
                .lineLimit(1)
                .layoutPriority(1)

            Spacer(minLength: 8)

            Menu {
                Picker(title, selection: selection) {
                    ForEach(options, id: \.value) { option in
                        Text(option.title).tag(option.value)
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(options.first { $0.value == selection.wrappedValue }?.title ?? "")
                        .lineLimit(1)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption.weight(.semibold))
                }
                .foregroundStyle(Color.appAccent)
                .fixedSize()
            }
        }
        .padding(.vertical, 14)
    }

    private func infoRow(icon: String, title: LocalizedStringKey, detail: LocalizedStringKey) -> some View {
        HStack(spacing: 12) {
            settingIcon(icon)
            Text(title)
                .foregroundStyle(Color.appTextPrimary)
            Spacer()
            Text(detail)
                .font(.subheadline)
                .foregroundStyle(Color.appTextSecondary)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 14)
    }

    private func navigationRow(icon: String, title: LocalizedStringKey) -> some View {
        HStack(spacing: 12) {
            settingIcon(icon)
            Text(title)
                .foregroundStyle(Color.appTextPrimary)
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption.bold())
                .foregroundStyle(Color.appTextSecondary)
        }
        .contentShape(Rectangle())
        .padding(.vertical, 14)
    }

    private var versionRow: some View {
        HStack(spacing: 12) {
            settingIcon("info.circle")
            Text("Sobre o Mesa")
                .foregroundStyle(Color.appTextPrimary)
            Spacer()
            Text("Version \(appVersion)")
                .font(.subheadline)
                .foregroundStyle(Color.appTextSecondary)
        }
        .padding(.vertical, 14)
    }

    private var storageRow: some View {
        HStack(spacing: 12) {
            settingIcon("externaldrive")
            Text("Armazenamento")
                .foregroundStyle(Color.appTextPrimary)
            Spacer()
            if store.recipes.count == 1 {
                Text("1 recipe on this device")
                    .font(.subheadline)
                    .foregroundStyle(Color.appTextSecondary)
            } else {
                Text("\(store.recipes.count) recipes on this device")
                    .font(.subheadline)
                    .foregroundStyle(Color.appTextSecondary)
            }
        }
        .padding(.vertical, 14)
    }

    private func settingIcon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(Color.appAccent)
            .frame(width: 30, height: 30)
            .background(RoundedRectangle(cornerRadius: 9).fill(Color.appAccent.opacity(0.12)))
    }

    private var divider: some View {
        Divider().overlay(Color.appChip)
    }

    private var appVersion: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        return version ?? "1.0"
    }

    @MainActor
    private func signOut() async {
        isSigningOut = true
        defer { isSigningOut = false }

        do {
            try await authManager.signOut()
        } catch {
            signOutError = localized(
                "Verifique sua conexão e tente novamente.",
                fallback: "Check your connection and try again."
            )
        }
    }

    private func localized(_ key: String, fallback: String) -> String {
        AppLocalization.string(key, defaultValue: fallback, locale: locale)
    }
}

#Preview {
    SettingsView()
        .environmentObject(RecipeStore())
        .environmentObject(AuthManager())
}
