import SwiftUI
import Supabase

struct RecipeListsView: View {
    @EnvironmentObject private var store: RecipeStore
    let onOpenAll: () -> Void
    let onOpenFavorites: () -> Void
    let onOpenList: (UUID) -> Void

    @State private var isCreatingList = false
    @State private var listBeingEdited: RecipeList?
    @State private var listToDelete: RecipeList?

    var body: some View {
        List {
            HStack {
                Text("Lists")
                    .font(.largeTitle.bold())
                    .foregroundStyle(Color.appTextPrimary)

                Spacer()

                Button {
                    isCreatingList = true
                } label: {
                    Image(systemName: "plus")
                        .font(.headline)
                        .foregroundStyle(Color.appOnAccent)
                        .frame(width: 42, height: 42)
                        .background(Circle().fill(Color.appAccent))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Create List"))
            }
            .listRowStyle()

            Section("Automatic") {
                listRow(
                    title: AppLocalization.string("lists.all", defaultValue: "All Recipes"),
                    icon: "fork.knife",
                    count: store.recipes.count,
                    action: onOpenAll
                )
                listRow(
                    title: AppLocalization.string("tab.favorites", defaultValue: "Favorites"),
                    icon: "heart.fill",
                    count: store.recipes.filter(\.isFavorite).count,
                    action: onOpenFavorites
                )
            }

            Section("My Lists") {
                if store.lists.isEmpty {
                    ContentUnavailableView(
                        "No Lists Yet",
                        systemImage: "folder",
                        description: Text("Create a list to organize recipes for any occasion.")
                    )
                    .foregroundStyle(Color.appTextSecondary)
                    .listRowBackground(Color.clear)
                } else {
                    ForEach(store.lists) { list in
                        listRow(
                            title: list.name,
                            icon: list.iconName,
                            color: Color(hex: list.colorHex.replacingOccurrences(of: "#", with: "")),
                            count: list.recipes.count,
                            action: { onOpenList(list.id) }
                        )
                        .swipeActions(allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                listToDelete = list
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }

                            Button {
                                listBeingEdited = list
                            } label: {
                                Label("Edit", systemImage: "pencil")
                            }
                            .tint(Color.appAccent)
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color.appBackground)
        .safeAreaInset(edge: .bottom) { Color.clear.frame(height: 90) }
        .sheet(isPresented: $isCreatingList) {
            RecipeListEditorView()
        }
        .sheet(item: $listBeingEdited) { list in
            RecipeListEditorView(list: list)
        }
        .confirmationDialog(
            "Delete List?",
            isPresented: Binding(
                get: { listToDelete != nil },
                set: { if !$0 { listToDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete List", role: .destructive) {
                if let listToDelete { store.deleteList(listToDelete) }
                listToDelete = nil
            }
            Button("Cancel", role: .cancel) { listToDelete = nil }
        } message: {
            Text("The recipes will remain in your collection.")
        }
    }

    private func listRow(
        title: String,
        icon: String,
        color: Color = Color.appAccent,
        count: Int,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(color)
                    .frame(width: 46, height: 46)
                    .background(RoundedRectangle(cornerRadius: 14).fill(color.opacity(0.14)))

                Text(title)
                    .font(.headline)
                    .foregroundStyle(Color.appTextPrimary)

                Spacer()

                Text(recipeCount(count))
                    .font(.subheadline)
                    .foregroundStyle(Color.appTextSecondary)

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.appTextSecondary)
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 20).fill(Color.appSurface))
        }
        .buttonStyle(.plain)
        .listRowStyle()
    }

    private func recipeCount(_ count: Int) -> String {
        let format = count == 1
            ? AppLocalization.string("lists.recipe_count.one", defaultValue: "%lld recipe")
            : AppLocalization.string("lists.recipe_count.other", defaultValue: "%lld recipes")
        return String(format: format, Int64(count))
    }
}

struct RecipeListDetailView: View {
    @EnvironmentObject private var store: RecipeStore
    @EnvironmentObject private var authManager: AuthManager
    @Environment(\.dismiss) private var dismiss
    let listID: UUID

    @State private var selectedRecipeID: UUID?
    @State private var isEditingMembership = false
    @State private var isEditingList = false

    private var list: RecipeList? { store.lists.first { $0.id == listID } }

    var body: some View {
        Group {
            if let list {
                List {
                    if list.recipes.isEmpty {
                        ContentUnavailableView(
                            "This List Is Empty",
                            systemImage: "folder",
                            description: Text("Add recipes using the button above.")
                        )
                        .foregroundStyle(Color.appTextSecondary)
                        .listRowBackground(Color.clear)
                    } else {
                        ForEach(list.recipes.sorted { $0.createdAt > $1.createdAt }) { recipe in
                            Button { selectedRecipeID = recipe.id } label: {
                                RecipeCardView(
                                    recipe: recipe,
                                    currentUserID: authManager.currentUser?.id
                                )
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.plain)
                            .listRowStyle(bottom: 14)
                            .swipeActions(allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    store.remove(recipe, from: list)
                                } label: {
                                    Label("Remove", systemImage: "folder.badge.minus")
                                }
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .background(Color.appBackground)
                .navigationTitle(list.name)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { isEditingMembership = true } label: {
                            Image(systemName: "plus")
                        }
                        .accessibilityLabel(Text("Add Recipes"))
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { isEditingList = true } label: {
                            Image(systemName: "ellipsis")
                        }
                        .accessibilityLabel(Text("Edit List"))
                    }
                }
                .sheet(isPresented: $isEditingMembership) {
                    RecipeListMembershipView(listID: listID)
                }
                .sheet(isPresented: $isEditingList) {
                    RecipeListEditorView(list: list)
                }
                .navigationDestination(item: $selectedRecipeID) { recipeID in
                    RecipeDetailView(recipeID: recipeID)
                }
            } else {
                ContentUnavailableView("List Not Found", systemImage: "folder.badge.questionmark")
                    .onAppear { dismiss() }
            }
        }
    }
}

private struct RecipeListEditorView: View {
    @EnvironmentObject private var store: RecipeStore
    @Environment(\.dismiss) private var dismiss

    private let listID: UUID?
    @State private var name: String
    @State private var iconName: String
    @State private var colorHex: String
    @State private var showsValidationError = false

    private let icons = [
        "folder.fill", "fork.knife", "birthday.cake.fill", "cup.and.saucer.fill",
        "takeoutbag.and.cup.and.straw.fill", "leaf.fill", "heart.fill", "star.fill",
    ]
    private let colors = ["#F58A1F", "#E85D4A", "#E2A72E", "#5A9C68", "#4D89C8", "#8B6FC0"]

    init(list: RecipeList? = nil) {
        listID = list?.id
        _name = State(initialValue: list?.name ?? "")
        _iconName = State(initialValue: list?.iconName ?? "folder.fill")
        _colorHex = State(initialValue: list?.colorHex ?? "#F58A1F")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("List Name", text: $name)
                }

                Section("Icon") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 14) {
                        ForEach(icons, id: \.self) { icon in
                            Button { iconName = icon } label: {
                                Image(systemName: icon)
                                    .font(.title3)
                                    .foregroundStyle(iconName == icon ? Color.appOnAccent : selectedColor)
                                    .frame(width: 52, height: 52)
                                    .background(
                                        RoundedRectangle(cornerRadius: 15)
                                            .fill(iconName == icon ? selectedColor : selectedColor.opacity(0.12))
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 6)
                }

                Section("Color") {
                    HStack(spacing: 14) {
                        ForEach(colors, id: \.self) { hex in
                            Button { colorHex = hex } label: {
                                Circle()
                                    .fill(Color(hex: hex.replacingOccurrences(of: "#", with: "")))
                                    .frame(width: 38, height: 38)
                                    .overlay {
                                        if colorHex == hex {
                                            Image(systemName: "checkmark")
                                                .font(.caption.bold())
                                                .foregroundStyle(.white)
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }

                if showsValidationError {
                    Text("A list with this name already exists.")
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.appBackground)
            .navigationTitle(listID == nil ? "New List" : "Edit List")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private var selectedColor: Color {
        Color(hex: colorHex.replacingOccurrences(of: "#", with: ""))
    }

    private func save() {
        let succeeded: Bool
        if let listID, let list = store.lists.first(where: { $0.id == listID }) {
            succeeded = store.updateList(
                list,
                name: name,
                iconName: iconName,
                colorHex: colorHex
            )
        } else {
            succeeded = store.createList(
                name: name,
                iconName: iconName,
                colorHex: colorHex
            ) != nil
        }

        if succeeded {
            dismiss()
        } else {
            showsValidationError = true
        }
    }
}

private struct RecipeListMembershipView: View {
    @EnvironmentObject private var store: RecipeStore
    @Environment(\.dismiss) private var dismiss
    let listID: UUID

    @State private var selectedRecipeIDs: Set<UUID> = []

    private var list: RecipeList? { store.lists.first { $0.id == listID } }

    var body: some View {
        NavigationStack {
            List(store.recipes) { recipe in
                Button {
                    if selectedRecipeIDs.contains(recipe.id) {
                        selectedRecipeIDs.remove(recipe.id)
                    } else {
                        selectedRecipeIDs.insert(recipe.id)
                    }
                } label: {
                    HStack(spacing: 12) {
                        RecipeImage(imageName: recipe.imageName, imageData: recipe.imageData)
                            .frame(width: 58, height: 58)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        Text(recipe.title)
                            .foregroundStyle(Color.appTextPrimary)
                        Spacer()
                        Image(systemName: selectedRecipeIDs.contains(recipe.id) ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(selectedRecipeIDs.contains(recipe.id) ? Color.appAccent : Color.appTextSecondary)
                    }
                }
                .buttonStyle(.plain)
                .listRowBackground(Color.appSurface)
            }
            .scrollContentBackground(.hidden)
            .background(Color.appBackground)
            .navigationTitle("Add Recipes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        saveMembership()
                        dismiss()
                    }
                }
            }
            .onAppear {
                selectedRecipeIDs = Set(list?.recipes.map(\.id) ?? [])
            }
        }
    }

    private func saveMembership() {
        guard let list else { return }
        store.setRecipes(in: list, recipeIDs: selectedRecipeIDs)
    }
}

private extension View {
    func listRowStyle(bottom: CGFloat = 8) -> some View {
        listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: bottom, trailing: 20))
    }
}
