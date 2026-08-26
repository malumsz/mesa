import Foundation
import Combine
import SwiftData

@MainActor
final class RecipeStore: ObservableObject {
    @Published var recipes: [Recipe]
    private let modelContainer: ModelContainer
    private let modelContext: ModelContext

    init(modelContainer: ModelContainer, previewRecipes: [Recipe]? = nil) {
        self.modelContainer = modelContainer
        self.modelContext = modelContainer.mainContext
        self.recipes = []

        if let previewRecipes {
            previewRecipes.forEach(modelContext.insert)
            saveContext()
            recipes = previewRecipes
            return
        }

        loadInitialRecipes()
    }

    /// Usado somente pelos previews do SwiftUI, com um banco temporário em memória.
    convenience init(recipes: [Recipe]? = nil) {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try! ModelContainer(
            for: Recipe.self, Ingredient.self, InstructionStep.self,
            configurations: configuration
        )
        self.init(modelContainer: container, previewRecipes: recipes ?? MockData.recipes)
    }

    func toggleFavorite(_ recipe: Recipe) {
        guard recipes.contains(where: { $0.id == recipe.id }) else { return }
        recipe.isFavorite.toggle()
        saveContext()
        objectWillChange.send()
    }

    func recipe(with id: UUID) -> Recipe? {
        recipes.first(where: { $0.id == id })
    }

    func delete(_ recipe: Recipe) {
        recipes.removeAll { $0.id == recipe.id }
        modelContext.delete(recipe)
        saveContext()
    }
    
    func update(_ recipe: Recipe) {
        if recipes.contains(where: { $0.id == recipe.id }) {
            saveContext()
            objectWillChange.send()
        }
    }

    /// Adiciona uma receita nova (criada manualmente ou importada) ao topo da lista.
    @discardableResult
    func add(_ recipe: Recipe) -> Bool {
        if containsImportedRecipe(from: recipe.source) {
            return false
        }

        modelContext.insert(recipe)
        recipes.insert(recipe, at: 0)
        saveContext()
        return true
    }

    /// Compara o identificador do vídeo, mesmo quando os formatos dos links são diferentes.
    func containsImportedRecipe(from sourceURL: String) -> Bool {
        guard let candidateID = Self.youtubeVideoID(from: sourceURL) else {
            return false
        }

        return recipes.contains { recipe in
            Self.youtubeVideoID(from: recipe.source) == candidateID
        }
    }

    // MARK: - Persistência local

    private static var defaultStorageURL: URL {
        let applicationSupport = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        )[0]
        return applicationSupport
            .appending(path: "Mesa", directoryHint: .isDirectory)
            .appending(path: "recipes.json", directoryHint: .notDirectory)
    }

    private func loadInitialRecipes() {
        do {
            let descriptor = FetchDescriptor<Recipe>(
                sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
            )
            recipes = try modelContext.fetch(descriptor)
        } catch {
            print("[RecipeStore] Não foi possível consultar o SwiftData:", error)
            recipes = []
        }

        guard recipes.isEmpty else { return }

        let initializationKey = "Mesa.didInitializeSwiftData"
        guard !UserDefaults.standard.bool(forKey: initializationKey) else { return }

        let initialRecipes = Self.loadLegacyRecipes() ?? MockData.recipes
        let migrationDate = Date()
        for (index, recipe) in initialRecipes.enumerated() {
            recipe.createdAt = migrationDate.addingTimeInterval(TimeInterval(-index))
        }
        initialRecipes.forEach(modelContext.insert)
        recipes = initialRecipes
        saveContext()
        UserDefaults.standard.set(true, forKey: initializationKey)
    }

    private static func loadLegacyRecipes() -> [Recipe]? {
        let url = defaultStorageURL
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }

        do {
            let data = try Data(contentsOf: url)
            return try JSONDecoder().decode([LegacyRecipe].self, from: data).map { $0.toSwiftData() }
        } catch {
            print("[RecipeStore] Não foi possível migrar o JSON antigo:", error)
            return nil
        }
    }

    private func saveContext() {
        do {
            try modelContext.save()
        } catch {
            print("[RecipeStore] Não foi possível salvar no SwiftData:", error)
        }
    }

    private static func youtubeVideoID(from value: String) -> String? {
        guard let components = URLComponents(string: value.trimmingCharacters(in: .whitespacesAndNewlines)),
              let host = components.host?.lowercased() else {
            return nil
        }

        if host == "youtu.be" {
            return components.path.split(separator: "/").first.map(String.init)
        }

        guard ["youtube.com", "www.youtube.com", "m.youtube.com"].contains(host) else {
            return nil
        }

        if let videoID = components.queryItems?.first(where: { $0.name == "v" })?.value,
           !videoID.isEmpty {
            return videoID
        }

        let pathParts = components.path.split(separator: "/").map(String.init)
        if pathParts.count >= 2, ["shorts", "embed"].contains(pathParts[0]) {
            return pathParts[1]
        }

        return nil
    }
}

private struct LegacyIngredient: Decodable {
    let id: UUID
    let amount: String
    let name: String
}

private struct LegacyInstructionStep: Decodable {
    let id: UUID
    let number: Int
    let text: String
}

private struct LegacyRecipe: Decodable {
    let id: UUID
    let title: String
    let summary: String
    let imageName: String
    let imageData: Data?
    let source: String
    let tags: [String]
    let prepTimeMinutes: Int
    let servings: Int
    let isFavorite: Bool
    let ingredients: [LegacyIngredient]
    let instructions: [LegacyInstructionStep]

    func toSwiftData() -> Recipe {
        let recipe = Recipe(
            id: id,
            title: title,
            summary: summary,
            imageName: imageName,
            source: source,
            tags: tags,
            prepTimeMinutes: prepTimeMinutes,
            servings: servings,
            isFavorite: isFavorite,
            ingredients: ingredients.map { Ingredient(id: $0.id, amount: $0.amount, name: $0.name) },
            instructions: instructions.map { InstructionStep(id: $0.id, number: $0.number, text: $0.text) }
        )
        recipe.imageData = imageData
        return recipe
    }
}
