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

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 22) {
                Text("Configurações")
                    .font(.largeTitle.bold())
                    .foregroundStyle(Color.appTextPrimary)

                accountCard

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

                settingsSection("Dados e importação") {
                    storageRow

                    divider

                    infoRow(
                        icon: "sparkles",
                        title: "Importação com IA",
                        detail: "Plano gratuito"
                    )
                }

                settingsSection("Ajuda") {
                    infoRow(icon: "questionmark.circle", title: "Ajuda e suporte", detail: "Em breve")
                    divider
                    versionRow
                }

                Text("As receitas ficam salvas localmente neste aparelho. A sincronização de conta será adicionada junto ao sistema de login.")
                    .font(.footnote)
                    .foregroundStyle(Color.appTextSecondary)
                    .padding(.horizontal, 4)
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
    }

    private var accountCard: some View {
        Button {
            guard !authManager.isAuthenticated else { return }
            isShowingAuthentication = true
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "person.crop.circle.fill")
                    .font(.system(size: 42))
                    .foregroundStyle(Color.appAccent)

                VStack(alignment: .leading, spacing: 3) {
                    Text("Sua conta")
                        .font(.headline)
                        .foregroundStyle(Color.appTextPrimary)
                    accountSubtitle
                        .font(.subheadline)
                        .foregroundStyle(Color.appTextSecondary)
                }

                Spacer()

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
        case .signedOut:
            Image(systemName: "chevron.right")
                .font(.caption.bold())
                .foregroundStyle(Color.appTextSecondary)
        case .signedIn:
            Text("Conectada")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.appAccent)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color.appAccent.opacity(0.12)))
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
            Spacer()
            Picker(title, selection: selection) {
                ForEach(options, id: \.value) { option in
                    Text(option.title).tag(option.value)
                }
            }
            .labelsHidden()
            .tint(Color.appAccent)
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
}

#Preview {
    SettingsView()
        .environmentObject(RecipeStore())
        .environmentObject(AuthManager())
}
