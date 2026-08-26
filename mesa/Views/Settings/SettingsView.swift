import SwiftUI

enum AppLanguage: String, CaseIterable, Identifiable {
    case portugueseBrazil = "pt-BR"
    case english = "en"

    var id: String { rawValue }
    var title: String {
        switch self {
        case .portugueseBrazil: "Português (Brasil)"
        case .english: "English"
        }
    }
}

enum AppAppearance: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }
    var title: String {
        switch self {
        case .system: "Sistema"
        case .light: "Claro"
        case .dark: "Escuro"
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
    @AppStorage("appLanguage") private var appLanguage = AppLanguage.portugueseBrazil.rawValue
    @AppStorage("appAppearance") private var appAppearance = AppAppearance.system.rawValue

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
                    infoRow(
                        icon: "externaldrive",
                        title: "Armazenamento",
                        detail: "\(store.recipes.count) receita\(store.recipes.count == 1 ? "" : "s") neste aparelho"
                    )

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
                    infoRow(icon: "info.circle", title: "Sobre o Mesa", detail: appVersion)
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
    }

    private var accountCard: some View {
        HStack(spacing: 14) {
            Image(systemName: "person.crop.circle.fill")
                .font(.system(size: 42))
                .foregroundStyle(Color.appAccent)

            VStack(alignment: .leading, spacing: 3) {
                Text("Sua conta")
                    .font(.headline)
                    .foregroundStyle(Color.appTextPrimary)
                Text("Entre ou crie uma conta")
                    .font(.subheadline)
                    .foregroundStyle(Color.appTextSecondary)
            }

            Spacer()

            Text("Em breve")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.appAccent)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color.appAccent.opacity(0.12)))
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 22).fill(Color.appSurface))
    }

    private func settingsSection<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title.uppercased())
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.appTextSecondary)
                .padding(.leading, 4)

            VStack(spacing: 0) { content() }
                .padding(.horizontal, 16)
                .background(RoundedRectangle(cornerRadius: 20).fill(Color.appSurface))
        }
    }

    private func menuRow(
        icon: String,
        title: String,
        selection: Binding<String>,
        options: [(value: String, title: String)]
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

    private func infoRow(icon: String, title: String, detail: String) -> some View {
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
        return "Versão \(version ?? "1.0")"
    }
}

#Preview {
    SettingsView()
        .environmentObject(RecipeStore())
}
