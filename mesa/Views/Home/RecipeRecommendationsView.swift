import SwiftUI

struct RecipeRecommendationsView: View {
    let recipes: [Recipe]
    let period: MealPeriod
    let currentUserID: UUID?
    let onSelect: (Recipe) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: period.iconName)
                    .foregroundStyle(Color.appAccent)

                Text(LocalizedStringKey(period.titleKey))
                    .font(.headline)
                    .foregroundStyle(Color.appTextPrimary)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(recipes) { recipe in
                        Button {
                            onSelect(recipe)
                        } label: {
                            RecommendationCard(recipe: recipe, currentUserID: currentUserID)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }
}

private extension MealPeriod {
    var iconName: String {
        switch self {
        case .breakfast: "sunrise.fill"
        case .lunch: "sun.max.fill"
        case .snack: "cup.and.saucer.fill"
        case .dinner: "sunset.fill"
        case .lateNight: "moon.stars.fill"
        }
    }
}

private struct RecommendationCard: View {
    let recipe: Recipe
    let currentUserID: UUID?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .bottomTrailing) {
                RecipeImage(imageName: recipe.imageName, imageData: recipe.imageData)
                    .frame(width: 210, height: 108)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                if recipe.isAuthoredByAnotherUser(than: currentUserID) {
                    RecipeAuthorView(
                        displayName: recipe.authorDisplayName,
                        avatar: recipe.authorAvatarConfiguration,
                        compact: true
                    )
                    .padding(4)
                    .background(Circle().fill(Color.appSurface))
                    .padding(7)
                }
            }

            Text(recipe.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.appTextPrimary)
                .lineLimit(1)

            Label(recipe.formattedTime, systemImage: "clock")
                .font(.caption.weight(.medium))
                .foregroundStyle(Color.appTextSecondary)
        }
        .frame(width: 210, alignment: .leading)
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.appSurface)
        )
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}
