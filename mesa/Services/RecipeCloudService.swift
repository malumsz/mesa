import Foundation
import Supabase

struct CloudRecipeSnapshot: Sendable {
    let id: UUID
    let authorID: UUID
    let authorDisplayName: String?
    let authorAvatar: AvatarConfiguration?
    let title: String
    let summary: String
    let source: String
    let tags: [String]
    let prepTimeMinutes: Int
    let servings: Int
    let ingredients: [CloudIngredient]
    let instructions: [CloudInstruction]
    let imagePath: String?
    let imageData: Data?
    let isFavorite: Bool
    let createdAt: Date
    let updatedAt: Date
}

struct CloudRecipeListSnapshot: Sendable {
    let id: UUID
    let ownerID: UUID
    let name: String
    let iconName: String
    let colorHex: String
    let recipeIDs: [UUID]
    let createdAt: Date
    let updatedAt: Date
}

struct CloudIngredient: Codable, Sendable {
    let id: UUID
    /// Optional para aceitar receitas gravadas antes de a posição ser enviada.
    let position: Int?
    let amount: String
    let name: String
}

struct CloudInstruction: Codable, Sendable {
    let id: UUID
    let number: Int
    let text: String
}

@MainActor
enum RecipeCloudService {
    static func fetchCollection(
        userID: UUID
    ) async throws -> [CloudRecipeSnapshot] {
        let client = SupabaseService.client
        async let recipeRequest: [CloudRecipeRecord] = client
            .from("recipes")
            .select()
            .order("updated_at", ascending: false)
            .execute()
            .value

        async let saveRequest: [CloudRecipeSave] = client
            .from("recipe_saves")
            .select()
            .eq("user_id", value: userID)
            .execute()
            .value

        async let profileRequest: [CloudAuthorProfile] = client
            .from("profiles")
            .select("id,display_name,avatar_seed,avatar_hair,avatar_eyes,avatar_eyebrows,avatar_mouth,avatar_nose,avatar_head,avatar_glasses,avatar_earrings,avatar_beard,avatar_freckles,avatar_hair_accessory")
            .execute()
            .value

        let (records, saves, profiles) = try await (recipeRequest, saveRequest, profileRequest)
        let favorites = Dictionary(uniqueKeysWithValues: saves.map { ($0.recipeID, $0.isFavorite) })
        let profilesByID = Dictionary(uniqueKeysWithValues: profiles.map { ($0.id, $0) })
        var snapshots: [CloudRecipeSnapshot] = []
        for record in records {
            let imageData: Data?
            if let imagePath = record.imagePath {
                imageData = try? await client.storage
                    .from("recipe-images")
                    .download(path: imagePath)
            } else {
                imageData = nil
            }
            snapshots.append(record.snapshot(
                isFavorite: favorites[record.id] ?? false,
                author: profilesByID[record.authorID],
                imageData: imageData
            ))
        }
        return snapshots
    }

    static func upsert(
        _ recipe: Recipe,
        authorID: UUID
    ) async throws {
        let client = SupabaseService.client
        let imagePath: String?
        if let imageData = recipe.imageData {
            let path = "\(authorID.uuidString.lowercased())/\(recipe.id.uuidString.lowercased()).jpg"
            try await client.storage
                .from("recipe-images")
                .upload(
                    path,
                    data: imageData,
                    options: FileOptions(cacheControl: "3600", contentType: "image/jpeg", upsert: true)
                )
            imagePath = path
        } else {
            imagePath = nil
        }
        let payload = CloudRecipeUpsert(recipe: recipe, authorID: authorID, imagePath: imagePath)
        try await client
            .from("recipes")
            .upsert(payload, onConflict: "id", returning: .minimal)
            .execute()
        try await updateFavorite(recipeID: recipe.id, isFavorite: recipe.isFavorite, userID: authorID)
    }

    static func updateFavorite(
        recipeID: UUID,
        isFavorite: Bool,
        userID: UUID
    ) async throws {
        let client = SupabaseService.client
        try await client
            .from("recipe_saves")
            .update(["is_favorite": isFavorite])
            .eq("user_id", value: userID)
            .eq("recipe_id", value: recipeID)
            .execute()
    }

    static func delete(
        recipeID: UUID,
        authorID: UUID?,
        userID: UUID
    ) async throws {
        let client = SupabaseService.client
        if authorID == userID {
            try await client
                .from("recipes")
                .delete()
                .eq("id", value: recipeID)
                .execute()
        } else {
            try await client
                .from("recipe_saves")
                .delete()
                .eq("user_id", value: userID)
                .eq("recipe_id", value: recipeID)
                .execute()
        }
    }
}

@MainActor
enum RecipeListCloudService {
    static func fetchLists(userID: UUID) async throws -> [CloudRecipeListSnapshot] {
        let client = SupabaseService.client
        async let listRequest: [CloudRecipeListRecord] = client
            .from("recipe_lists")
            .select()
            .eq("owner_id", value: userID)
            .order("created_at", ascending: true)
            .execute()
            .value

        async let itemRequest: [CloudRecipeListItem] = client
            .from("recipe_list_items")
            .select()
            .execute()
            .value

        let (records, items) = try await (listRequest, itemRequest)
        let recipeIDsByList = Dictionary(grouping: items, by: \.listID)
            .mapValues { $0.map(\.recipeID) }
        return records.map { $0.snapshot(recipeIDs: recipeIDsByList[$0.id] ?? []) }
    }

    static func upsert(_ list: RecipeList, ownerID: UUID) async throws {
        let client = SupabaseService.client
        try await client
            .from("recipe_lists")
            .upsert(CloudRecipeListUpsert(list: list, ownerID: ownerID), returning: .minimal)
            .execute()

        // A associação é pequena e substituí-la por completo evita vínculos antigos
        // quando uma receita é removida da lista em outro aparelho.
        try await client
            .from("recipe_list_items")
            .delete()
            .eq("list_id", value: list.id)
            .execute()

        let items = list.recipes.map {
            CloudRecipeListItemUpsert(listID: list.id, recipeID: $0.id)
        }
        if !items.isEmpty {
            try await client
                .from("recipe_list_items")
                .insert(items)
                .execute()
        }
    }

    static func delete(listID: UUID, ownerID: UUID) async throws {
        try await SupabaseService.client
            .from("recipe_lists")
            .delete()
            .eq("id", value: listID)
            .eq("owner_id", value: ownerID)
            .execute()
    }
}

private struct CloudRecipeRecord: Decodable {
    let id: UUID
    let authorID: UUID
    let title: String
    let summary: String
    let source: String
    let tags: [String]
    let prepTimeMinutes: Int
    let servings: Int
    let ingredients: [CloudIngredient]
    let instructions: [CloudInstruction]
    let imagePath: String?
    let createdAt: Date
    let updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case id, title, summary, source, tags, ingredients, instructions
        case authorID = "author_id"
        case prepTimeMinutes = "prep_time_minutes"
        case servings
        case imagePath = "image_path"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    func snapshot(
        isFavorite: Bool,
        author: CloudAuthorProfile?,
        imageData: Data?
    ) -> CloudRecipeSnapshot {
        CloudRecipeSnapshot(
            id: id,
            authorID: authorID,
            authorDisplayName: author?.displayName,
            authorAvatar: author?.avatar,
            title: title,
            summary: summary,
            source: source,
            tags: tags,
            prepTimeMinutes: prepTimeMinutes,
            servings: servings,
            ingredients: ingredients,
            instructions: instructions,
            imagePath: imagePath,
            imageData: imageData,
            isFavorite: isFavorite,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }
}

private struct CloudAuthorProfile: Decodable {
    let id: UUID
    let displayName: String?
    let avatarSeed: String
    let avatarHair: String
    let avatarEyes: String
    let avatarEyebrows: String
    let avatarMouth: String
    let avatarNose: String
    let avatarHead: String
    let avatarGlasses: String?
    let avatarEarrings: String?
    let avatarBeard: String?
    let avatarFreckles: Bool
    let avatarHairAccessory: Bool

    enum CodingKeys: String, CodingKey {
        case id
        case displayName = "display_name"
        case avatarSeed = "avatar_seed"
        case avatarHair = "avatar_hair"
        case avatarEyes = "avatar_eyes"
        case avatarEyebrows = "avatar_eyebrows"
        case avatarMouth = "avatar_mouth"
        case avatarNose = "avatar_nose"
        case avatarHead = "avatar_head"
        case avatarGlasses = "avatar_glasses"
        case avatarEarrings = "avatar_earrings"
        case avatarBeard = "avatar_beard"
        case avatarFreckles = "avatar_freckles"
        case avatarHairAccessory = "avatar_hair_accessory"
    }

    var avatar: AvatarConfiguration {
        AvatarConfiguration(
            seed: avatarSeed,
            hair: avatarHair,
            eyes: avatarEyes,
            eyebrows: avatarEyebrows,
            mouth: avatarMouth,
            nose: avatarNose,
            head: avatarHead,
            glasses: avatarGlasses,
            earrings: avatarEarrings,
            beard: avatarBeard,
            hasFreckles: avatarFreckles,
            hasHairAccessory: avatarHairAccessory
        )
    }
}

private struct CloudRecipeSave: Decodable {
    let recipeID: UUID
    let isFavorite: Bool

    enum CodingKeys: String, CodingKey {
        case recipeID = "recipe_id"
        case isFavorite = "is_favorite"
    }
}

private struct CloudRecipeListRecord: Decodable {
    let id: UUID
    let ownerID: UUID
    let name: String
    let iconName: String
    let colorHex: String
    let createdAt: Date
    let updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case id, name
        case ownerID = "owner_id"
        case iconName = "icon_name"
        case colorHex = "color_hex"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    func snapshot(recipeIDs: [UUID]) -> CloudRecipeListSnapshot {
        CloudRecipeListSnapshot(
            id: id,
            ownerID: ownerID,
            name: name,
            iconName: iconName,
            colorHex: colorHex,
            recipeIDs: recipeIDs,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }
}

private struct CloudRecipeListItem: Decodable {
    let listID: UUID
    let recipeID: UUID

    enum CodingKeys: String, CodingKey {
        case listID = "list_id"
        case recipeID = "recipe_id"
    }
}

private struct CloudRecipeListUpsert: Encodable {
    let id: UUID
    let ownerID: UUID
    let name: String
    let iconName: String
    let colorHex: String
    let createdAt: Date
    let updatedAt: Date

    init(list: RecipeList, ownerID: UUID) {
        id = list.id
        self.ownerID = ownerID
        name = list.name
        iconName = list.iconName
        colorHex = list.colorHex
        createdAt = list.createdAt
        updatedAt = list.updatedAt
    }

    enum CodingKeys: String, CodingKey {
        case id, name
        case ownerID = "owner_id"
        case iconName = "icon_name"
        case colorHex = "color_hex"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }
}

private struct CloudRecipeListItemUpsert: Encodable {
    let listID: UUID
    let recipeID: UUID

    enum CodingKeys: String, CodingKey {
        case listID = "list_id"
        case recipeID = "recipe_id"
    }
}

private struct CloudRecipeUpsert: Encodable {
    let id: UUID
    let authorID: UUID
    let title: String
    let summary: String
    let source: String
    let tags: [String]
    let prepTimeMinutes: Int
    let servings: Int
    let ingredients: [CloudIngredient]
    let instructions: [CloudInstruction]
    let imagePath: String?
    let createdAt: Date
    let updatedAt: Date

    init(recipe: Recipe, authorID: UUID, imagePath: String?) {
        id = recipe.id
        self.authorID = authorID
        title = recipe.title
        summary = recipe.summary
        source = recipe.source
        tags = recipe.tags
        prepTimeMinutes = recipe.prepTimeMinutes
        servings = recipe.servings
        ingredients = recipe.orderedIngredients.map {
            CloudIngredient(id: $0.id, position: $0.position, amount: $0.amount, name: $0.name)
        }
        instructions = recipe.orderedInstructions.map {
            CloudInstruction(id: $0.id, number: $0.number, text: $0.text)
        }
        self.imagePath = imagePath
        createdAt = recipe.createdAt
        updatedAt = recipe.effectiveUpdatedAt
    }

    enum CodingKeys: String, CodingKey {
        case id, title, summary, source, tags, ingredients, instructions
        case authorID = "author_id"
        case prepTimeMinutes = "prep_time_minutes"
        case servings
        case imagePath = "image_path"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }
}
