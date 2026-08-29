import SwiftUI
import SwiftData

@main
struct MesaApp: App {
    private let modelContainer: ModelContainer
    @StateObject private var store: RecipeStore
    @StateObject private var authManager: AuthManager
    @AppStorage("appAppearance") private var appAppearance = AppAppearance.system.rawValue
    @AppStorage("appLanguage") private var appLanguage = AppLanguage.portugueseBrazil.rawValue

    init() {
        do {
            let container = try ModelContainer(
                for: Recipe.self, Ingredient.self, InstructionStep.self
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
                .modelContainer(modelContainer)
                .preferredColorScheme(AppAppearance(rawValue: appAppearance)?.colorScheme)
                .environment(\.locale, Locale(identifier: appLanguage))
                .id(appLanguage)
                .onOpenURL { url in
                    authManager.handleOpenURL(url)
                }
        }
    }
}
