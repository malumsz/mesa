import SwiftUI
import SwiftData

@main
struct MesaApp: App {
    private let modelContainer: ModelContainer
    @StateObject private var store: RecipeStore
    @AppStorage("appAppearance") private var appAppearance = AppAppearance.system.rawValue

    init() {
        do {
            let container = try ModelContainer(
                for: Recipe.self, Ingredient.self, InstructionStep.self
            )
            modelContainer = container
            _store = StateObject(wrappedValue: RecipeStore(modelContainer: container))
        } catch {
            fatalError("Não foi possível iniciar o banco local: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environmentObject(store)
                .modelContainer(modelContainer)
                .preferredColorScheme(AppAppearance(rawValue: appAppearance)?.colorScheme)
        }
    }
}
