import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import AVFoundation
import UIKit
import Supabase

struct ImportFromVideoView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @EnvironmentObject private var store: RecipeStore
    @EnvironmentObject private var authManager: AuthManager

    var onSaveRecipe: ((Recipe) -> Bool)?

    @State private var urlText: String
    @State private var isLoading = false
    @State private var loadingStatusText: String = ""
    @State private var errorMessage: String?
    @State private var isQuotaExhausted = false
    @State private var importedRecipes: [Recipe] = []
    @State private var importOutcome: RecipeImportOutcome?
    @State private var supplementalText = ""
    @State private var selectedImages: [PhotosPickerItem] = []
    @State private var imageDataURLs: [String] = []
    @State private var showingVideoPicker = false
    @State private var didStartSharedImport = false

    init(initialURL: String = "", onSaveRecipe: ((Recipe) -> Bool)? = nil) {
        _urlText = State(initialValue: initialURL)
        self.onSaveRecipe = onSaveRecipe
    }
    @State private var importTask: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            Form {
                // MARK: - Input Section
                Section {
                    TextField("Cole o link do YouTube, TikTok, Instagram ou site", text: $urlText)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                } header: {
                    Text("Link do Vídeo")
                } footer: {
                    Text("Insira uma URL do YouTube, TikTok, Instagram ou de uma página de receita.")
                }

                Section("Outras formas de importar") {
                    TextEditor(text: $supplementalText)
                        .frame(minHeight: 90)
                        .overlay(alignment: .topLeading) {
                            if supplementalText.isEmpty {
                                Text("Cole a legenda, ingredientes ou modo de preparo")
                                    .foregroundStyle(.tertiary)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 8)
                                    .allowsHitTesting(false)
                            }
                        }

                    PhotosPicker(selection: $selectedImages, maxSelectionCount: 6, matching: .images) {
                        Label("Adicionar capturas (até 6)", systemImage: "photo.on.rectangle.angled")
                    }

                    Button {
                        if authManager.isAuthenticated {
                            showingVideoPicker = true
                        } else {
                            errorMessage = AppLocalization.string(
                                "import.error.login_video",
                                defaultValue: "Sign in to import a saved video.",
                                locale: locale
                            )
                        }
                    } label: {
                        Label("Escolher vídeo salvo (3 min / 100 MB)", systemImage: "video")
                    }

                    if !supplementalText.trimmed().isEmpty || !imageDataURLs.isEmpty {
                        Button("Analisar texto e capturas") { importSupplementalContent() }
                            .disabled(isLoading)
                    }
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

                if let outcome = importOutcome, outcome.needsInput {
                    Section("Preciso de mais informações") {
                        Label(
                            outcome.message ?? "Adicione texto, capturas de tela ou o vídeo salvo para completar a receita.",
                            systemImage: "doc.badge.plus"
                        )
                        .font(.footnote)
                    }
                }

                if let outcome = importOutcome,
                   !outcome.sourceEvidence.isEmpty || !outcome.estimatedFields.isEmpty {
                    Section("Como esta receita foi criada") {
                        if !outcome.sourceEvidence.isEmpty {
                            Label(outcome.sourceEvidence.joined(separator: " • "), systemImage: "checkmark.seal")
                        }
                        if !outcome.estimatedFields.isEmpty {
                            Label("Estimado: \(outcome.estimatedFields.joined(separator: ", "))", systemImage: "wand.and.stars")
                                .foregroundStyle(.orange)
                        }
                    }
                    .font(.footnote)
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
            .navigationTitle("Importar Receita")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("-simulateQuotaExhausted") {
                    isQuotaExhausted = true
                }
                #endif
                if !didStartSharedImport && !urlText.trimmed().isEmpty && !isQuotaExhausted {
                    didStartSharedImport = true
                    importRecipe()
                }
            }
            .onDisappear {
                importTask?.cancel()
            }
            .onChange(of: selectedImages) { _, items in
                Task { await prepareImages(items) }
            }
            .fileImporter(
                isPresented: $showingVideoPicker,
                allowedContentTypes: [.movie],
                allowsMultipleSelection: false
            ) { result in
                guard case .success(let urls) = result, let url = urls.first else { return }
                importLocalVideo(url)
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
        importOutcome = nil

        if store.containsImportedRecipe(from: urlText) {
            errorMessage = RecipeImportError.duplicateRecipe.localizedDescription
            return
        }

        isLoading = true
        loadingStatusText = loadingMessage(for: urlText)

        importTask?.cancel()
        importTask = Task {
            do {
                let outcome = try await YouTubeTranscriptService.shared.importRecipes(
                    from: urlText
                )

                try Task.checkCancellation()
                await MainActor.run {
                    if self.store.containsImportedRecipe(from: self.urlText) {
                        self.errorMessage = RecipeImportError.duplicateRecipe.localizedDescription
                        self.isLoading = false
                        self.importTask = nil
                        return
                    }
                    self.importedRecipes = outcome.recipes
                    self.importOutcome = outcome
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

    private func loadingMessage(for rawURL: String) -> String {
        let host = URLComponents(string: rawURL.trimmed())?.host?.lowercased() ?? ""
        if host.contains("youtube.com") || host == "youtu.be" {
            return AppLocalization.string(
                "import.loading.youtube",
                defaultValue: "Checking the description and captions before analyzing the video...",
                locale: locale
            )
        }
        if host.contains("tiktok.com") {
            return AppLocalization.string(
                "import.loading.tiktok",
                defaultValue: "Checking the caption before using the video fallback...",
                locale: locale
            )
        }
        if host.contains("instagram.com") {
            return AppLocalization.string(
                "import.loading.instagram",
                defaultValue: "Checking the post information available for import...",
                locale: locale
            )
        }
        return AppLocalization.string(
            "import.loading.website",
            defaultValue: "Reading the structured recipe information on this page...",
            locale: locale
        )
    }

    private func importSupplementalContent() {
        runImport {
            try await YouTubeTranscriptService.shared.importContent(
                text: supplementalText,
                imageDataURLs: imageDataURLs,
                sourceURL: urlText.trimmed().isEmpty ? "manual" : urlText.trimmed()
            )
        }
    }

    private func importLocalVideo(_ url: URL) {
        guard let userID = authManager.currentUser?.id else { return }
        runImport {
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            let asset = AVURLAsset(url: url)
            let duration = try await asset.load(.duration).seconds
            guard duration <= 180 else { throw RecipeImportError.videoTooLong }
            return try await YouTubeTranscriptService.shared.importLocalVideo(
                fileURL: url,
                userID: userID
            ) { stage in
                loadingStatusText = localVideoLoadingMessage(for: stage)
            }
        }
    }

    private func localVideoLoadingMessage(for stage: LocalVideoImportStage) -> String {
        switch stage {
        case .extractingEvidence:
            return AppLocalization.string(
                "import.loading.local.extracting",
                defaultValue: "Reading text and selecting useful frames on this device...",
                locale: locale
            )
        case .analyzingEvidence:
            return AppLocalization.string(
                "import.loading.local.evidence",
                defaultValue: "Trying the extracted text and frames first...",
                locale: locale
            )
        case .reducingVideo:
            return AppLocalization.string(
                "import.loading.local.reducing",
                defaultValue: "Preparing a smaller temporary video on this device...",
                locale: locale
            )
        case .uploadingVideoFallback:
            return AppLocalization.string(
                "import.loading.local.video",
                defaultValue: "More detail is needed. Analyzing the temporary video...",
                locale: locale
            )
        }
    }

    private func runImport(_ operation: @escaping () async throws -> RecipeImportOutcome) {
        errorMessage = nil
        isLoading = true
        loadingStatusText = "Analisando a receita..."
        importTask?.cancel()
        importTask = Task {
            do {
                let outcome = try await operation()
                try Task.checkCancellation()
                await MainActor.run {
                    importedRecipes = outcome.recipes
                    importOutcome = outcome
                    isLoading = false
                    importTask = nil
                }
            } catch {
                await MainActor.run {
                    errorMessage = error.localizedDescription
                    isLoading = false
                    importTask = nil
                }
            }
        }
    }

    private func prepareImages(_ items: [PhotosPickerItem]) async {
        var encoded: [String] = []
        var totalBytes = 0
        var reachedLimit = false
        for item in items {
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data),
                  let compressed = image.preparingThumbnail(of: CGSize(width: 1200, height: 1200))?.jpegData(compressionQuality: 0.55)
            else { continue }
            if totalBytes + compressed.count > 3 * 1024 * 1024 {
                reachedLimit = true
                break
            }
            totalBytes += compressed.count
            encoded.append("data:image/jpeg;base64,\(compressed.base64EncodedString())")
        }
        await MainActor.run {
            imageDataURLs = encoded
            if reachedLimit {
                errorMessage = "Algumas capturas não foram adicionadas para manter o envio abaixo de 4 MB."
            }
        }
    }
}

// MARK: - Recipe Preview Subview

private struct RecipePreviewCard: View {
    @Bindable var recipe: Recipe
    let onSave: (Recipe) -> Void
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Título", text: $recipe.title)
                .font(.headline)

            if !recipe.summary.isEmpty {
                TextField("Resumo", text: $recipe.summary, axis: .vertical)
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
                        TextField("Quantidade", text: Binding(
                            get: { item.amount }, set: { item.amount = $0 }
                        ))
                            .fontWeight(.medium)
                            .frame(maxWidth: 110)
                        TextField("Ingrediente", text: Binding(
                            get: { item.name }, set: { item.name = $0 }
                        ))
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

                ForEach(recipe.orderedInstructions) { step in
                    HStack(alignment: .top) {
                        Text("\(step.number).")
                            .fontWeight(.bold)
                        TextField("Passo", text: Binding(
                            get: { step.text }, set: { step.text = $0 }
                        ), axis: .vertical)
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
