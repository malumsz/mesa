import Foundation
import SwiftData

// MARK: - App Domain Models

@Model
final class Ingredient {
    @Attribute(.unique) var id: UUID
    /// Relações to-many do SwiftData não preservam a ordem do array.
    var position: Int = 0
    var amount: String
    var name: String

    init(id: UUID = UUID(), position: Int = 0, amount: String, name: String) {
        self.id = id
        self.position = position
        self.amount = amount
        self.name = name
    }
}

@Model
final class InstructionStep {
    @Attribute(.unique) var id: UUID
    var number: Int
    var text: String

    init(id: UUID = UUID(), number: Int, text: String) {
        self.id = id
        self.number = number
        self.text = text
    }
}

@Model
final class Recipe {
    @Attribute(.unique) var id: UUID
    var title: String
    var summary: String
    var imageName: String
    var imageData: Data? = nil
    var source: String
    var tags: [String]
    var prepTimeMinutes: Int
    var servings: Int
    var isFavorite: Bool
    var createdAt: Date
    /// Opcional no armazenamento para permitir migração leve de receitas antigas.
    var updatedAt: Date?
    var authorID: UUID?
    var authorDisplayName: String?
    var authorAvatarData: Data?
    var lists: [RecipeList] = []
    @Relationship(deleteRule: .cascade) var ingredients: [Ingredient]
    @Relationship(deleteRule: .cascade) var instructions: [InstructionStep]

    init(
        id: UUID = UUID(),
        title: String,
        summary: String,
        imageName: String,
        source: String = "YouTube",
        tags: [String],
        prepTimeMinutes: Int,
        servings: Int,
        isFavorite: Bool = false,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        authorID: UUID? = nil,
        authorDisplayName: String? = nil,
        authorAvatarData: Data? = nil,
        ingredients: [Ingredient] = [],
        instructions: [InstructionStep] = []
    ) {
        self.id = id
        self.title = title
        self.summary = summary
        self.imageName = imageName
        self.source = source
        self.tags = tags
        self.prepTimeMinutes = prepTimeMinutes
        self.servings = servings
        self.isFavorite = isFavorite
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.authorID = authorID
        self.authorDisplayName = authorDisplayName
        self.authorAvatarData = authorAvatarData
        let orderedIngredients = ingredients.sorted {
            if $0.position == $1.position {
                return $0.id.uuidString < $1.id.uuidString
            }
            return $0.position < $1.position
        }
        for (index, ingredient) in orderedIngredients.enumerated() {
            ingredient.position = index
        }
        self.ingredients = orderedIngredients
        let orderedInstructions = instructions.sorted {
            if $0.number == $1.number {
                return $0.id.uuidString < $1.id.uuidString
            }
            if $0.number <= 0 { return false }
            if $1.number <= 0 { return true }
            return $0.number < $1.number
        }
        for (index, step) in orderedInstructions.enumerated() {
            step.number = index + 1
        }
        self.instructions = orderedInstructions
    }

    var formattedTime: String {
        if prepTimeMinutes >= 60 {
            let hours = prepTimeMinutes / 60
            let minutes = prepTimeMinutes % 60
            return minutes == 0 ? "\(hours)h" : "\(hours)h\(minutes)m"
        }
        return "\(prepTimeMinutes)m"
    }

    var effectiveUpdatedAt: Date {
        updatedAt ?? createdAt
    }

    /// Relações to-many do SwiftData não preservam a ordem do array.
    var orderedInstructions: [InstructionStep] {
        instructions.sorted {
            if $0.number == $1.number {
                return $0.id.uuidString < $1.id.uuidString
            }
            return $0.number < $1.number
        }
    }

    var orderedIngredients: [Ingredient] {
        ingredients.sorted {
            if $0.position == $1.position {
                return $0.id.uuidString < $1.id.uuidString
            }
            return $0.position < $1.position
        }
    }

    var authorAvatarConfiguration: AvatarConfiguration? {
        guard let authorAvatarData else { return nil }
        return try? JSONDecoder().decode(AvatarConfiguration.self, from: authorAvatarData)
    }

    func isAuthoredByAnotherUser(than currentUserID: UUID?) -> Bool {
        guard let authorID, let currentUserID else { return false }
        return authorID != currentUserID
    }

    /// Mantém a URL internamente para detectar importações duplicadas, mas mostra
    /// apenas o nome da plataforma na interface.
    var displaySource: String {
        guard let host = URLComponents(string: source)?.host?.lowercased() else {
            return source
        }

        if ["youtube.com", "www.youtube.com", "m.youtube.com", "youtu.be"].contains(host) {
            return "YouTube"
        }
        if [
            "tiktok.com", "www.tiktok.com", "m.tiktok.com",
            "vm.tiktok.com", "vt.tiktok.com",
        ].contains(host) {
            return "TikTok"
        }
        if ["instagram.com", "www.instagram.com", "m.instagram.com"].contains(host) {
            return "Instagram"
        }
        return source
    }

    /// Receitas importadas pelo fluxo de IA preservam a URL de origem.
    /// Receitas criadas manualmente usam texto livre (ou nenhuma origem).
    var wasImportedWithAI: Bool {
        guard let components = URLComponents(string: source),
              let scheme = components.scheme?.lowercased(),
              ["http", "https"].contains(scheme) else {
            return false
        }
        return components.host?.isEmpty == false
    }

    func formattedServings(locale: Locale) -> String {
        if servings == 1 {
            return AppLocalization.string(
                "servings.one",
                defaultValue: "1 serving",
                locale: locale
            )
        }
        let format = AppLocalization.string(
            "servings.other",
            defaultValue: "%lld servings",
            locale: locale
        )
        return String(format: format, locale: locale, Int64(servings))
    }
}

@Model
final class RecipeList {
    @Attribute(.unique) var id: UUID
    var name: String
    var iconName: String
    var colorHex: String
    var createdAt: Date
    var updatedAt: Date
    var ownerID: UUID?
    /// A regra padrão é "nullify": apagar a lista apenas remove o vínculo e
    /// mantém as receitas intactas.
    @Relationship(inverse: \Recipe.lists) var recipes: [Recipe]

    init(
        id: UUID = UUID(),
        name: String,
        iconName: String = "folder.fill",
        colorHex: String = "#F58A1F",
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        ownerID: UUID? = nil,
        recipes: [Recipe] = []
    ) {
        self.id = id
        self.name = name
        self.iconName = iconName
        self.colorHex = colorHex
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.ownerID = ownerID
        self.recipes = recipes
    }
}

struct RecipeCategory: Identifiable, Hashable {
    var id: String { name }
    let name: String
}


// MARK: - Network DTOs & Mapping

struct TranscriptRequest: Codable {
    let url: String
}

struct TranscriptSegment: Codable {
    let text: String
    let start: Double
    let duration: Double
}

struct TranscriptResponse: Codable {
    let videoID: String
    let transcript: String
    let segments: [TranscriptSegment]

    enum CodingKeys: String, CodingKey {
        case videoID = "video_id"
        case transcript
        case segments
    }
}

struct IngredientDTO: Decodable {
    let amount: String
    let name: String

    func toDomain() -> Ingredient {
        Ingredient(amount: amount, name: name)
    }
}

struct InstructionStepDTO: Decodable {
    let number: Int
    let text: String

    func toDomain() -> InstructionStep {
        InstructionStep(number: number, text: text)
    }
}

struct RecipeDTO: Decodable {
    let title: String
    let summary: String
    let tags: [String]
    let prepTimeMinutes: Int
    let servings: Int
    let ingredients: [IngredientDTO]
    let instructions: [InstructionStepDTO]
    let estimatedFields: [String]
    let sourceEvidence: [String]

    enum CodingKeys: String, CodingKey {
        case title
        case summary
        case tags
        case prepTimeMinutes = "prep_time_minutes"
        case servings
        case ingredients
        case instructions
        case estimatedFields = "estimated_fields"
        case sourceEvidence = "source_evidence"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        title = try container.decode(String.self, forKey: .title)
        summary = try container.decode(String.self, forKey: .summary)
        tags = try container.decode([String].self, forKey: .tags)
        prepTimeMinutes = try container.decode(Int.self, forKey: .prepTimeMinutes)
        servings = try container.decode(Int.self, forKey: .servings)
        ingredients = try container.decodeIfPresent([IngredientDTO].self, forKey: .ingredients) ?? []
        instructions = try container.decodeIfPresent([InstructionStepDTO].self, forKey: .instructions) ?? []
        estimatedFields = try container.decodeIfPresent([String].self, forKey: .estimatedFields) ?? []
        sourceEvidence = try container.decodeIfPresent([String].self, forKey: .sourceEvidence) ?? []
    }

    func toDomain(sourceURL: String) -> Recipe {
        Recipe(
            title: title,
            summary: summary,
            imageName: "fork.knife",
            source: sourceURL,
            tags: tags,
            prepTimeMinutes: prepTimeMinutes,
            servings: servings,
            ingredients: ingredients.map { $0.toDomain() },
            instructions: instructions.map { $0.toDomain() }
        )
    }
}

struct ParseRecipeRequest: Encodable {
    let transcript: String
}

struct ImportRecipeRequest: Encodable {
    let url: String
    let language: String
}

struct RecipeImportResponse: Decodable {
    let recipes: [RecipeDTO]
    let status: String
    let sourceKind: String
    let usedApify: Bool
    let missingFields: [String]
    let suggestedInputs: [String]
    let message: String?

    enum CodingKeys: String, CodingKey {
        case recipes, status, message
        case sourceKind = "source_kind"
        case usedApify = "used_apify"
        case missingFields = "missing_fields"
        case suggestedInputs = "suggested_inputs"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        recipes = try container.decodeIfPresent([RecipeDTO].self, forKey: .recipes) ?? []
        status = try container.decodeIfPresent(String.self, forKey: .status) ?? "complete"
        sourceKind = try container.decodeIfPresent(String.self, forKey: .sourceKind) ?? "unknown"
        usedApify = try container.decodeIfPresent(Bool.self, forKey: .usedApify) ?? false
        missingFields = try container.decodeIfPresent([String].self, forKey: .missingFields) ?? []
        suggestedInputs = try container.decodeIfPresent([String].self, forKey: .suggestedInputs) ?? []
        message = try container.decodeIfPresent(String.self, forKey: .message)
    }
}

struct ImportContentRequest: Encodable {
    let text: String
    let imageDataURLs: [String]
    let sourceURL: String
    let language: String

    enum CodingKeys: String, CodingKey {
        case text, language
        case imageDataURLs = "image_data_urls"
        case sourceURL = "source_url"
    }
}

struct ImportUploadedVideoRequest: Encodable {
    let storagePath: String
    let language: String

    enum CodingKeys: String, CodingKey {
        case storagePath = "storage_path"
        case language
    }
}
