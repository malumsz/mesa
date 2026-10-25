import SwiftUI

enum AddRecipeOption: Identifiable {
    case manual, video, photo
    var id: Self { self }
}

struct AddRecipeSheet: View {
    let onSelect: (AddRecipeOption) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Add a Recipe")
                .font(MesaTypography.display)
                .foregroundStyle(Color.appTextPrimary)
                .padding(.top, 24)

            VStack(spacing: 10) {
                optionRow(.manual, icon: "square.and.pencil",
                          title: "Add Manually",
                          subtitle: "Type in ingredients and steps")
                optionRow(.video, icon: "play.rectangle.fill",
                          title: "Import from Video",
                          subtitle: "Paste a video link and let AI extract it")
                optionRow(.photo, icon: "photo.on.rectangle.angled",
                          title: "Import from Photo",
                          subtitle: "Use a picture of a recipe or a cookbook page")
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.appBackground)
    }

    private func optionRow(
        _ option: AddRecipeOption,
        icon: String,
        title: LocalizedStringKey,
        subtitle: LocalizedStringKey
    ) -> some View {
        Button { onSelect(option) } label: {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Color.appAccent)
                    .frame(width: 46, height: 46)
                    .background(RoundedRectangle(cornerRadius: 14).fill(Color.appAccent.opacity(0.14)))

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(MesaTypography.title)
                        .foregroundStyle(Color.appTextPrimary)
                    Text(subtitle)
                        .font(MesaTypography.caption)
                        .foregroundStyle(Color.appTextSecondary)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: 0)

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.appTextSecondary)
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.appSurface))
        }
        .buttonStyle(.plain)
    }
}
