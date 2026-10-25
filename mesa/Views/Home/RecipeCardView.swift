import SwiftUI

struct RecipeCardView: View {

    let recipe: Recipe
    var currentUserID: UUID? = nil
    @Environment(\.locale) private var locale

    var body: some View {

        ZStack(alignment: .topTrailing) {
            HStack(alignment: .top, spacing: 12) {

                imageThumbnail

                VStack(alignment: .leading, spacing: 6) {

                    metaRow

                    Text(recipe.title)
                        .font(MesaTypography.title)
                        .foregroundStyle(Color.appTextPrimary)
                        .lineLimit(1)

                    Text(recipe.summary)
                        .font(MesaTypography.body)
                        .foregroundStyle(Color.appTextSecondary)
                        .lineLimit(3)
                }
                .padding(.trailing, recipe.isFavorite ? 26 : 0)
                Spacer(minLength: 0)
            }

            if recipe.isFavorite {
                Image(systemName: "heart.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.appOnAccent)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Color.appAccent))
            }
        }
        .frame(maxWidth: .infinity, minHeight: 110, alignment: .leading)
        .padding(12)
        .contentShape(Rectangle())
        .background(
            RoundedRectangle(
                cornerRadius: 24,
                style: .continuous
            )
            .fill(Color.appSurface)
        )
    }

    private var imageThumbnail: some View {
        ZStack(alignment: .bottomTrailing) {
            RecipeImage(imageName: recipe.imageName, imageData: recipe.imageData)
                .frame(width: 110, height: 110)
                .clipShape(
                    RoundedRectangle(
                        cornerRadius: 16,
                        style: .continuous
                    )
                )

            if recipe.isAuthoredByAnotherUser(than: currentUserID) {
                RecipeAuthorView(
                    displayName: recipe.authorDisplayName,
                    avatar: recipe.authorAvatarConfiguration,
                    compact: true
                )
                .padding(5)
                .background(Circle().fill(Color.appSurface))
                .padding(6)
            }
        }
        .frame(width: 110, height: 110)
    }

    private var metaRow: some View {

        HStack(spacing: 6) {

            CardMetaBadge(
                icon: "clock",
                text: recipe.formattedTime
            )

            CardMetaBadge(icon: "fork.knife", text: recipe.formattedServings(locale: locale))

            recipeTagBadges
        }
    }

    @ViewBuilder
    private var recipeTagBadges: some View {
        if !recipe.tags.isEmpty {
            ViewThatFits(in: .horizontal) {
                ForEach(Array(stride(from: recipe.tags.count, through: 0, by: -1)), id: \.self) { visibleCount in
                    HStack(spacing: 6) {
                        ForEach(Array(recipe.tags.prefix(visibleCount).enumerated()), id: \.offset) { _, tag in
                            CardMetaBadge(text: tag)
                        }

                        let hiddenCount = recipe.tags.count - visibleCount
                        if hiddenCount > 0 {
                            CardMetaBadge(text: "+\(hiddenCount)")
                        }
                    }
                    .fixedSize(horizontal: true, vertical: false)
                }
            }
        }
    }
}

private struct CardMetaBadge: View {
    var icon: String? = nil
    let text: String

    var body: some View {
        HStack(spacing: 3) {
            if let icon {
                Image(systemName: icon)
            }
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

#Preview {

    RecipeCardView(recipe: MockData.recipes[0])
        .padding()
        .background(Color.appBackground)
}
