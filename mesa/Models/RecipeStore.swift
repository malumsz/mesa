import Foundation
import Combine
import SwiftData

enum RecipeSyncStatus: Equatable {
    case localOnly
    case syncing
    case synced(Date)
    case failed
}

@MainActor
final class RecipeStore: ObservableObject {
    @Published var recipes: [Recipe]
    @Published private(set) var lists: [RecipeList]
    @Published private(set) var syncStatus: RecipeSyncStatus = .localOnly
    private let modelContainer: ModelContainer
    private let modelContext: ModelContext
    private var connectedUserID: UUID?
    private var activeSyncOperations = 0
    private var syncEncounteredFailure = false

    init(modelContainer: ModelContainer, previewRecipes: [Recipe]? = nil) {
        self.modelContainer = modelContainer
        self.modelContext = modelContainer.mainContext
        self.recipes = []
        self.lists = []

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
            for: Recipe.self, RecipeList.self, Ingredient.self, InstructionStep.self,
            configurations: configuration
        )
        self.init(modelContainer: container, previewRecipes: recipes ?? MockData.recipes)
    }

    func toggleFavorite(_ recipe: Recipe) {
        guard recipes.contains(where: { $0.id == recipe.id }) else { return }
        recipe.isFavorite.toggle()
        recipe.updatedAt = Date()
        saveContext()
        objectWillChange.send()
        syncFavorite(recipe)
    }

    func recipe(with id: UUID) -> Recipe? {
        recipes.first(where: { $0.id == id })
    }

    func delete(_ recipe: Recipe) {
        let recipeID = recipe.id
        let authorID = recipe.authorID
        recipes.removeAll { $0.id == recipe.id }
        modelContext.delete(recipe)
        saveContext()
        syncDeletion(recipeID: recipeID, authorID: authorID)
    }
    
    func update(_ recipe: Recipe) {
        if recipes.contains(where: { $0.id == recipe.id }) {
            recipe.updatedAt = Date()
            saveContext()
            objectWillChange.send()
            syncRecipe(recipe)
        }
    }

    /// Adiciona uma receita nova (criada manualmente ou importada) ao topo da lista.
    @discardableResult
    func add(_ recipe: Recipe) -> Bool {
        if containsImportedRecipe(from: recipe.source) {
            return false
        }

        modelContext.insert(recipe)
        if let connectedUserID {
            recipe.authorID = connectedUserID
        }
        recipe.updatedAt = Date()
        recipes.insert(recipe, at: 0)
        saveContext()
        syncRecipe(recipe)
        return true
    }

    // MARK: - Listas

    /// Cria uma lista vazia. Nomes repetidos são evitados para não confundir a navegação.
    @discardableResult
    func createList(
        name: String,
        iconName: String = "folder.fill",
        colorHex: String = "#F58A1F"
    ) -> RecipeList? {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty,
              !lists.contains(where: {
                  $0.name.localizedCaseInsensitiveCompare(cleanName) == .orderedSame
              }) else { return nil }

        let list = RecipeList(
            name: cleanName,
            iconName: iconName,
            colorHex: colorHex,
            ownerID: connectedUserID
        )
        modelContext.insert(list)
        lists.append(list)
        saveContext()
        syncList(list)
        return list
    }

    @discardableResult
    func renameList(_ list: RecipeList, to name: String) -> Bool {
        updateList(list, name: name, iconName: list.iconName, colorHex: list.colorHex)
    }

    @discardableResult
    func updateList(
        _ list: RecipeList,
        name: String,
        iconName: String,
        colorHex: String
    ) -> Bool {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty,
              !lists.contains(where: {
                  $0.id != list.id &&
                  $0.name.localizedCaseInsensitiveCompare(cleanName) == .orderedSame
              }) else { return false }

        list.name = cleanName
        list.iconName = iconName
        list.colorHex = colorHex
        list.updatedAt = Date()
        saveContext()
        objectWillChange.send()
        syncList(list)
        return true
    }

    func deleteList(_ list: RecipeList) {
        let listID = list.id
        let ownerID = list.ownerID
        lists.removeAll { $0.id == list.id }
        modelContext.delete(list)
        saveContext()
        syncListDeletion(listID: listID, ownerID: ownerID)
    }

    func add(_ recipe: Recipe, to list: RecipeList) {
        guard !list.recipes.contains(where: { $0.id == recipe.id }) else { return }
        list.recipes.append(recipe)
        list.updatedAt = Date()
        saveContext()
        objectWillChange.send()
        syncList(list)
    }

    func remove(_ recipe: Recipe, from list: RecipeList) {
        list.recipes.removeAll { $0.id == recipe.id }
        list.updatedAt = Date()
        saveContext()
        objectWillChange.send()
        syncList(list)
    }

    func setRecipes(in list: RecipeList, recipeIDs: Set<UUID>) {
        let updatedRecipes = recipes.filter { recipeIDs.contains($0.id) }
        let currentIDs = Set(list.recipes.map(\.id))
        guard currentIDs != recipeIDs else { return }
        list.recipes = updatedRecipes
        list.updatedAt = Date()
        saveContext()
        objectWillChange.send()
        syncList(list)
    }

    // MARK: - Sincronização com a conta

    func connectAccount(userID: UUID) async {
        guard connectedUserID != userID || syncStatus == .failed else { return }
        connectedUserID = userID
        showCachedContentOwned(by: userID)
        beginSync()

        do {
            let cloudRecipes = try await RecipeCloudService.fetchCollection(userID: userID)
            let cloudByID = Dictionary(uniqueKeysWithValues: cloudRecipes.map { ($0.id, $0) })
            let accessibleRecipeIDs = Set(cloudByID.keys)

            // Uma receita de outra pessoa só aparece localmente quando o Supabase
            // confirma que esta conta a salvou.
            let allLocalRecipes = try modelContext.fetch(FetchDescriptor<Recipe>())
            recipes = allLocalRecipes.filter {
                $0.authorID == nil || accessibleRecipeIDs.contains($0.id)
            }

            for snapshot in cloudRecipes {
                if let localRecipe = recipe(with: snapshot.id) {
                    if snapshot.updatedAt > localRecipe.effectiveUpdatedAt {
                        apply(snapshot, to: localRecipe)
                    } else {
                        localRecipe.isFavorite = snapshot.isFavorite
                    }
                    applyAuthor(from: snapshot, to: localRecipe)
                } else {
                    let recipe = makeRecipe(from: snapshot)
                    modelContext.insert(recipe)
                    recipes.append(recipe)
                }
            }

            recipes.sort { $0.createdAt > $1.createdAt }
            saveContext()

            for recipe in recipes {
                if recipe.authorID == nil {
                    recipe.authorID = userID
                    try await RecipeCloudService.upsert(recipe, authorID: userID)
                } else if recipe.authorID == userID,
                          let cloud = cloudByID[recipe.id],
                          recipe.effectiveUpdatedAt > cloud.updatedAt {
                    try await RecipeCloudService.upsert(recipe, authorID: userID)
                } else if recipe.authorID == userID, cloudByID[recipe.id] == nil {
                    try await RecipeCloudService.upsert(recipe, authorID: userID)
                }
            }

            try await synchronizeLists(userID: userID)

            saveContext()
            finishSync(succeeded: true)
        } catch {
            print("[RecipeStore] Não foi possível sincronizar as receitas:", error)
            finishSync(succeeded: false)
        }
    }

    /// Recarrega a coleção depois de uma operação externa, como salvar por link.
    func refreshAccount(userID: UUID) async {
        connectedUserID = nil
        await connectAccount(userID: userID)
    }

    func disconnectAccount() {
        connectedUserID = nil
        activeSyncOperations = 0
        syncStatus = .localOnly
        showOnlyUnownedLocalContent()
    }

    private func showCachedContentOwned(by userID: UUID) {
        do {
            let allRecipes = try modelContext.fetch(FetchDescriptor<Recipe>())
            recipes = allRecipes.filter { $0.authorID == nil || $0.authorID == userID }
                .sorted { $0.createdAt > $1.createdAt }

            let allLists = try modelContext.fetch(FetchDescriptor<RecipeList>())
            lists = allLists.filter { $0.ownerID == nil || $0.ownerID == userID }
                .sorted { $0.createdAt < $1.createdAt }
        } catch {
            print("[RecipeStore] Não foi possível filtrar o conteúdo local da conta:", error)
            recipes = []
            lists = []
        }
    }

    private func showOnlyUnownedLocalContent() {
        do {
            let allRecipes = try modelContext.fetch(FetchDescriptor<Recipe>())
            recipes = allRecipes.filter { $0.authorID == nil }
                .sorted { $0.createdAt > $1.createdAt }

            let allLists = try modelContext.fetch(FetchDescriptor<RecipeList>())
            lists = allLists.filter { $0.ownerID == nil }
                .sorted { $0.createdAt < $1.createdAt }
        } catch {
            recipes = []
            lists = []
        }
    }

    private func syncRecipe(_ recipe: Recipe) {
        guard let userID = connectedUserID,
              recipe.authorID == nil || recipe.authorID == userID else { return }
        recipe.authorID = userID
        beginSync()

        Task { @MainActor [weak self] in
            do {
                try await RecipeCloudService.upsert(recipe, authorID: userID)
                self?.finishSync(succeeded: true)
            } catch {
                print("[RecipeStore] Não foi possível enviar a receita:", error)
                self?.finishSync(succeeded: false)
            }
        }
    }

    private func syncFavorite(_ recipe: Recipe) {
        guard let userID = connectedUserID else { return }
        beginSync()
        let recipeID = recipe.id
        let isFavorite = recipe.isFavorite

        Task { @MainActor [weak self] in
            do {
                try await RecipeCloudService.updateFavorite(
                    recipeID: recipeID,
                    isFavorite: isFavorite,
                    userID: userID
                )
                self?.finishSync(succeeded: true)
            } catch {
                print("[RecipeStore] Não foi possível sincronizar o favorito:", error)
                self?.finishSync(succeeded: false)
            }
        }
    }

    private func syncDeletion(recipeID: UUID, authorID: UUID?) {
        guard let userID = connectedUserID else { return }
        beginSync()

        Task { @MainActor [weak self] in
            do {
                try await RecipeCloudService.delete(
                    recipeID: recipeID,
                    authorID: authorID,
                    userID: userID
                )
                self?.finishSync(succeeded: true)
            } catch {
                print("[RecipeStore] Não foi possível excluir a receita na nuvem:", error)
                self?.finishSync(succeeded: false)
            }
        }
    }

    private func syncList(_ list: RecipeList) {
        guard let userID = connectedUserID,
              list.ownerID == nil || list.ownerID == userID else { return }
        list.ownerID = userID
        beginSync()

        Task { @MainActor [weak self] in
            do {
                try await RecipeListCloudService.upsert(list, ownerID: userID)
                self?.finishSync(succeeded: true)
            } catch {
                print("[RecipeStore] Não foi possível enviar a lista:", error)
                self?.finishSync(succeeded: false)
            }
        }
    }

    private func syncListDeletion(listID: UUID, ownerID: UUID?) {
        guard let userID = connectedUserID,
              ownerID == nil || ownerID == userID else { return }
        beginSync()

        Task { @MainActor [weak self] in
            do {
                try await RecipeListCloudService.delete(listID: listID, ownerID: userID)
                self?.finishSync(succeeded: true)
            } catch {
                print("[RecipeStore] Não foi possível excluir a lista na nuvem:", error)
                self?.finishSync(succeeded: false)
            }
        }
    }

    private func synchronizeLists(userID: UUID) async throws {
        let cloudLists = try await RecipeListCloudService.fetchLists(userID: userID)
        let cloudByID = Dictionary(uniqueKeysWithValues: cloudLists.map { ($0.id, $0) })

        for snapshot in cloudLists {
            if let localList = lists.first(where: { $0.id == snapshot.id }) {
                if snapshot.updatedAt > localList.updatedAt {
                    apply(snapshot, to: localList)
                } else if localList.updatedAt > snapshot.updatedAt {
                    try await RecipeListCloudService.upsert(localList, ownerID: userID)
                }
            } else {
                let list = makeList(from: snapshot)
                modelContext.insert(list)
                lists.append(list)
            }
        }

        for list in lists where list.ownerID == nil || list.ownerID == userID {
            if list.ownerID == nil {
                list.ownerID = userID
            }
            if cloudByID[list.id] == nil {
                try await RecipeListCloudService.upsert(list, ownerID: userID)
            }
        }
        lists.sort { $0.createdAt < $1.createdAt }
    }

    private func beginSync() {
        if activeSyncOperations == 0 {
            syncEncounteredFailure = false
        }
        activeSyncOperations += 1
        syncStatus = .syncing
    }

    private func finishSync(succeeded: Bool) {
        syncEncounteredFailure = syncEncounteredFailure || !succeeded
        activeSyncOperations = max(0, activeSyncOperations - 1)
        guard activeSyncOperations == 0 else { return }
        syncStatus = syncEncounteredFailure ? .failed : .synced(Date())
    }

    private func makeRecipe(from snapshot: CloudRecipeSnapshot) -> Recipe {
        let recipe = Recipe(
            id: snapshot.id,
            title: snapshot.title,
            summary: snapshot.summary,
            imageName: "fork.knife",
            source: snapshot.source,
            tags: snapshot.tags,
            prepTimeMinutes: snapshot.prepTimeMinutes,
            servings: snapshot.servings,
            isFavorite: snapshot.isFavorite,
            createdAt: snapshot.createdAt,
            updatedAt: snapshot.updatedAt,
            authorID: snapshot.authorID,
            authorDisplayName: snapshot.authorDisplayName,
            authorAvatarData: encodedAvatar(snapshot.authorAvatar),
            ingredients: snapshot.ingredients.enumerated().map { index, ingredient in
                Ingredient(id: ingredient.id, position: ingredient.position ?? index, amount: ingredient.amount, name: ingredient.name)
            },
            instructions: snapshot.instructions.sorted { $0.number < $1.number }.map {
                InstructionStep(id: $0.id, number: $0.number, text: $0.text)
            }
        )
        recipe.imageData = snapshot.imageData
        return recipe
    }

    private func apply(_ snapshot: CloudRecipeSnapshot, to recipe: Recipe) {
        let previousIngredients = recipe.ingredients
        let previousInstructions = recipe.instructions
        recipe.title = snapshot.title
        recipe.summary = snapshot.summary
        recipe.source = snapshot.source
        recipe.tags = snapshot.tags
        recipe.prepTimeMinutes = snapshot.prepTimeMinutes
        recipe.servings = snapshot.servings
        recipe.isFavorite = snapshot.isFavorite
        recipe.createdAt = snapshot.createdAt
        recipe.updatedAt = snapshot.updatedAt
        recipe.authorID = snapshot.authorID
        recipe.authorDisplayName = snapshot.authorDisplayName
        recipe.authorAvatarData = encodedAvatar(snapshot.authorAvatar)
        recipe.imageData = snapshot.imageData
        recipe.ingredients = snapshot.ingredients.enumerated().map { index, ingredient in
            Ingredient(id: ingredient.id, position: ingredient.position ?? index, amount: ingredient.amount, name: ingredient.name)
        }
        recipe.instructions = snapshot.instructions.sorted { $0.number < $1.number }.map {
            InstructionStep(id: $0.id, number: $0.number, text: $0.text)
        }
        previousIngredients.forEach(modelContext.delete)
        previousInstructions.forEach(modelContext.delete)
    }

    private func encodedAvatar(_ avatar: AvatarConfiguration?) -> Data? {
        guard let avatar else { return nil }
        return try? JSONEncoder().encode(avatar)
    }

    private func applyAuthor(from snapshot: CloudRecipeSnapshot, to recipe: Recipe) {
        recipe.authorID = snapshot.authorID
        recipe.authorDisplayName = snapshot.authorDisplayName
        recipe.authorAvatarData = encodedAvatar(snapshot.authorAvatar)
    }

    private func makeList(from snapshot: CloudRecipeListSnapshot) -> RecipeList {
        RecipeList(
            id: snapshot.id,
            name: snapshot.name,
            iconName: snapshot.iconName,
            colorHex: snapshot.colorHex,
            createdAt: snapshot.createdAt,
            updatedAt: snapshot.updatedAt,
            ownerID: snapshot.ownerID,
            recipes: snapshot.recipeIDs.compactMap { recipe(with: $0) }
        )
    }

    private func apply(_ snapshot: CloudRecipeListSnapshot, to list: RecipeList) {
        list.name = snapshot.name
        list.iconName = snapshot.iconName
        list.colorHex = snapshot.colorHex
        list.createdAt = snapshot.createdAt
        list.updatedAt = snapshot.updatedAt
        list.ownerID = snapshot.ownerID
        list.recipes = snapshot.recipeIDs.compactMap { recipe(with: $0) }
    }

    /// Compara a identidade canônica da fonte, ignorando variações de compartilhamento
    /// e parâmetros de rastreamento que não alteram o conteúdo da receita.
    func containsImportedRecipe(from sourceURL: String) -> Bool {
        guard let candidateID = Self.sourceIdentity(from: sourceURL) else {
            return false
        }

        return recipes.contains { recipe in
            Self.sourceIdentity(from: recipe.source) == candidateID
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
        loadLists()
        do {
            let descriptor = FetchDescriptor<Recipe>(
                sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
            )
            recipes = try modelContext.fetch(descriptor)
            normalizeIngredientPositions()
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

    private func loadLists() {
        do {
            let descriptor = FetchDescriptor<RecipeList>(
                sortBy: [SortDescriptor(\.createdAt, order: .forward)]
            )
            lists = try modelContext.fetch(descriptor)
        } catch {
            print("[RecipeStore] Não foi possível consultar as listas:", error)
            lists = []
        }
    }

    /// Migra receitas salvas antes de `Ingredient.position` existir, usando a
    /// ordem carregada no contexto uma única vez.
    private func normalizeIngredientPositions() {
        var changed = false
        for recipe in recipes {
            let positions = recipe.ingredients.map(\.position)
            let hasSequentialPositions = positions.sorted() == Array(recipe.ingredients.indices)
            guard !hasSequentialPositions else { continue }
            for (index, ingredient) in recipe.ingredients.enumerated() {
                ingredient.position = index
            }
            changed = true
        }
        if changed { saveContext() }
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
        if pathParts.count >= 2, ["shorts", "embed", "live"].contains(pathParts[0]) {
            return pathParts[1]
        }

        return nil
    }

    private static func sourceIdentity(from value: String) -> String? {
        let cleanValue = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if let youtubeID = youtubeVideoID(from: cleanValue) {
            return "youtube:\(youtubeID)"
        }

        guard let components = URLComponents(string: cleanValue),
              ["http", "https"].contains(components.scheme?.lowercased() ?? ""),
              let rawHost = components.host?.lowercased(), !rawHost.isEmpty else {
            return nil
        }

        let host = rawHost.hasPrefix("www.") ? String(rawHost.dropFirst(4)) : rawHost
        let pathParts = components.path.split(separator: "/").map(String.init)

        if ["tiktok.com", "m.tiktok.com", "vm.tiktok.com", "vt.tiktok.com"].contains(host) {
            if let videoIndex = pathParts.firstIndex(of: "video"),
               pathParts.indices.contains(videoIndex + 1) {
                return "tiktok:\(pathParts[videoIndex + 1])"
            }

            // Links curtos não contêm o ID público até serem redirecionados, mas
            // cópias do mesmo link curto ainda devem ser reconhecidas.
            let normalizedPath = components.path
                .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            return normalizedPath.isEmpty ? nil : "tiktok-short:\(host)/\(normalizedPath)"
        }

        if ["instagram.com", "m.instagram.com"].contains(host),
           pathParts.count >= 2,
           ["p", "reel", "reels", "tv"].contains(pathParts[0].lowercased()) {
            return "instagram:\(pathParts[1])"
        }

        var normalizedPath = components.percentEncodedPath
        while normalizedPath.count > 1, normalizedPath.hasSuffix("/") {
            normalizedPath.removeLast()
        }
        if normalizedPath.isEmpty { normalizedPath = "/" }

        let ignoredQueryNames: Set<String> = [
            "fbclid", "gclid", "igshid", "mc_cid", "mc_eid", "ref",
            "ref_src", "share", "shared", "source", "si",
        ]
        let meaningfulQuery = (components.queryItems ?? [])
            .filter { item in
                let name = item.name.lowercased()
                return !name.hasPrefix("utm_") && !ignoredQueryNames.contains(name)
            }
            .sorted {
                if $0.name == $1.name { return ($0.value ?? "") < ($1.value ?? "") }
                return $0.name < $1.name
            }
            .map { item in
                let name = item.name.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? item.name
                guard let value = item.value, !value.isEmpty else { return name }
                let encoded = value.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? value
                return "\(name)=\(encoded)"
            }
            .joined(separator: "&")

        let port: String
        if let value = components.port,
           !((components.scheme?.lowercased() == "https" && value == 443) ||
             (components.scheme?.lowercased() == "http" && value == 80)) {
            port = ":\(value)"
        } else {
            port = ""
        }
        let querySuffix = meaningfulQuery.isEmpty ? "" : "?\(meaningfulQuery)"
        return "web:\(host)\(port)\(normalizedPath)\(querySuffix)"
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
