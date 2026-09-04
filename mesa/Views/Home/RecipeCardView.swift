import SwiftUI

struct RecipeCardView: View {

    let recipe: Recipe
    var currentUserID: UUID? = nil
    @Environment(\.locale) private var locale

    var body: some View {

        HStack(alignment: .top, spacing: 12) {

            imageThumbnail

            VStack(alignment: .leading, spacing: 6) {

                metaRow

                Text(recipe.title)
                    .font(.headline)
                    .foregroundStyle(Color.appTextPrimary)
                    .lineLimit(1)

                Text(recipe.summary)
                    .font(.footnote)
                    .foregroundStyle(Color.appTextSecondary)
                    .lineLimit(2)

                AdaptiveTagRow(tags: recipe.tags)
                .padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 110, maxHeight: 110, alignment: .leading)
        .padding(12)
        .contentShape(Rectangle())
        .background(
            RoundedRectangle(
                cornerRadius: 20,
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

            MetaBadge(
                icon: "clock",
                text: recipe.formattedTime
            )

            MetaBadge(
                icon: "fork.knife",
                text: recipe.formattedServings(locale: locale)
            )
        }
    }
}

/// Mostra a maior quantidade de tags que cabe em uma única linha.
/// Quando não há espaço para todas, a última cápsula indica quantas ficaram ocultas.
private struct AdaptiveTagRow: View {
    let tags: [String]

    var body: some View {
        if tags.isEmpty {
            Color.clear.frame(height: 26)
        } else {
            ViewThatFits(in: .horizontal) {
                ForEach(Array(stride(from: tags.count, through: 1, by: -1)), id: \.self) { visibleCount in
                    candidate(showing: visibleCount)
                }
            }
        }
    }

    private func candidate(showing visibleCount: Int) -> some View {
        HStack(spacing: 6) {
            ForEach(Array(tags.prefix(visibleCount).enumerated()), id: \.offset) { _, tag in
                TagChip(title: tag)
            }

            let hiddenCount = tags.count - visibleCount
            if hiddenCount > 0 {
                TagChip(title: "+\(hiddenCount)")
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }
}

#Preview {

    RecipeCardView(recipe: MockData.recipes[0])
        .padding()
        .background(Color.appBackground)
}
