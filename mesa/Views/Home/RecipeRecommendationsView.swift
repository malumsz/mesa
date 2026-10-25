import SwiftUI

struct RecipeRecommendationsView: View {
    let recipes: [Recipe]
    let period: MealPeriod
    let currentUserID: UUID?
    let onSelect: (Recipe) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Something fast?")
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(Color.appTextPrimary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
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
            .scrollFade(.horizontal)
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
                    .frame(maxWidth: .infinity)
                    .frame(height: 112)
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
                .font(MesaTypography.subtitle)
                .foregroundStyle(Color.appTextPrimary)
                .lineLimit(1)

            HStack(spacing: 4) {
                RecommendationMetaBadge(icon: "clock.fill", text: recipe.formattedTime)
                RecommendationMetaBadge(
                    icon: "fork.knife",
                    text: recipe.formattedServings(locale: .current)
                )

                Spacer(minLength: 0)

                Image(systemName: "heart.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.appOnAccent)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(Color.appAccent))
            }
        }
        .frame(width: 170, alignment: .leading)
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.appSurface)
        )
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

private struct RecommendationMetaBadge: View {
    let icon: String
    let text: String

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: icon)
            Text(text)
                .lineLimit(1)
        }
        .font(.system(size: 10, weight: .semibold, design: .rounded))
        .foregroundStyle(Color.appTextSecondary)
        .padding(.horizontal, 5)
        .padding(.vertical, 4)
        .background(Capsule().fill(Color.appChip))
        .fixedSize(horizontal: true, vertical: false)
    }
}
