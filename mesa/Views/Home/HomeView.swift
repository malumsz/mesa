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
    @State private var showingImportFromPhoto = false
    @State private var pendingAddOption: AddRecipeOption?
    @State private var recipeToDelete: Recipe?
    @State private var showDeleteConfirmation = false
    @State private var selectedRecipeID: UUID?
    @State private var selectedListID: UUID?
    @State private var sharedImportURL: String?
    @State private var recommendationDate = Date()
    @FocusState private var isSearchFocused: Bool

    private var normalizedSearch: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var shouldShowRecommendations: Bool {
        normalizedSearch.isEmpty &&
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
                normalizedSearch.isEmpty ||
                recipe.title.range(
                    of: normalizedSearch,
                    options: [.caseInsensitive, .diacriticInsensitive]
                ) != nil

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
                // O teclado cobre a tab bar em vez de empurrá-la (e relayoutar a tela toda).
                .ignoresSafeArea(.keyboard, edges: .bottom)
            }
            .navigationBarHidden(true)
            .navigationDestination(item: $selectedRecipeID) { recipeID in
                RecipeDetailView(recipeID: recipeID)
            }
            .navigationDestination(item: $selectedListID) { listID in
                RecipeListDetailView(listID: listID)
            }

            // Drawer "Adicionar receita". A próxima tela só abre no onDismiss,
            // porque o SwiftUI não apresenta dois sheets ao mesmo tempo.
            .sheet(isPresented: $showingAddOptions, onDismiss: {
                guard let option = pendingAddOption else { return }
                pendingAddOption = nil
                switch option {
                case .manual: showingAddRecipe = true
                case .video: showingImportFromVideo = true
                case .photo: showingImportFromPhoto = true
                }
            }) {
                AddRecipeSheet { option in
                    pendingAddOption = option
                    showingAddOptions = false
                }
                .presentationDetents([.height(380)])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(32)
                .presentationBackground(Color.appBackground)
                .environment(\.locale, Locale(identifier: appLanguage))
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

            .sheet(isPresented: $showingImportFromPhoto) {
                ImportFromPhotoView { newRecipe in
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
                    withAnimation(.smooth(duration: 0.3)) {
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

    // Cada bloco do topo é uma linha própria da List. Antes, busca + categorias +
    // recomendações viviam numa única linha: ao digitar a 1ª letra as recomendações
    // sumiam, a altura da linha mudava e o campo de busca era recriado (travava).
    private var recipesList: some View {

        List {

            searchBar
                .homeRowStyle(top: 16, bottom: 12)

            categoriesSection
                .homeRowStyle(bottom: 16)

            if shouldShowRecommendations {
                RecipeRecommendationsView(
                    recipes: recommendedRecipes,
                    period: MealPeriod.current(at: recommendationDate),
                    currentUserID: authManager.currentUser?.id,
                    onSelect: { selectedRecipeID = $0.id }
                )
                .homeRowStyle(bottom: 16)
            }

            recipesHeader
                .homeRowStyle(bottom: 12)

            if filteredRecipes.isEmpty && !store.recipes.isEmpty {
                ContentUnavailableView.search(
                    text: normalizedSearch.isEmpty ? selectedCategory : normalizedSearch
                )
                .foregroundStyle(Color.appTextSecondary)
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }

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
                .homeRowStyle(bottom: 14)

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
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color.appBackground)
        .scrollDismissesKeyboard(.interactively)

        // Espaço para a tab bar flutuante
        .safeAreaInset(edge: .bottom) {
            Color.clear
                .frame(height: 90)
        }

        // Compara só os ids (barato) em vez de comparar as receitas inteiras.
        .animation(.smooth(duration: 0.35), value: filteredRecipes.map(\.id))
        .animation(.smooth(duration: 0.35), value: shouldShowRecommendations)

        // Fade no topo ao rolar e na base, atrás da tab bar flutuante.
        .scrollFade(.vertical, leading: 20, trailing: 80)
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
                    .homeRowStyle(bottom: 14)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color.appBackground)
        .safeAreaInset(edge: .bottom) {
            Color.clear.frame(height: 90)
        }
        .animation(.smooth(duration: 0.35), value: favorites.map(\.id))
        .scrollFade(.vertical, leading: 20, trailing: 80)
    }

    // MARK: - Header

    private var recipesHeader: some View {
        HStack {
            Text("My Recipes")
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(Color.appTextPrimary)

            Text("\(filteredRecipes.count)")
                .font(MesaTypography.caption.weight(.semibold))
                .foregroundStyle(Color.appTextSecondary)
                .monospacedDigit()
                .contentTransition(.numericText())
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Capsule().fill(Color.appSurface))

            Spacer()

            syncIndicator
        }
    }

    private var syncIndicator: some View {
        Group {
            if store.syncStatus == .syncing {
                ProgressView()
                    .controlSize(.small)
                    .tint(Color.appAccent)
            } else {
                Image(systemName: syncIndicatorIcon)
            }
        }
        .font(MesaTypography.title)
        .foregroundStyle(syncIndicatorColor)
        .frame(width: 28, height: 28)
        .contentShape(Circle())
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

    private var syncIndicatorIcon: String {
        switch store.syncStatus {
        case .localOnly: "icloud.slash"
        case .syncing: "arrow.triangle.2.circlepath.icloud"
        case .synced: "checkmark.icloud.fill"
        case .failed: "exclamationmark.icloud.fill"
        }
    }

    // MARK: - Sections

    private var searchBar: some View {

        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Color.appTextSecondary)

            TextField("Search recipes", text: $searchText)
                .foregroundStyle(Color.appTextPrimary)
                .focused($isSearchFocused)
                .submitLabel(.search)
                .autocorrectionDisabled()

            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Color.appTextSecondary)
                }
                .buttonStyle(.plain)
                .transition(.scale.combined(with: .opacity))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .background(Capsule().fill(Color.appSurface))
        .contentShape(Capsule())
        .onTapGesture { isSearchFocused = true }
        .animation(.snappy(duration: 0.2), value: searchText.isEmpty)
    }

    private var categoriesSection: some View {

        ScrollView(
            .horizontal,
            showsIndicators: false
        ) {

            HStack(spacing: 10) {

                ForEach(MockData.categories.filter { $0.name != "See All" }) { category in

                    Button {
                        withAnimation(.snappy(duration: 0.3)) {
                            selectedCategory = selectedCategory == category.name
                                ? "See All"
                                : category.name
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
        .scrollFade(.horizontal)
        .sensoryFeedback(.selection, trigger: selectedCategory)
    }
}

private extension View {
    func homeRowStyle(top: CGFloat = 0, bottom: CGFloat = 0) -> some View {
        listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: top, leading: 20, bottom: bottom, trailing: 20))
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
