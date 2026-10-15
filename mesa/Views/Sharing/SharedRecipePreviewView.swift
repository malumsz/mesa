import SwiftUI
import Supabase

struct SharedRecipePreviewView: View {
    @EnvironmentObject private var authManager: AuthManager
    @EnvironmentObject private var store: RecipeStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale

    let shareID: UUID
    let onFinished: () -> Void

    @State private var preview: SharedRecipePreview?
    @State private var isLoading = true
    @State private var isSaving = false
    @State private var didSave = false
    @State private var loadFailed = false
    @State private var saveFailed = false

    var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    VStack(spacing: 16) {
                        ProgressView()
                            .controlSize(.large)
                            .tint(Color.appAccent)
                        Text("Preparing your recipe...")
                            .font(.headline)
                            .foregroundStyle(Color.appTextSecondary)
                    }
                } else if loadFailed || preview == nil {
                    MesaStatusCard(
                        kind: .error,
                        title: localized("Receita indisponível", fallback: "Recipe unavailable"),
                        message: localized(
                            "Este link pode ser inválido, ter expirado ou ter sido removido.",
                            fallback: "This link may be invalid, expired, or revoked."
                        ),
                        buttonTitle: localized("Tentar novamente", fallback: "Try again")
                    ) {
                        Task { await loadPreview() }
                    }
                } else if let preview {
                    recipeContent(preview)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.appCreamBackground)
            .navigationTitle("Shared Recipe")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") {
                        finish()
                    }
                }
            }
        }
        .task(id: shareID) {
            await loadPreview()
        }
        .alert("Unable to save recipe", isPresented: $saveFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Check your connection and try again.")
        }
    }

    private func recipeContent(_ preview: SharedRecipePreview) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                authorRow(preview.author)

                Text(preview.recipe.title)
                    .font(.largeTitle.bold())
                    .foregroundStyle(Color.appTextPrimary)

                Text(preview.recipe.summary)
                    .font(.body)
                    .foregroundStyle(Color.appTextSecondary)

                HStack(spacing: 10) {
                    previewBadge(icon: "clock", text: formattedTime(preview.recipe.prepTimeMinutes))
                    previewBadge(
                        icon: "fork.knife",
                        text: formattedServings(preview.recipe.servings)
                    )
                }

                previewSection(title: "Ingredients") {
                    ForEach(
                        preview.recipe.ingredients.sorted {
                            ($0.position ?? Int.max) < ($1.position ?? Int.max)
                        },
                        id: \.id
                    ) { ingredient in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(ingredient.amount)
                                .fontWeight(.semibold)
                                .foregroundStyle(Color.appAccent)
                            Text(ingredient.name)
                                .foregroundStyle(Color.appTextPrimary)
                        }
                    }
                }

                previewSection(title: "Instructions") {
                    ForEach(preview.recipe.instructions.sorted { $0.number < $1.number }, id: \.id) { step in
                        HStack(alignment: .top, spacing: 10) {
                            Text("\(step.number).")
                                .fontWeight(.bold)
                                .foregroundStyle(Color.appAccent)
                            Text(step.text)
                                .foregroundStyle(Color.appTextPrimary)
                        }
                    }
                }

                saveArea
            }
            .padding(20)
        }
    }

    private func authorRow(_ author: SharedRecipeAuthor) -> some View {
        HStack(spacing: 12) {
            ProfileAvatarView(configuration: author.avatar, size: 44)

            VStack(alignment: .leading, spacing: 2) {
                Text("Created by")
                    .font(.caption)
                    .foregroundStyle(Color.appTextSecondary)
                Text(author.displayName ?? "Mesa user")
                    .font(.headline)
                    .foregroundStyle(Color.appTextPrimary)
            }
        }
    }

    private var saveArea: some View {
        VStack(spacing: 10) {
            if didSave {
                Label("Recipe saved", systemImage: "checkmark.circle.fill")
                    .font(.headline)
                    .foregroundStyle(.green)
            } else if !authManager.isAuthenticated {
                Text("Sign in to save this recipe to your collection.")
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color.appTextSecondary)
            }

            Button {
                Task { await saveRecipe() }
            } label: {
                HStack {
                    if isSaving {
                        ProgressView().tint(Color.appOnAccent)
                    }
                    Text(didSave ? "Saved" : "Save Recipe")
                        .fontWeight(.bold)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(Color.appAccent)
                .foregroundStyle(Color.appOnAccent)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .disabled(isSaving || didSave || !authManager.isAuthenticated)
            .opacity((didSave || !authManager.isAuthenticated) ? 0.6 : 1)
        }
        .padding(.top, 4)
    }

    private func previewSection<Content: View>(
        title: LocalizedStringKey,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.title3.bold())
                .foregroundStyle(Color.appTextPrimary)
            VStack(alignment: .leading, spacing: 12, content: content)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Color.appSurface)
                )
        }
    }

    private func previewBadge(icon: String, text: String) -> some View {
        Label(text, systemImage: icon)
            .font(.footnote.weight(.medium))
            .foregroundStyle(Color.appTextSecondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Capsule().fill(Color.appChip))
    }

    private func formattedTime(_ minutes: Int) -> String {
        guard minutes >= 60 else { return "\(minutes)m" }
        let hours = minutes / 60
        let remainder = minutes % 60
        return remainder == 0 ? "\(hours)h" : "\(hours)h\(remainder)m"
    }

    private func formattedServings(_ servings: Int) -> String {
        if servings == 1 {
            return AppLocalization.string("servings.one", defaultValue: "1 serving", locale: locale)
        }
        let format = AppLocalization.string(
            "servings.other",
            defaultValue: "%lld servings",
            locale: locale
        )
        return String(format: format, locale: locale, Int64(servings))
    }

    private func loadPreview() async {
        isLoading = true
        loadFailed = false
        do {
            preview = try await RecipeSharingService.fetchPreview(shareID: shareID)
        } catch {
            loadFailed = true
        }
        isLoading = false
    }

    private func saveRecipe() async {
        guard let userID = authManager.currentUser?.id else { return }
        isSaving = true
        saveFailed = false
        do {
            _ = try await RecipeSharingService.save(shareID: shareID)
            await store.refreshAccount(userID: userID)
            didSave = true
        } catch {
            saveFailed = true
        }
        isSaving = false
    }

    private func finish() {
        onFinished()
        dismiss()
    }

    private func localized(_ key: String, fallback: String) -> String {
        AppLocalization.string(key, defaultValue: fallback, locale: locale)
    }
}
