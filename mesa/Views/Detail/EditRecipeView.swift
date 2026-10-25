import SwiftUI
import PhotosUI

struct EditRecipeView: View {
    @EnvironmentObject private var store: RecipeStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale

    /// Receita sendo editada. `nil` significa que estamos criando uma receita nova.
    let existingRecipe: Recipe?

    private var isNewRecipe: Bool { existingRecipe == nil }

    // Campos da receita
    @State private var title: String = ""
    @State private var summary: String = ""
    @State private var source: String = ""
    @State private var servings: Int = 1
    @State private var prepTimeMinutes: Int = 15
    @State private var tagsDraft = TagsDraft()

    // Listas editáveis
    @State private var ingredients: [Ingredient] = []
    @State private var instructions: [InstructionStep] = []

    // Seleção de Imagem
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var recipeUIImage: UIImage?
    @State private var generatedCover: UIImage?
    @State private var isGeneratingCover = false
    @State private var coverError: String?
    @State private var coverTask: Task<Void, Never>?

    // Inputs para novos itens
    @State private var newIngredientAmount: String = ""
    @State private var newIngredientName: String = ""
    @State private var newInstructionText: String = ""

    // Reordenar usa o modo de edição nativo; fora dele, o swipe nativo exclui a linha.
    @State private var listEditMode: EditMode = .inactive

    private var reorderToggleButton: some View {
        Button {
            withAnimation { listEditMode = listEditMode.isEditing ? .inactive : .active }
        } label: {
            Label(listEditMode.isEditing ? "Done" : "Reorder",
                  systemImage: listEditMode.isEditing ? "checkmark" : "arrow.up.arrow.down")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.appAccent)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color.appAccent.opacity(0.15)))
        }
        .buttonStyle(.plain)
        .textCase(nil)
    }

    /// - Parameter recipe: passe uma receita existente para editar, ou `nil` para criar uma nova.
    init(recipe: Recipe? = nil) {
        self.existingRecipe = recipe

        guard let recipe else {
            // Estado inicial em branco para uma receita nova
            return
        }

        _title = State(initialValue: recipe.title)
        _summary = State(initialValue: recipe.summary)
        _source = State(initialValue: recipe.source)
        _servings = State(initialValue: recipe.servings)
        _prepTimeMinutes = State(initialValue: recipe.prepTimeMinutes)
        _tagsDraft = State(initialValue: TagsDraft(text: recipe.tags.joined(separator: ", ")))
        // Cópias evitam alterar o banco antes de a pessoa tocar em “Save”.
        _ingredients = State(initialValue: recipe.orderedIngredients.enumerated().map { index, ingredient in
            Ingredient(position: index, amount: ingredient.amount, name: ingredient.name)
        })
        _instructions = State(initialValue: recipe.orderedInstructions.map {
            InstructionStep(number: $0.number, text: $0.text)
        })
        // Carrega os dados da foto existente, se houver
        if let data = recipe.imageData, let image = UIImage(data: data) {
            _recipeUIImage = State(initialValue: image)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                // MARK: - Foto da Receita
                Section {
                    VStack(spacing: 8) {
                        ZStack(alignment: .bottomTrailing) {
                            if let recipeUIImage {
                                Image(uiImage: recipeUIImage)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(height: 180)
                                    .frame(maxWidth: .infinity)
                                    .clipShape(RoundedRectangle(cornerRadius: 16))
                            } else if let existingRecipe {
                                RecipeImage(imageName: existingRecipe.imageName, imageData: existingRecipe.imageData)
                                    .frame(height: 180)
                                    .frame(maxWidth: .infinity)
                                    .clipShape(RoundedRectangle(cornerRadius: 16))
                            } else {
                                // Receita nova ainda sem foto
                                RoundedRectangle(cornerRadius: 16)
                                    .fill(Color.appChip.opacity(0.5))
                                    .frame(height: 180)
                                    .frame(maxWidth: .infinity)
                                    .overlay {
                                        VStack(spacing: 6) {
                                            Image(systemName: "photo.badge.plus")
                                                .font(.system(size: 32))
                                            Text("Add a photo")
                                                .font(.caption.weight(.medium))
                                        }
                                        .foregroundStyle(Color.appTextSecondary)
                                    }
                            }

                            PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                                HStack(spacing: 6) {
                                    Image(systemName: "camera.fill")
                                    Text("Change Photo")
                                        .font(.caption.weight(.semibold))
                                }
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(Capsule().fill(Color.appAccent))
                                .shadow(radius: 3)
                            }
                            .padding(10)
                        }
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }

                Section {
                    Button {
                        coverTask = Task { await generateCover() }
                    } label: {
                        HStack(spacing: 8) {
                            if isGeneratingCover {
                                ProgressView().tint(.white)
                            } else {
                                Image(systemName: "sparkles")
                            }
                            Text(isGeneratingCover ? "Generating cover…" : "Generate AI cover")
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Capsule().fill(Color.appAccent))
                    }
                    .buttonStyle(.plain)
                    .disabled(isGeneratingCover || title.trimmed().isEmpty || ingredients.isEmpty)
                    .opacity(isGeneratingCover || title.trimmed().isEmpty || ingredients.isEmpty ? 0.5 : 1)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                    if let coverError {
                        Text(coverError).font(.footnote).foregroundStyle(.red)
                    }
                } footer: {
                    Text("Overhead view, white background and white dish. Up to 10 attempts per day. Add a title and ingredients first.")
                }

                // MARK: - Informações Básicas
                Section {
                    HStack(spacing: 12) {
                        Image(systemName: "text.book.closed.fill")
                            .foregroundStyle(Color.appAccent)
                            .frame(width: 24)
                        TextField("Title", text: $title)
                    }

                    HStack(spacing: 12) {
                        Image(systemName: "text.alignleft")
                            .foregroundStyle(Color.appAccent)
                            .frame(width: 24)
                        TextField("Summary", text: $summary, axis: .vertical)
                            .lineLimit(2...4)
                    }

                    HStack(spacing: 12) {
                        Image(systemName: "link")
                            .foregroundStyle(Color.appAccent)
                            .frame(width: 24)
                        TextField("Source (e.g. Grandma's Book)", text: $source)
                    }
                } header: {
                    Text("Basic Info")
                }

                // MARK: - Porções e Tempo
                Section {
                    HStack(spacing: 12) {
                        Image(systemName: "person.2.fill")
                            .foregroundStyle(Color.appAccent)
                            .frame(width: 24)
                        Stepper(value: $servings, in: 1...20) {
                            HStack {
                                Text("Servings")
                                Spacer()
                                Text("\(servings)")
                                    .monospacedDigit()
                                    .foregroundStyle(Color.appTextSecondary)
                            }
                        }
                    }

                    HStack(spacing: 12) {
                        Image(systemName: "clock.fill")
                            .foregroundStyle(Color.appAccent)
                            .frame(width: 24)
                        Stepper(value: $prepTimeMinutes, in: 5...480, step: 5) {
                            HStack {
                                Text("Prep time")
                                Spacer()
                                Text("\(prepTimeMinutes)m")
                                    .monospacedDigit()
                                    .foregroundStyle(Color.appTextSecondary)
                            }
                        }
                    }
                } header: {
                    Text("Servings & Time")
                }

                // MARK: - Tags
                Section {
                    HStack(spacing: 12) {
                        Image(systemName: "tag.fill")
                            .foregroundStyle(Color.appAccent)
                            .frame(width: 24)
                        TagsTextField(draft: tagsDraft)
                    }
                } header: {
                    Text("Tags (comma separated)")
                }

                // MARK: - Ingredientes
                Section {
                    ForEach($ingredients) { $ingredient in
                        HStack(spacing: 10) {
                            TextField("Qty", text: $ingredient.amount)
                                .font(.subheadline.weight(.semibold))
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                                .background(Color.appChip)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                .frame(width: 90)

                            TextField("Ingredient name", text: $ingredient.name)
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                deleteIngredient(id: ingredient.id)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                    .onMove(perform: moveIngredients)

                    // Área para adicionar ingrediente com campos visivelmente destacados
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Add New Ingredient")
                            .font(.caption.bold())
                            .foregroundStyle(Color.appTextSecondary)

                        HStack(spacing: 8) {
                            TextField("Amount", text: $newIngredientAmount)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(Color.appChip.opacity(0.6))
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                .frame(width: 95)

                            TextField("Ingredient name", text: $newIngredientName)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(Color.appChip.opacity(0.6))
                                .clipShape(RoundedRectangle(cornerRadius: 8))

                            Button {
                                addIngredient()
                            } label: {
                                Image(systemName: "plus.circle.fill")
                                    .font(.title2)
                                    .foregroundStyle(Color.appAccent)
                            }
                            .disabled(newIngredientName.trimmed().isEmpty)
                        }
                    }
                    .padding(.vertical, 4)
                } header: {
                    HStack {
                        Text("Ingredients")
                        Spacer()
                        reorderToggleButton
                    }
                }

                // MARK: - Modo de Preparo
                Section {
                    ForEach($instructions) { $step in
                        HStack(alignment: .top, spacing: 10) {
                            Text("\(step.number).")
                                .font(.headline)
                                .foregroundStyle(Color.appAccent)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .frame(minWidth: 30, alignment: .leading)

                            TextField("Instruction step", text: $step.text, axis: .vertical)
                                .lineLimit(1...6)
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                deleteInstruction(id: step.id)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                    .onMove(perform: moveInstructions)

                    // Área de digitação com expansão vertical e quebra de linha
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Add Step \(instructions.count + 1)")
                            .font(.caption.bold())
                            .foregroundStyle(Color.appTextSecondary)

                        HStack(alignment: .bottom, spacing: 10) {
                            TextField("Describe the instruction step...", text: $newInstructionText, axis: .vertical)
                                .lineLimit(2...6)
                                .padding(10)
                                .background(Color.appChip.opacity(0.6))
                                .clipShape(RoundedRectangle(cornerRadius: 10))

                            Button {
                                addInstruction()
                            } label: {
                                Image(systemName: "plus.circle.fill")
                                    .font(.title2)
                                    .foregroundStyle(Color.appAccent)
                            }
                            .padding(.bottom, 4)
                            .disabled(newInstructionText.trimmed().isEmpty)
                        }
                    }
                    .padding(.vertical, 4)
                } header: {
                    HStack {
                        Text("Instructions")
                        Spacer()
                        reorderToggleButton
                    }
                }
            }
            .navigationTitle(isNewRecipe
                             ? AppLocalization.string("New Recipe", defaultValue: "New Recipe", locale: locale)
                             : AppLocalization.string("Edit Recipe", defaultValue: "Edit Recipe", locale: locale))
            .navigationBarTitleDisplayMode(.inline)
            .environment(\.editMode, $listEditMode)
            .onChange(of: selectedPhotoItem) { newItem in
                Task {
                    if let data = try? await newItem?.loadTransferable(type: Data.self),
                       let uiImage = UIImage(data: data) {
                        await MainActor.run {
                            self.recipeUIImage = uiImage
                        }
                    }
                }
            }
            .onDisappear { coverTask?.cancel() }
            .sheet(isPresented: Binding(get: { generatedCover != nil }, set: { if !$0 { generatedCover = nil } })) {
                NavigationStack {
                    VStack(spacing: 20) {
                        if let generatedCover {
                            Image(uiImage: generatedCover).resizable().scaledToFit()
                        }
                        Text("AI-generated illustration of your recipe.").font(.footnote)
                        Button("Use as cover") {
                            recipeUIImage = generatedCover
                            generatedCover = nil
                        }
                        .buttonStyle(.borderedProminent)
                        Button("Discard") { generatedCover = nil }
                    }
                    .padding()
                    .navigationTitle("Cover preview")
                    .navigationBarTitleDisplayMode(.inline)
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Text(AppLocalization.string("Cancel", defaultValue: "Cancel", locale: locale))
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        saveChanges()
                    } label: {
                        Text(isNewRecipe
                             ? AppLocalization.string("Add", defaultValue: "Add", locale: locale)
                             : AppLocalization.string("Save", defaultValue: "Save", locale: locale))
                    }
                    .bold()
                    .disabled(title.trimmed().isEmpty)
                }
            }
        }
    }

    // MARK: - Auxiliares

    @MainActor
    private func generateCover() async {
        isGeneratingCover = true
        coverError = nil
        defer { isGeneratingCover = false }
        do {
            let data = try await RecipeCoverService.generate(
                title: title,
                ingredients: ingredients.map { "\($0.amount) \($0.name)" }.joined(separator: ", "),
                instructions: instructions.map(\.text).joined(separator: ". "))
            try Task.checkCancellation()
            guard let image = UIImage(data: data) else { throw URLError(.cannotDecodeContentData) }
            generatedCover = image
        } catch {
            if !Task.isCancelled {
                coverError = (error as NSError).domain == "RecipeCover" ? error.localizedDescription :
                    AppLocalization.string("Cover generation is unavailable. Please try again later.",
                                           defaultValue: "Cover generation is unavailable. Please try again later.")
            }
        }
    }

    private func addIngredient() {
        guard !newIngredientName.trimmed().isEmpty else { return }
        let newIng = Ingredient(
            id: UUID(),
            amount: newIngredientAmount.trimmed(),
            name: newIngredientName.trimmed()
        )
        ingredients.append(newIng)
        normalizeIngredientPositions()
        newIngredientAmount = ""
        newIngredientName = ""
    }

    private func deleteIngredient(id: UUID) {
        ingredients.removeAll { $0.id == id }
        normalizeIngredientPositions()
    }

    private func moveIngredients(from source: IndexSet, to destination: Int) {
        ingredients.move(fromOffsets: source, toOffset: destination)
        normalizeIngredientPositions()
    }

    private func normalizeIngredientPositions() {
        for index in ingredients.indices {
            ingredients[index].position = index
        }
    }

    private func addInstruction() {
        guard !newInstructionText.trimmed().isEmpty else { return }
        let newStep = InstructionStep(
            id: UUID(),
            number: instructions.count + 1,
            text: newInstructionText.trimmed()
        )
        instructions.append(newStep)
        newInstructionText = ""
    }

    private func deleteInstruction(id: UUID) {
        instructions.removeAll { $0.id == id }
        for index in instructions.indices {
            instructions[index].number = index + 1
        }
    }

    private func moveInstructions(from source: IndexSet, to destination: Int) {
        instructions.move(fromOffsets: source, toOffset: destination)
        for index in instructions.indices {
            instructions[index].number = index + 1
        }
    }

    private func saveChanges() {
        let parsedTags = tagsDraft.text
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        // Ponto de partida: os dados da receita existente, ou uma receita em branco se for nova
        let result = existingRecipe ?? Recipe(
            title: "",
            summary: "",
            imageName: "",
            source: "",
            tags: [],
            prepTimeMinutes: 0,
            servings: 1
        )

        result.title = title.trimmed()
        result.summary = summary.trimmed()
        result.source = source.trimmed()
        result.servings = servings
        result.prepTimeMinutes = prepTimeMinutes
        result.tags = parsedTags
        normalizeIngredientPositions()
        result.ingredients = ingredients
        result.instructions = instructions

        // Salva os bytes da imagem selecionada
        if let recipeUIImage {
            result.imageData = recipeUIImage
                .resizedToFit(maxDimension: 1600)
                .jpegData(compressionQuality: 0.8)
        }

        if isNewRecipe {
            store.add(result)
        } else {
            store.update(result)
        }
        dismiss()
    }
}

/// Mantém a digitação das tags fora da renderização pesada do formulário.
private final class TagsDraft {
    var text: String

    init(text: String = "") {
        self.text = text
    }
}

private struct TagsTextField: View {
    let draft: TagsDraft

    var body: some View {
        TextField(
            "e.g. Pasta, Italian, Quick",
            text: Binding(get: { draft.text }, set: { draft.text = $0 })
        )
        .textInputAutocapitalization(.words)
        .autocorrectionDisabled()
    }
}

private extension String {
    func trimmed() -> String {
        self.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
