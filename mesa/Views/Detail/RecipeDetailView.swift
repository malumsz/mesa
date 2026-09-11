import SwiftUI
import Supabase

enum RecipeDetailSegment: CaseIterable {
    case ingredients
    case instructions

    var title: LocalizedStringKey {
        switch self {
        case .ingredients: "Ingredients"
        case .instructions: "Instructions"
        }
    }
}

struct RecipeDetailView: View {

    @EnvironmentObject private var store: RecipeStore
    @EnvironmentObject private var authManager: AuthManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @AppStorage("appLanguage") private var appLanguage = AppLanguage.portugueseBrazil.rawValue

    let recipeID: UUID

    @State private var selectedSegment: RecipeDetailSegment = .ingredients
    @State private var servings: Int
    @Namespace private var segmentNamespace

    @State private var showDeleteConfirmation = false
    @State private var showEditPlaceholder = false
    @State private var shareableLink: ShareableRecipeLink?
    @State private var isCreatingShare = false
    @State private var showShareError = false

    init(recipeID: UUID) {
        self.recipeID = recipeID
        _servings = State(initialValue: 1)
    }

    private var recipe: Recipe {
        store.recipe(with: recipeID) ?? store.recipes[0]
    }

    // MARK: - Função de Escalonamento e Formatação de Unidades

    private func scaledAmount(for amountString: String) -> String {
        guard recipe.servings > 0 else { return amountString }
            
        let factor = Double(servings) / Double(recipe.servings)
        let pattern = #"(\d+(?:[\.,]\d+)?)\s*([a-zA-Zà-úÀ-Ú]+)?"#
            
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else {
            return amountString
        }
            
        let nsString = amountString as NSString
        let matches = regex.matches(in: amountString, range: NSRange(location: 0, length: nsString.length))
            
        guard let firstMatch = matches.first else { return amountString }
            
        let numberRange = firstMatch.range(at: 1)
        let unitRange = firstMatch.range(at: 2)
            
        let rawNumber = nsString.substring(with: numberRange).replacingOccurrences(of: ",", with: ".")
        guard let baseValue = Double(rawNumber) else { return amountString }
            
        var val = baseValue * factor
        var unit = unitRange.location != NSNotFound ? nsString.substring(with: unitRange) : ""
        let unitLower = unit.lowercased()

        if unitLower == "g" && val >= 1000 {
            val /= 1000
            unit = "kg"
        } else if unitLower == "kg" && val < 1 {
            val *= 1000
            unit = "g"
        } else if unitLower == "ml" && val >= 1000 {
            val /= 1000
            unit = "l"
        } else if unitLower == "l" && val < 1 {
            val *= 1000
            unit = "ml"
        } else if (unitLower == "tsp" || unitLower == "c. chá" || unitLower == "colher de chá") && val >= 3 {
            val /= 3
            unit = unitLower == "tsp" ? "tbsp" : "colher de sopa"
        }

        let isFractionUnit = ["tbsp", "tsp", "xícara", "xícaras", "cup", "cups", "colher de sopa", "colher de chá", "c. chá", "c. sopa"].contains(unitLower)

        let formattedValue: String
        if isFractionUnit {
            formattedValue = formatFraction(val)
        } else {
            let formatter = NumberFormatter()
            formatter.minimumFractionDigits = 0
            formatter.maximumFractionDigits = 2
            formattedValue = formatter.string(from: NSNumber(value: val)) ?? "\(val)"
        }

        return unit.isEmpty ? formattedValue : "\(formattedValue) \(unit)"
    }

    private func formatFraction(_ val: Double) -> String {
        let whole = Int(val)
        let frac = val - Double(whole)
            
        var fracStr = ""
            
        if abs(frac - 0.25) < 0.06 { fracStr = "1/4" }
        else if abs(frac - 0.33) < 0.06 { fracStr = "1/3" }
        else if abs(frac - 0.50) < 0.06 { fracStr = "1/2" }
        else if abs(frac - 0.66) < 0.06 { fracStr = "2/3" }
        else if abs(frac - 0.75) < 0.06 { fracStr = "3/4" }
            
        if !fracStr.isEmpty {
            return whole > 0 ? "\(whole) \(fracStr)" : fracStr
        }
            
        if frac < 0.08 {
            return "\(whole)"
        } else if frac > 0.92 {
            return "\(whole + 1)"
        }

        let formatter = NumberFormatter()
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 1
        return formatter.string(from: NSNumber(value: val)) ?? "\(val)"
    }

    var body: some View {
        ZStack(alignment: .top) {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    headerImage
                    detailCard
                }
            }
            .ignoresSafeArea(edges: .top)

            // Botões Fixos no Topo
            topBarButtons
        }
        .background(Color.appBackground)
        .navigationBarHidden(true)
        .onAppear {
            servings = recipe.servings
        }
        .confirmationDialog(
            "Delete recipe?",
            isPresented: $showDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                store.delete(recipe)
                dismiss()
            }

            Button("Cancel", role: .cancel) {}

        } message: {
            Text(
                "Are you sure you want to delete \"\(recipe.title)\"? This can't be undone."
            )
        }
        .sheet(isPresented: $showEditPlaceholder) {
            EditRecipeView(recipe: recipe)
                .environment(\.locale, Locale(identifier: appLanguage))
        }
        .sheet(item: $shareableLink) { link in
            ActivityShareSheet(items: [link.url])
        }
        .alert("Unable to share recipe", isPresented: $showShareError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Check your connection and try again.")
        }
    }

    // MARK: - Navigation Buttons (Fixed Header)

    private var topBarButtons: some View {
        HStack {
            circleButton(icon: "arrow.left") {
                dismiss()
            }

            Spacer()

            circleButton(
                icon: recipe.isFavorite ? "heart.fill" : "heart",
                tint: recipe.isFavorite
                    ? Color.appAccent
                    : Color.appTextSecondary
            ) {
                store.toggleFavorite(recipe)
            }

            if isCreatingShare {
                ProgressView()
                    .tint(Color.appAccent)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Color.appCircleButton))
            }

            optionsMenu
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
    }

    // MARK: - Header Image

    private var headerImage: some View {
        RecipeImage(imageName: recipe.imageName, imageData: recipe.imageData)
            .frame(maxWidth: .infinity)
            .frame(height: 380)
            .clipped()
    }

    private func circleButton(
        icon: String,
        tint: Color = Color.appTextPrimary,
        action: @escaping () -> Void
    ) -> some View {

        Button(action: action) {

            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 44, height: 44)
                .background(
                    Circle()
                        .fill(Color.appCircleButton)
                )
        }
    }

    private var optionsMenu: some View {

        Menu {

            if recipe.authorID == authManager.currentUser?.id {
                Button {
                    createShareLink()
                } label: {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
                .disabled(isCreatingShare)
            }

            Button {
                showEditPlaceholder = true
            } label: {
                Label("Edit", systemImage: "pencil")
            }

            Button(role: .destructive) {
                showDeleteConfirmation = true
            } label: {
                Label("Delete", systemImage: "trash")
            }

        } label: {

            Image(systemName: "ellipsis")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color.appTextPrimary)
                .frame(width: 44, height: 44)
                .background(
                    Circle()
                        .fill(Color.appCircleButton)
                )
        }
    }

    private func createShareLink() {
        guard !isCreatingShare else { return }
        isCreatingShare = true

        Task {
            do {
                let shareID = try await RecipeSharingService.createShare(recipeID: recipe.id)
                shareableLink = ShareableRecipeLink(
                    shareID: shareID,
                    url: RecipeSharingService.publicURL(shareID: shareID)
                )
            } catch {
                showShareError = true
            }
            isCreatingShare = false
        }
    }

    // MARK: - Card

    private var detailCard: some View {

        VStack(alignment: .leading, spacing: 18) {

            Capsule()
                .fill(Color.appTextSecondary.opacity(0.3))
                .frame(width: 40, height: 5)
                .frame(maxWidth: .infinity)
                .padding(.top, 10)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(recipe.tags.enumerated()), id: \.offset) { _, tag in
                        TagChip(title: tag)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 6) {

                Image(systemName: "book.closed.fill")
                    .font(.caption)
                    .foregroundStyle(Color.appAccent)

                Text(recipe.displaySource)
                    .font(.subheadline)
                    .foregroundStyle(Color.appTextSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            if recipe.isAuthoredByAnotherUser(than: authManager.currentUser?.id) {
                RecipeAuthorView(
                    displayName: recipe.authorDisplayName,
                    avatar: recipe.authorAvatarConfiguration
                )
            }

            Text(recipe.title)
                .font(.largeTitle.bold())
                .foregroundStyle(Color.appTextPrimary)
                .fixedSize(horizontal: false, vertical: true)

            Text(recipe.summary)
                .font(.subheadline)
                .foregroundStyle(Color.appTextSecondary)
                .fixedSize(horizontal: false, vertical: true)

            infoRow

            segmentControl

            contentSection
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.bottom, 40)
        .background(
            Color.appBackground
                .clipShape(
                    RoundedRectangle(
                        cornerRadius: 32,
                        style: .continuous
                    )
                )
        )
        .offset(y: -28)
    }

    // MARK: - Info badges

    private var infoRow: some View {

        HStack(spacing: 10) {

            timeBadge
            servingsBadge

            Spacer(minLength: 0)
        }
    }

    private var timeBadge: some View {

        HStack(spacing: 6) {

            Image(systemName: "clock.fill")

            Text(recipe.formattedTime)
                .foregroundStyle(Color.appTextSecondary)
        }
        .font(.footnote.weight(.medium))
        .foregroundStyle(Color.appAccent)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(
            Capsule()
                .strokeBorder(
                    Color.appChip,
                    lineWidth: 2
                )
        )
        .fixedSize(horizontal: true, vertical: false)
    }

    private var servingsBadge: some View {

        HStack(spacing: 10) {

            Image(systemName: "fork.knife")

            Text(localizedServingCount)
                .frame(width: 72, alignment: .leading)
                .foregroundStyle(Color.appTextSecondary)
                .contentTransition(.numericText())

            stepperButton(
                icon: "minus",
                isDisabled: servings <= 1
            ) {
                guard servings > 1 else { return }
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                    servings -= 1
                }
            }

            stepperButton(
                icon: "plus",
                isDisabled: servings >= 10
            ) {
                guard servings < 10 else { return }
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                    servings += 1
                }
            }
        }
        .font(.footnote.weight(.medium))
        .foregroundStyle(Color.appAccent)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(
            Capsule()
                .strokeBorder(
                    Color.appChip,
                    lineWidth: 2
                )
        )
        .fixedSize(horizontal: true, vertical: false)
    }

    private var localizedServingCount: String {
        if servings == 1 {
            return AppLocalization.string("servings.one", defaultValue: "1 serving", locale: locale)
        }
        let format = AppLocalization.string("servings.other", defaultValue: "%lld servings", locale: locale)
        return String(format: format, locale: locale, Int64(servings))
    }

    private func stepperButton(
        icon: String,
        isDisabled: Bool,
        action: @escaping () -> Void
    ) -> some View {

        Button(action: action) {

            Image(systemName: icon)
                .font(.caption2.weight(.bold))
                .foregroundStyle(
                    isDisabled
                        ? Color.appTextSecondary
                        : Color.appOnAccent
                )
                .frame(width: 20, height: 20)
                .background(
                    Circle()
                        .fill(
                            isDisabled
                                ? Color.appChip
                                : Color.appAccent
                        )
                )
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.75 : 1)
    }

    // MARK: - Segmented control

    private var segmentControl: some View {

        HStack(spacing: 4) {

            ForEach(
                RecipeDetailSegment.allCases,
                id: \.self
            ) { segment in

                ZStack {

                    if selectedSegment == segment {

                        Capsule()
                            .fill(Color.appAccent)
                            .matchedGeometryEffect(
                                id: "segmentHighlight",
                                in: segmentNamespace
                            )
                    }

                    Text(segment.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(
                            selectedSegment == segment
                                ? Color.appOnAccent
                                : Color.appTextPrimary
                        )
                }
                .frame(
                    maxWidth: .infinity,
                    maxHeight: .infinity
                )
                .contentShape(Capsule())
                .onTapGesture {

                    withAnimation(.easeInOut(duration: 0.25)) {
                        selectedSegment = segment
                    }
                }
            }
        }
        .frame(height: 44)
        .padding(4)
        .background(
            Capsule()
                .fill(Color.appChip)
        )
    }

    // MARK: - Content

    @ViewBuilder
    private var contentSection: some View {
        Group {
            switch selectedSegment {
            case .ingredients:
                ingredientsList
                    .transition(
                        .move(edge: .leading)
                        .combined(with: .opacity)
                    )

            case .instructions:
                instructionsList
                    .transition(
                        .move(edge: .trailing)
                        .combined(with: .opacity)
                    )
            }
        }
    }

    private var instructionsList: some View {

        VStack(alignment: .leading, spacing: 16) {

            if recipe.instructions.isEmpty {

                Text("No instructions added yet.")
                    .font(.subheadline)
                    .foregroundStyle(Color.appTextSecondary)

            } else {

                ForEach(recipe.orderedInstructions) { step in

                    HStack(
                        alignment: .top,
                        spacing: 12
                    ) {

                        Text("\(step.number).")
                            .font(.headline)
                            .foregroundStyle(Color.appAccent)
                            .frame(
                                width: 24,
                                alignment: .leading
                            )

                        Text(step.text)
                            .font(.subheadline)
                            .foregroundStyle(Color.appTextPrimary)
                    }
                }
            }
        }
        .padding(16)
        .frame(
            maxWidth: .infinity,
            alignment: .leading
        )
        .background(
            RoundedRectangle(
                cornerRadius: 20,
                style: .continuous
            )
            .strokeBorder(
                Color.appChip,
                lineWidth: 2
            )
        )
    }

    private var ingredientsList: some View {

        VStack(alignment: .leading, spacing: 14) {

            if recipe.ingredients.isEmpty {

                Text("No ingredients added yet.")
                    .font(.subheadline)
                    .foregroundStyle(Color.appTextSecondary)

            } else {

                ForEach(recipe.ingredients) { ingredient in

                    HStack {

                        Text(scaledAmount(for: ingredient.amount))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.appAccent)
                            .contentTransition(.numericText())
                            .animation(.easeInOut(duration: 0.25), value: servings)
                            .frame(
                                width: 85,
                                alignment: .trailing
                            )

                        Text(ingredient.name)
                            .font(.subheadline)
                            .foregroundStyle(Color.appTextPrimary)

                        Spacer()
                    }
                }
            }
        }
        .padding(16)
        .frame(
            maxWidth: .infinity,
            alignment: .leading
        )
        .background(
            RoundedRectangle(
                cornerRadius: 20,
                style: .continuous
            )
            .strokeBorder(
                Color.appChip,
                lineWidth: 2
            )
        )
    }
}
