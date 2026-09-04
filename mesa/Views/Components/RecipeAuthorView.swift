import SwiftUI

struct RecipeAuthorView: View {
    @Environment(\.locale) private var locale

    let displayName: String?
    let avatar: AvatarConfiguration?
    var compact = false

    var body: some View {
        HStack(spacing: compact ? 0 : 10) {
            ProfileAvatarView(
                configuration: avatar,
                size: compact ? 32 : 42
            )

            if !compact {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Created by")
                        .font(.caption2)
                        .foregroundStyle(Color.appTextSecondary)

                    Text(
                        displayName ?? AppLocalization.string(
                            "Mesa user",
                            defaultValue: "Mesa user",
                            locale: locale
                        )
                    )
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.appTextPrimary)
                        .lineLimit(1)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}
