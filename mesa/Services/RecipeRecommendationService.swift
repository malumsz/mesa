import Foundation

enum MealPeriod: String, CaseIterable {
    case breakfast
    case lunch
    case snack
    case dinner
    case lateNight

    static func current(at date: Date, calendar: Calendar = .current) -> MealPeriod {
        switch calendar.component(.hour, from: date) {
        case 5..<11: .breakfast
        case 11..<15: .lunch
        case 15..<18: .snack
        case 18..<23: .dinner
        default: .lateNight
        }
    }

    var titleKey: String {
        switch self {
        case .breakfast: "Ideas for breakfast"
        case .lunch: "Ideas for lunch"
        case .snack: "Ideas for a snack"
        case .dinner: "Ideas for dinner"
        case .lateNight: "Something quick?"
        }
    }

    fileprivate var matchingTags: Set<String> {
        let tags: [String]
        switch self {
        case .breakfast:
            tags = ["breakfast", "cafe da manha", "brunch"]
        case .lunch:
            tags = ["lunch", "almoco"]
        case .snack:
            tags = ["snack", "lanche", "cafe da tarde"]
        case .dinner:
            tags = ["dinner", "jantar", "janta"]
        case .lateNight:
            tags = ["snack", "lanche", "quick", "rapido", "rapida", "dinner", "jantar", "janta"]
        }
        return Set(tags)
    }
}

struct RecipeRecommendationService {
    static let shared = RecipeRecommendationService()

    func recommendations(
        from recipes: [Recipe],
        at date: Date = Date(),
        calendar: Calendar = .current,
        limit: Int = 3
    ) -> [Recipe] {
        guard limit > 0, !recipes.isEmpty else { return [] }

        let period = MealPeriod.current(at: date, calendar: calendar)
        let day = calendar.dateComponents([.year, .month, .day], from: date)
        let daySeed = "\(day.year ?? 0)-\(day.month ?? 0)-\(day.day ?? 0)-\(period.rawValue)"

        return recipes
            .map { recipe in
                RankedRecipe(
                    recipe: recipe,
                    score: score(recipe, for: period, at: date, calendar: calendar),
                    rotation: stableValue(for: "\(daySeed)-\(recipe.id.uuidString)")
                )
            }
            .sorted {
                if $0.score != $1.score { return $0.score > $1.score }
                if $0.rotation != $1.rotation { return $0.rotation > $1.rotation }
                return $0.recipe.id.uuidString < $1.recipe.id.uuidString
            }
            .prefix(limit)
            .map(\.recipe)
    }

    private func score(
        _ recipe: Recipe,
        for period: MealPeriod,
        at date: Date,
        calendar: Calendar
    ) -> Int {
        var result = matches(recipe.tags, period: period) ? 1_000 : 0
        if recipe.isFavorite { result += 100 }

        // Receitas de até uma hora recebem um bônus gradual: quanto mais rápidas, melhor.
        result += max(0, 60 - min(recipe.prepTimeMinutes, 60))

        let startOfToday = calendar.startOfDay(for: date)
        let startOfCreationDay = calendar.startOfDay(for: recipe.createdAt)
        let age = max(0, calendar.dateComponents([.day], from: startOfCreationDay, to: startOfToday).day ?? 0)
        result += max(0, 30 - min(age, 30))
        return result
    }

    private func matches(_ tags: [String], period: MealPeriod) -> Bool {
        tags.lazy.map(normalize).contains { tag in
            period.matchingTags.contains { synonym in
                tag == synonym || tag.contains(synonym)
            }
        }
    }

    private func normalize(_ value: String) -> String {
        value
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// FNV-1a fornece uma ordem reproduzível entre execuções, diferente de `hashValue`.
    private func stableValue(for value: String) -> UInt64 {
        value.utf8.reduce(UInt64(14_695_981_039_346_656_037)) { hash, byte in
            (hash ^ UInt64(byte)) &* 1_099_511_628_211
        }
    }
}

private struct RankedRecipe {
    let recipe: Recipe
    let score: Int
    let rotation: UInt64
}
