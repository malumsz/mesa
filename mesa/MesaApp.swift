import SwiftUI
import SwiftData

@main
struct MesaApp: App {
    private let modelContainer: ModelContainer
    @StateObject private var store: RecipeStore
    @StateObject private var authManager: AuthManager
    @StateObject private var sharedImportInbox = SharedImportInbox()
    @StateObject private var recipeShareInbox = RecipeShareInbox()
    @AppStorage("appAppearance") private var appAppearance = AppAppearance.system.rawValue
    @AppStorage("appLanguage") private var appLanguage = AppLanguage.portugueseBrazil.rawValue

    init() {
        do {
            let container = try ModelContainer(
                for: Recipe.self, RecipeList.self, Ingredient.self, InstructionStep.self
            )
            modelContainer = container
            _store = StateObject(wrappedValue: RecipeStore(modelContainer: container))
            _authManager = StateObject(wrappedValue: AuthManager())
        } catch {
            fatalError("Não foi possível iniciar o banco local: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environmentObject(store)
                .environmentObject(authManager)
                .environmentObject(sharedImportInbox)
                .environmentObject(recipeShareInbox)
                .modelContainer(modelContainer)
                .preferredColorScheme(AppAppearance(rawValue: appAppearance)?.colorScheme)
                .environment(\.locale, Locale(identifier: appLanguage))
                .id(appLanguage)
                .onOpenURL { url in
                    if !sharedImportInbox.handle(url),
                       !recipeShareInbox.handle(url) {
                        authManager.handleOpenURL(url)
                    }
                }
                .alert(
                    callbackAlertTitle,
                    isPresented: Binding(
                        get: { authManager.callbackNotice != nil },
                        set: { if !$0 { authManager.dismissCallbackNotice() } }
                    )
                ) {
                    Button("OK") { authManager.dismissCallbackNotice() }
                } message: {
                    Text(callbackAlertMessage)
                }
        }
    }

    private var callbackAlertTitle: String {
        switch authManager.callbackNotice {
        case .emailConfirmed:
            return localized("E-mail confirmado!", fallback: "Email confirmed!")
        case .confirmationFailed:
            return localized("Não foi possível confirmar", fallback: "Unable to confirm")
        case nil:
            return ""
        }
    }

    private var callbackAlertMessage: String {
        switch authManager.callbackNotice {
        case .emailConfirmed:
            return localized(
                "Sua conta está pronta. Você já pode usar o Mesa.",
                fallback: "Your account is ready. You can now use Mesa."
            )
        case .confirmationFailed:
            return localized(
                "O link é inválido ou expirou. Solicite um novo e-mail de confirmação.",
                fallback: "This link is invalid or expired. Request a new confirmation email."
            )
        case nil:
            return ""
        }
    }

    private func localized(_ key: String, fallback: String) -> String {
        AppLocalization.string(key, defaultValue: fallback, locale: Locale(identifier: appLanguage))
    }
}
