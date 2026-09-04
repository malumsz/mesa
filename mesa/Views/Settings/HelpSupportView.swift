import SwiftUI

struct HelpSupportView: View {
    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                Text("Learn how to get the most out of Mesa.")
                    .font(.subheadline)
                    .foregroundStyle(Color.appTextSecondary)

                helpCard(
                    icon: "plus.circle.fill",
                    title: "Add recipes",
                    text: "Tap the + button and choose whether to create a recipe manually or import it from a video."
                )

                helpCard(
                    icon: "sparkles",
                    title: "Import from video",
                    text: "Paste a public YouTube or TikTok link. Mesa analyzes the available audio, description and on-screen information to build the recipe."
                )

                helpCard(
                    icon: "square.and.arrow.down",
                    title: "Share to Mesa",
                    text: "In YouTube or TikTok, open the Share menu and choose Mesa to send the video link directly to the importer."
                )

                helpCard(
                    icon: "folder.fill",
                    title: "Organize your collection",
                    text: "Mark recipes as favorites and add the same recipe to as many lists as you like."
                )

                helpCard(
                    icon: "person.2.fill",
                    title: "Share recipes",
                    text: "Open one of your recipes and use its menu to create a link. Recipes saved from another person keep the creator's name and avatar."
                )

                helpCard(
                    icon: "checkmark.icloud.fill",
                    title: "Your account and sync",
                    text: "When you are signed in, your recipes and lists are synchronized with your Mesa account. Wait for the synced indicator before closing the app after a change."
                )

                helpCard(
                    icon: "exclamationmark.circle.fill",
                    title: "If an import does not work",
                    text: "Check that the video is public and within the supported limits. Temporary provider limits reset automatically, so you can try again later."
                )
            }
            .padding(20)
            .padding(.bottom, 30)
        }
        .background(Color.appBackground)
        .navigationTitle("Help & Support")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func helpCard(
        icon: String,
        title: LocalizedStringKey,
        text: LocalizedStringKey
    ) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Color.appAccent)
                .frame(width: 42, height: 42)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.appAccent.opacity(0.12))
                )

            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(Color.appTextPrimary)

                Text(text)
                    .font(.subheadline)
                    .foregroundStyle(Color.appTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.appSurface)
        )
    }
}

#Preview {
    NavigationStack {
        HelpSupportView()
    }
}
