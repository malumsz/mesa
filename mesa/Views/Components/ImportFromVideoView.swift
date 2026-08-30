import SwiftUI

struct ImportFromVideoView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @EnvironmentObject private var store: RecipeStore

    var onSaveRecipe: ((Recipe) -> Bool)?

    @State private var urlText: String = ""
    @State private var isLoading = false
    @State private var loadingStatusText: String = ""
    @State private var errorMessage: String?
    @State private var isQuotaExhausted = false
    @State private var importedRecipes: [Recipe] = []
    @State private var importTask: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            Form {
                // MARK: - Input Section
                Section {
                    TextField("Cole o link do YouTube ou TikTok", text: $urlText)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                } header: {
                    Text("Link do Vídeo")
                } footer: {
                    Text("Insira uma URL de vídeo do YouTube ou TikTok para importar os ingredientes e o modo de preparo.")
                }

                // MARK: - Loading Indicator
                if isLoading {
                    Section {
                        HStack(spacing: 12) {
                            Spacer()
                            ProgressView()
                            Text(loadingStatusText)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Spacer()
                        }
                        .padding(.vertical, 8)
                    }
                }

                // MARK: - Error Handling
                if let errorMessage {
                    Section {
                        Label {
                            Text(errorMessage)
                                .font(.footnote)
                        } icon: {
                            Image(systemName: "exclamationmark.triangle.fill")
                        }
                        .foregroundStyle(.red)
                    }
                }

                if isQuotaExhausted {
                    Section {
                        Label {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Limite gratuito atingido")
                                    .font(.subheadline.weight(.semibold))
                                Text("As importações estão temporariamente indisponíveis. A cota será liberada automaticamente; tente novamente mais tarde.")
                                    .font(.footnote)
                            }
                        } icon: {
                            Image(systemName: "clock.badge.exclamationmark.fill")
                        }
                        .foregroundStyle(.orange)
                    }
                }

                // MARK: - Parsed Recipes Result
                if !importedRecipes.isEmpty {
                    Section {
                        ForEach(importedRecipes) { recipe in
                            RecipePreviewCard(
                                recipe: recipe,
                                onSave: { savedRecipe in
                                    let didSave = onSaveRecipe?(savedRecipe) ?? store.add(savedRecipe)
                                    if didSave {
                                        dismiss()
                                    } else {
                                        errorMessage = RecipeImportError.duplicateRecipe.localizedDescription
                                    }
                                }
                            )
                        }
                    } header: {
                        Text("Receitas Importadas (\(importedRecipes.count))")
                    } footer: {
                        Text("Confira os detalhes gerados pela IA antes de salvar na sua coleção.")
                    }
                }
            }
            .navigationTitle("Importar de Vídeo")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("-simulateQuotaExhausted") {
                    isQuotaExhausted = true
                }
                #endif
            }
            .onDisappear {
                importTask?.cancel()
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        importTask?.cancel()
                        isLoading = false
                        dismiss()
                    } label: {
                        Text(isLoading
                             ? AppLocalization.string("Cancelar importação", defaultValue: "Cancel import", locale: locale)
                             : AppLocalization.string("Cancelar", defaultValue: "Cancel", locale: locale))
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Importar") {
                        importRecipe()
                    }
                    .bold()
                    .disabled(urlText.trimmed().isEmpty || isLoading || isQuotaExhausted)
                }
            }
        }
    }

    private func importRecipe() {
        errorMessage = nil
        importedRecipes = []

        if store.containsImportedRecipe(from: urlText) {
            errorMessage = RecipeImportError.duplicateRecipe.localizedDescription
            return
        }

        isLoading = true
        loadingStatusText = AppLocalization.string(
            "import.loading",
            defaultValue: "Fetching the video and analyzing the recipe...",
            locale: locale
        )

        importTask?.cancel()
        importTask = Task {
            do {
                let recipes = try await YouTubeTranscriptService.shared.importRecipes(
                    from: urlText
                )

                try Task.checkCancellation()
                await MainActor.run {
                    self.importedRecipes = recipes
                    self.isLoading = false
                    self.importTask = nil
                }
            } catch is CancellationError {
                await MainActor.run {
                    self.isLoading = false
                    self.importTask = nil
                }
            } catch let urlError as URLError where urlError.code == .cancelled {
                await MainActor.run {
                    self.isLoading = false
                    self.importTask = nil
                }
            } catch {
                await MainActor.run {
                    if case RecipeImportError.quotaExhausted = error {
                        self.isQuotaExhausted = true
                        self.errorMessage = nil
                    } else {
                        self.errorMessage = error.localizedDescription
                    }
                    self.isLoading = false
                    self.importTask = nil
                }
            }
        }
    }
}

// MARK: - Recipe Preview Subview

private struct RecipePreviewCard: View {
    let recipe: Recipe
    let onSave: (Recipe) -> Void
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(recipe.title)
                .font(.headline)

            if !recipe.summary.isEmpty {
                Text(recipe.summary)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 16) {
                Label(recipe.formattedTime, systemImage: "clock")
                Label(recipe.formattedServings(locale: locale), systemImage: "person.2")
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            if !recipe.tags.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(recipe.tags, id: \.self) { tag in
                            Text("#\(tag)")
                                .font(.caption2)
                                .fontWeight(.medium)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color.accentColor.opacity(0.12))
                                .cornerRadius(6)
                        }
                    }
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 4) {
                Text("Ingredientes (\(recipe.ingredients.count))")
                    .font(.caption)
                    .fontWeight(.bold)
                    .foregroundStyle(.secondary)

                ForEach(recipe.ingredients) { item in
                    HStack {
                        Text("• \(item.amount)")
                            .fontWeight(.medium)
                        Text(item.name)
                    }
                    .font(.footnote)
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 4) {
                Text("Modo de Preparo (\(recipe.instructions.count) passos)")
                    .font(.caption)
                    .fontWeight(.bold)
                    .foregroundStyle(.secondary)

                ForEach(recipe.instructions) { step in
                    HStack(alignment: .top) {
                        Text("\(step.number).")
                            .fontWeight(.bold)
                        Text(step.text)
                    }
                    .font(.footnote)
                }
            }

            Button(action: { onSave(recipe) }) {
                HStack {
                    Spacer()
                    Label("Salvar Receita", systemImage: "square.and.arrow.down")
                        .fontWeight(.semibold)
                    Spacer()
                }
                .padding(.vertical, 8)
            }
            .buttonStyle(.borderedProminent)
            .padding(.top, 4)
        }
        .padding(.vertical, 8)
    }
}

private extension String {
    func trimmed() -> String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

#Preview {
    ImportFromVideoView { recipe in
        print("Receita salva:", recipe.title)
        return true
    }
    .environmentObject(RecipeStore())
}
