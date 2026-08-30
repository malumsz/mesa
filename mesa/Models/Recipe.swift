import Foundation
import SwiftData

// MARK: - App Domain Models

@Model
final class Ingredient {
    @Attribute(.unique) var id: UUID
    var amount: String
    var name: String

    init(id: UUID = UUID(), amount: String, name: String) {
        self.id = id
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
        self.ingredients = ingredients
        self.instructions = instructions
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
        return source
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

    enum CodingKeys: String, CodingKey {
        case title
        case summary
        case tags
        case prepTimeMinutes = "prep_time_minutes"
        case servings
        case ingredients
        case instructions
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
}
