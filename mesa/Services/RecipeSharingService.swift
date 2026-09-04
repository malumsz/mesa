import Foundation
import Supabase

/// Dados públicos necessários para mostrar uma receita antes de salvá-la.
struct SharedRecipePreview: Decodable, Sendable {
    let shareID: UUID
    let recipe: SharedRecipe
    let author: SharedRecipeAuthor

    enum CodingKeys: String, CodingKey {
        case shareID = "share_id"
        case recipe, author
    }
}

struct SharedRecipe: Decodable, Sendable {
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
        case id, title, summary, source, tags, servings, ingredients, instructions
        case authorID = "author_id"
        case prepTimeMinutes = "prep_time_minutes"
        case imagePath = "image_path"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }
}

struct SharedRecipeAuthor: Decodable, Sendable {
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

enum RecipeSharingError: Error {
    case invalidOrExpiredLink
}

/// Único ponto do app que conversa com as funções seguras de compartilhamento.
@MainActor
enum RecipeSharingService {
    static func publicURL(shareID: UUID) -> URL {
        BackendConfiguration.baseURL
            .appendingPathComponent("share")
            .appendingPathComponent(shareID.uuidString.lowercased())
    }

    static func createShare(recipeID: UUID) async throws -> UUID {
        try await SupabaseService.client
            .rpc("create_recipe_share", params: RecipeIDParameter(recipeID: recipeID))
            .execute()
            .value
    }

    static func fetchPreview(shareID: UUID) async throws -> SharedRecipePreview {
        let preview: SharedRecipePreview? = try await SupabaseService.client
            .rpc("get_recipe_share", params: ShareIDParameter(shareID: shareID))
            .execute()
            .value

        guard let preview else {
            throw RecipeSharingError.invalidOrExpiredLink
        }
        return preview
    }

    @discardableResult
    static func save(shareID: UUID) async throws -> UUID {
        try await SupabaseService.client
            .rpc("save_shared_recipe", params: ShareIDParameter(shareID: shareID))
            .execute()
            .value
    }
}

struct ShareableRecipeLink: Identifiable {
    let shareID: UUID
    let url: URL

    var id: UUID { shareID }
}

private struct RecipeIDParameter: Encodable {
    let recipeID: UUID

    enum CodingKeys: String, CodingKey {
        case recipeID = "p_recipe_id"
    }
}

private struct ShareIDParameter: Encodable {
    let shareID: UUID

    enum CodingKeys: String, CodingKey {
        case shareID = "p_share_id"
    }
}
