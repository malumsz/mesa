import SwiftUI
import PhotosUI

struct ImportFromPhotoView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @EnvironmentObject private var store: RecipeStore

    var onSaveRecipe: ((Recipe) -> Bool)?

    private let maxImages = 6

    @State private var notesText = ""
    @State private var selectedImages: [PhotosPickerItem] = []
    @State private var previews: [UIImage] = []
    @State private var imageDataURLs: [String] = []
    @State private var isPreparingImages = false

    @State private var isLoading = false
    @State private var loadingStatusText = ""
    @State private var errorMessage: String?
    @State private var isQuotaExhausted = false
    @State private var importedRecipes: [Recipe] = []
    @State private var importOutcome: RecipeImportOutcome?

    @State private var prepareTask: Task<Void, Never>?
    @State private var importTask: Task<Void, Never>?
    @FocusState private var isNotesFocused: Bool

    init(onSaveRecipe: ((Recipe) -> Bool)? = nil) {
        self.onSaveRecipe = onSaveRecipe
    }

    private var canAnalyze: Bool {
        !isLoading && !isQuotaExhausted && !isPreparingImages &&
            (!imageDataURLs.isEmpty || !notesText.trimmed().isEmpty)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    photosCard
                    notesCard

                    ImportStatusSection(
                        isLoading: isLoading,
                        loadingText: loadingStatusText,
                        errorMessage: errorMessage,
                        isQuotaExhausted: isQuotaExhausted,
                        outcome: importOutcome,
                        needsInputFallback: "Adicione mais fotos nítidas ou cole o texto da receita para completar."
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
            .navigationTitle("Import from Photo")
            .navigationBarTitleDisplayMode(.inline)
            .importBottomBar {
                ImportPrimaryButton(
                    title: "Analisar receita",
                    systemImage: "sparkles",
                    isLoading: isLoading
                ) {
                    analyze()
                }
                .disabled(!canAnalyze)
            }
            .onAppear {
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("-simulateQuotaExhausted") {
                    isQuotaExhausted = true
                }
                #endif
            }
            .onDisappear {
                importTask?.cancel()
                prepareTask?.cancel()
            }
            .onChange(of: selectedImages) { _, items in
                prepareTask?.cancel()
                prepareTask = Task { await prepareImages(items) }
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

    // MARK: - Fotos

    private var photosCard: some View {
        ImportCard(
            "Fotos",
            footer: "Até 6 imagens: capturas de tela, foto de um livro ou do caderno de receitas."
        ) {
            if previews.isEmpty && !isPreparingImages {
                emptyPicker
            } else {
                thumbnailStrip
            }
        }
    }

    private var emptyPicker: some View {
        PhotosPicker(selection: $selectedImages, maxSelectionCount: maxImages, matching: .images) {
            VStack(spacing: 8) {
                Image(systemName: "photo.on.rectangle.angled")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(Color.appAccent)

                Text("Escolher fotos")
                    .font(MesaTypography.title)
                    .foregroundStyle(Color.appTextPrimary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 30)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.appAccent.opacity(0.08)))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(
                        Color.appAccent.opacity(0.4),
                        style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])
                    )
            )
        }
        .buttonStyle(.plain)
    }

    private var thumbnailStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(Array(previews.enumerated()), id: \.offset) { index, image in
                    thumbnail(image, index: index)
                }

                if isPreparingImages {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.appChip)
                        .frame(width: 92, height: 92)
                        .overlay { ProgressView().tint(Color.appAccent) }
                }

                if previews.count < maxImages {
                    PhotosPicker(selection: $selectedImages, maxSelectionCount: maxImages, matching: .images) {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color.appChip)
                            .frame(width: 92, height: 92)
                            .overlay {
                                Image(systemName: "plus")
                                    .font(.title3.weight(.semibold))
                                    .foregroundStyle(Color.appAccent)
                            }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)
        }
        .scrollFade(.horizontal, leading: 16, trailing: 16)
        .animation(.smooth(duration: 0.25), value: previews.count)
    }

    private func thumbnail(_ image: UIImage, index: Int) -> some View {
        Image(uiImage: image)
            .resizable()
            .scaledToFill()
            .frame(width: 92, height: 92)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(alignment: .topTrailing) {
                Button {
                    remove(at: index)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(.black.opacity(0.55)))
                        .padding(6)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Remover foto"))
            }
    }

    // MARK: - Texto

    private var notesCard: some View {
        ImportCard(
            "Texto (opcional)",
            footer: "Cole a legenda, os ingredientes ou o modo de preparo para ajudar na leitura."
        ) {
            TextEditor(text: $notesText)
                .focused($isNotesFocused)
                .scrollContentBackground(.hidden)
                .font(MesaTypography.subtitle.weight(.regular))
                .foregroundStyle(Color.appTextPrimary)
                .frame(minHeight: 110)
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.appChip))
                .overlay(alignment: .topLeading) {
                    if notesText.isEmpty {
                        Text("Cole aqui o texto da receita")
                            .font(MesaTypography.subtitle.weight(.regular))
                            .foregroundStyle(Color.appTextSecondary)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 16)
                            .allowsHitTesting(false)
                    }
                }
        }
    }

    // MARK: - Ações

    private func remove(at index: Int) {
        guard selectedImages.indices.contains(index) else { return }
        let isAligned = previews.count == selectedImages.count
            && imageDataURLs.count == selectedImages.count
        selectedImages.remove(at: index)
        if isAligned {
            previews.remove(at: index)
            imageDataURLs.remove(at: index)
        }
    }

    private func analyze() {
        isNotesFocused = false
        errorMessage = nil
        importedRecipes = []
        importOutcome = nil
        isLoading = true
        loadingStatusText = "Analisando a receita..."

        let text = notesText
        let images = imageDataURLs

        importTask?.cancel()
        importTask = Task {
            do {
                let outcome = try await YouTubeTranscriptService.shared.importContent(
                    text: text,
                    imageDataURLs: images,
                    sourceURL: "manual"
                )

                try Task.checkCancellation()
                await MainActor.run {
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

    private func prepareImages(_ items: [PhotosPickerItem]) async {
        isPreparingImages = true

        var encoded: [String] = []
        var thumbnails: [UIImage] = []
        var totalBytes = 0
        var reachedLimit = false

        for item in items {
            if Task.isCancelled { return }
            guard let data = try? await item.loadTransferable(type: Data.self) else { continue }

            // Decodifica e comprime fora da main thread.
            let result = await Task.detached(priority: .userInitiated) {
                Self.encode(data)
            }.value

            guard let result, let thumbnail = UIImage(data: result.thumbnail) else { continue }

            if totalBytes + result.upload.count > 3 * 1024 * 1024 {
                reachedLimit = true
                break
            }
            totalBytes += result.upload.count
            encoded.append("data:image/jpeg;base64,\(result.upload.base64EncodedString())")
            thumbnails.append(thumbnail)
        }

        if Task.isCancelled { return }

        imageDataURLs = encoded
        previews = thumbnails
        isPreparingImages = false
        if reachedLimit {
            errorMessage = "Algumas fotos não foram adicionadas para manter o envio abaixo de 4 MB."
        }
    }

    nonisolated private static func encode(_ data: Data) -> (upload: Data, thumbnail: Data)? {
        guard let image = UIImage(data: data),
              let upload = image
                .preparingThumbnail(of: CGSize(width: 1200, height: 1200))?
                .jpegData(compressionQuality: 0.55),
              let thumbnail = image
                .preparingThumbnail(of: CGSize(width: 320, height: 320))?
                .jpegData(compressionQuality: 0.8)
        else { return nil }
        return (upload, thumbnail)
    }
}

private extension String {
    func trimmed() -> String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

#Preview {
    ImportFromPhotoView { recipe in
        print("Receita salva:", recipe.title)
        return true
    }
    .environmentObject(RecipeStore())
}
