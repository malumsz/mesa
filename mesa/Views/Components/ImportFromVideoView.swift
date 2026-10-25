import SwiftUI
import UniformTypeIdentifiers
import AVFoundation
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
    @State private var showingVideoPicker = false
    @State private var didStartSharedImport = false
    @State private var importTask: Task<Void, Never>?
    @FocusState private var isURLFocused: Bool

    init(initialURL: String = "", onSaveRecipe: ((Recipe) -> Bool)? = nil) {
        _urlText = State(initialValue: initialURL)
        self.onSaveRecipe = onSaveRecipe
    }

    private var canImport: Bool {
        !urlText.trimmed().isEmpty && !isLoading && !isQuotaExhausted
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    linkCard
                    savedVideoRow

                    ImportStatusSection(
                        isLoading: isLoading,
                        loadingText: loadingStatusText,
                        errorMessage: errorMessage,
                        isQuotaExhausted: isQuotaExhausted,
                        outcome: importOutcome,
                        needsInputFallback: "Não consegui ler a receita só pelo link. Escolha o vídeo salvo ou use Importar de foto."
                    )

                    ImportedRecipesSection(recipes: importedRecipes) { savedRecipe in
                        let didSave = onSaveRecipe?(savedRecipe) ?? store.add(savedRecipe)
                        if didSave {
                            dismiss()
                        } else {
                            errorMessage = RecipeImportError.duplicateRecipe.localizedDescription
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 24)
                .animation(.smooth(duration: 0.3), value: importedRecipes.count)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color.appBackground)
            .navigationTitle("Import from Video")
            .navigationBarTitleDisplayMode(.inline)
            .importBottomBar {
                ImportPrimaryButton(
                    title: "Importar",
                    systemImage: "arrow.down.circle",
                    isLoading: isLoading
                ) {
                    importRecipe()
                }
                .disabled(!canImport)
            }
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
            }
        }
    }

    // MARK: - Seções

    private var linkCard: some View {
        ImportCard(
            "Link do vídeo",
            footer: "YouTube, TikTok, Instagram ou uma página de receita."
        ) {
            HStack(spacing: 10) {
                Image(systemName: "link")
                    .foregroundStyle(Color.appAccent)

                TextField("Cole o link aqui", text: $urlText)
                    .font(MesaTypography.subtitle.weight(.regular))
                    .foregroundStyle(Color.appTextPrimary)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .submitLabel(.go)
                    .focused($isURLFocused)
                    .onSubmit {
                        if canImport { importRecipe() }
                    }

                if urlText.isEmpty {
                    PasteButton(payloadType: String.self) { strings in
                        if let first = strings.first {
                            urlText = first.trimmed()
                        }
                    }
                    .labelStyle(.iconOnly)
                    .buttonBorderShape(.capsule)
                    .tint(Color.appAccent)
                } else {
                    Button {
                        urlText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(Color.appTextSecondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Capsule().fill(Color.appChip))
        }
    }

    private var savedVideoRow: some View {
        Button {
            chooseSavedVideo()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "video.fill")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Color.appAccent)
                    .frame(width: 46, height: 46)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.appAccent.opacity(0.14)))

                VStack(alignment: .leading, spacing: 2) {
                    Text("Escolher vídeo salvo")
                        .font(MesaTypography.title)
                        .foregroundStyle(Color.appTextPrimary)
                    Text("Até 3 min e 100 MB")
                        .font(MesaTypography.caption)
                        .foregroundStyle(Color.appTextSecondary)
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
        .disabled(isLoading || isQuotaExhausted)
    }

    // MARK: - Ações

    private func chooseSavedVideo() {
        if authManager.isAuthenticated {
            showingVideoPicker = true
        } else {
            errorMessage = AppLocalization.string(
                "import.error.login_video",
                defaultValue: "Sign in to import a saved video.",
                locale: locale
            )
        }
    }

    private func importRecipe() {
        isURLFocused = false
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
        importedRecipes = []
        importOutcome = nil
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
                    if case RecipeImportError.quotaExhausted = error {
                        isQuotaExhausted = true
                        errorMessage = nil
                    } else {
                        errorMessage = error.localizedDescription
                    }
                    isLoading = false
                    importTask = nil
                }
            }
        }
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
