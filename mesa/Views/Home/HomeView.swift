import SwiftUI
import Supabase

struct HomeView: View {

    @EnvironmentObject private var store: RecipeStore
    @EnvironmentObject private var authManager: AuthManager
    @EnvironmentObject private var sharedImportInbox: SharedImportInbox
    @EnvironmentObject private var recipeShareInbox: RecipeShareInbox
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("appLanguage") private var appLanguage = AppLanguage.portugueseBrazil.rawValue

    @State private var searchText: String = ""
    @State private var selectedCategory: String = "See All"
    @State private var selectedTab: AppTab = .recipes
    @State private var showingAddOptions = false
    @State private var showingAddRecipe = false
    @State private var showingImportFromVideo = false
    @State private var recipeToDelete: Recipe?
    @State private var showDeleteConfirmation = false
    @State private var selectedRecipeID: UUID?
    @State private var selectedListID: UUID?
    @State private var sharedImportURL: String?
    @State private var recommendationDate = Date()

    private var shouldShowRecommendations: Bool {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            selectedCategory == "See All" &&
            !store.recipes.isEmpty
    }

    private var recommendedRecipes: [Recipe] {
        RecipeRecommendationService.shared.recommendations(
            from: store.recipes,
            at: recommendationDate,
            limit: 3
        )
    }

    private var filteredRecipes: [Recipe] {
        store.recipes.filter { recipe in
            let matchesCategory =
                selectedCategory == "See All" ||
                recipe.tags.contains(selectedCategory)

            let matchesSearch =
                searchText.isEmpty ||
                recipe.title.localizedCaseInsensitiveContains(searchText)

            return matchesCategory && matchesSearch
        }
    }

    var body: some View {
        NavigationStack {

            ZStack(alignment: .bottom) {

                Color.appBackground
                    .ignoresSafeArea()
                

                currentTabContent

                CustomTabBar(selectedTab: $selectedTab) {
                    showingAddOptions = true
                }
                .padding(.bottom, 10)
            }
            .navigationBarHidden(true)
            .navigationDestination(item: $selectedRecipeID) { recipeID in
                RecipeDetailView(recipeID: recipeID)
            }
            .navigationDestination(item: $selectedListID) { listID in
                RecipeListDetailView(listID: listID)
            }

            .confirmationDialog(
                "Add a Recipe",
                isPresented: $showingAddOptions,
                titleVisibility: .visible
            ) {
                Button("Add Manually") {
                    showingAddRecipe = true
                }
                Button("Import from Video") {
                    showingImportFromVideo = true
                }
                Button("Cancel", role: .cancel) {}
            }

            .sheet(isPresented: $showingAddRecipe) {
                EditRecipeView()
                    .environment(\.locale, Locale(identifier: appLanguage))
            }

            .sheet(isPresented: $showingImportFromVideo, onDismiss: {
                sharedImportURL = nil
                sharedImportInbox.loadSharedURL()
                presentPendingImport()
            }) {
                ImportFromVideoView(initialURL: sharedImportURL ?? "") { newRecipe in
                    store.add(newRecipe)
                }
                .environment(\.locale, Locale(identifier: appLanguage))
            }

            .sheet(
                item: $recipeShareInbox.pendingShare,
                onDismiss: { recipeShareInbox.clear() }
            ) { share in
                SharedRecipePreviewView(shareID: share.id) {
                    recipeShareInbox.clear()
                }
            }

            .confirmationDialog(
                "Delete recipe?",
                isPresented: $showDeleteConfirmation,
                titleVisibility: .visible,
                presenting: recipeToDelete
            ) { recipe in

                Button("Delete", role: .destructive) {
                    withAnimation(.easeInOut(duration: 0.25)) {
                        store.delete(recipe)
                    }
                }

                Button("Cancel", role: .cancel) {}

            } message: { recipe in

                Text(
                    "Are you sure you want to delete \"\(recipe.title)\"? This can't be undone."
                )
            }
        }
        .task(id: authManager.currentUser?.id) {
            if let userID = authManager.currentUser?.id {
                await store.connectAccount(userID: userID)
            } else {
                store.disconnectAccount()
            }
        }
        .onChange(of: sharedImportInbox.pendingURL, initial: true) { _, value in
            guard value != nil else { return }
            presentPendingImport()
        }
        .onAppear {
            sharedImportInbox.loadSharedURL()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                recommendationDate = Date()
                sharedImportInbox.loadSharedURL()
            }
        }
    }

    private func presentPendingImport() {
        guard !showingImportFromVideo, let url = sharedImportInbox.consume() else { return }
        sharedImportURL = url
        showingImportFromVideo = true
    }

    @ViewBuilder
    private var currentTabContent: some View {
        switch selectedTab {
        case .recipes:
            recipesList
        case .favorites:
            favoritesList
        case .lists:
            RecipeListsView(
                onOpenAll: { selectedTab = .recipes },
                onOpenFavorites: { selectedTab = .favorites },
                onOpenList: { selectedListID = $0 }
            )
        case .settings:
            SettingsView()
        }
    }

    // MARK: - List

    private var recipesList: some View {

        List {

            headerSection
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(
                    EdgeInsets(
                        top: 16,
                        leading: 20,
                        bottom: 8,
                        trailing: 20
                    )
                )

            ForEach(filteredRecipes) { recipe in

                // Card sem NavigationLink para remover o chevron
                Button {
                    selectedRecipeID = recipe.id
                } label: {
                    RecipeCardView(
                        recipe: recipe,
                        currentUserID: authManager.currentUser?.id
                    )
                        .frame(maxWidth: .infinity)
                }
                .frame(maxWidth: .infinity)
                .buttonStyle(.plain)

                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(
                    EdgeInsets(
                        top: 0,
                        leading: 20,
                        bottom: 14,
                        trailing: 20
                    )
                )

                // Swipe para deletar continua funcionando
                .swipeActions(
                    edge: .trailing,
                    allowsFullSwipe: false
                ) {

                    Button(role: .destructive) {

                        recipeToDelete = recipe
                        showDeleteConfirmation = true

                    } label: {

                        Label(
                            "Delete",
                            systemImage: "trash"
                        )
                    }
                }

                .transition(
                    .opacity.combined(
                        with: .scale(scale: 0.96)
                    )
                )
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color.appBackground)

        // Espaço para a tab bar flutuante
        .safeAreaInset(edge: .bottom) {
            Color.clear
                .frame(height: 90)
        }

        .animation(
            .easeInOut(duration: 0.25),
            value: filteredRecipes
        )

    }

    private var favoritesList: some View {
        let favorites = store.recipes.filter(\.isFavorite)

        return List {
            Text("Favoritos")
                .font(.largeTitle.bold())
                .foregroundStyle(Color.appTextPrimary)
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 20, leading: 20, bottom: 14, trailing: 20))

            if favorites.isEmpty {
                ContentUnavailableView(
                    "Nenhuma receita favorita",
                    systemImage: "heart",
                    description: Text("Toque no coração de uma receita para encontrá-la aqui.")
                )
                .foregroundStyle(Color.appTextSecondary)
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            } else {
                ForEach(favorites) { recipe in
                    Button {
                        selectedRecipeID = recipe.id
                    } label: {
                        RecipeCardView(
                            recipe: recipe,
                            currentUserID: authManager.currentUser?.id
                        )
                            .frame(maxWidth: .infinity)
                    }
                    .frame(maxWidth: .infinity)
                    .buttonStyle(.plain)
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 14, trailing: 20))
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color.appBackground)
        .safeAreaInset(edge: .bottom) {
            Color.clear.frame(height: 90)
        }
    }

    // MARK: - Header

    private var headerSection: some View {

        VStack(
            alignment: .leading,
            spacing: 20
        ) {

            searchBar

            if shouldShowRecommendations {
                RecipeRecommendationsView(
                    recipes: recommendedRecipes,
                    period: MealPeriod.current(at: recommendationDate),
                    currentUserID: authManager.currentUser?.id,
                    onSelect: { selectedRecipeID = $0.id }
                )
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            categoriesSection

            HStack {
                Text("Recipes")
                    .font(.headline)
                    .foregroundStyle(Color.appTextPrimary)

                Spacer()

                syncIndicator
            }
        }
    }

    private var syncIndicator: some View {
        HStack(spacing: 6) {
            switch store.syncStatus {
            case .localOnly:
                Image(systemName: "icloud.slash")
                Text("Somente neste aparelho")
            case .syncing:
                ProgressView()
                    .controlSize(.small)
                    .tint(Color.appAccent)
                Text("Sincronizando...")
            case .synced:
                Image(systemName: "checkmark.icloud.fill")
                Text("Sincronizado")
            case .failed:
                Image(systemName: "exclamationmark.icloud.fill")
                Text("Erro ao sincronizar")
            }
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(syncIndicatorColor)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Capsule().fill(syncIndicatorColor.opacity(0.12)))
        .contentShape(Capsule())
        .onTapGesture {
            guard store.syncStatus == .failed,
                  let userID = authManager.currentUser?.id else { return }
            Task { await store.connectAccount(userID: userID) }
        }
    }

    private var syncIndicatorColor: Color {
        switch store.syncStatus {
        case .failed: .red
        case .localOnly: Color.appTextSecondary
        case .syncing, .synced: Color.appAccent
        }
    }

    // MARK: - Sections

    private var searchBar: some View {

        HStack(spacing: 12) {

            HStack(spacing: 8) {

                Image(systemName: "magnifyingglass")
                    .foregroundStyle(Color.appTextSecondary)

                TextField(
                    "Search recipes",
                    text: $searchText
                )
                .foregroundStyle(Color.appTextPrimary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(
                Capsule()
                    .fill(Color.appSurface)
            )

            Button {

                // TODO: abrir filtros avançados

            } label: {

                Image(systemName: "slider.horizontal.3")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.appOnAccent)
                    .frame(width: 44, height: 44)
                    .background(
                        Circle()
                            .fill(Color.appAccent)
                    )
            }
        }
    }

    private var categoriesSection: some View {

        VStack(
            alignment: .leading,
            spacing: 12
        ) {

            Text("Categories")
                .font(.headline)
                .foregroundStyle(Color.appTextPrimary)

            ScrollView(
                .horizontal,
                showsIndicators: false
            ) {

                HStack(spacing: 10) {

                    ForEach(MockData.categories) { category in

                        Button {

                            withAnimation(
                                .easeInOut(duration: 0.25)
                            ) {
                                selectedCategory = category.name
                            }

                        } label: {

                            CategoryChip(
                                title: category.name,
                                isSelected:
                                    selectedCategory == category.name
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }
}

#Preview {

    HomeView()
        .environmentObject(RecipeStore())
}

#Preview("Dark") {

    HomeView()
        .environmentObject(RecipeStore())
        .preferredColorScheme(.dark)
}
