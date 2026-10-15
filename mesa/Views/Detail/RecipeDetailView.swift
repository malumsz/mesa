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
    @State private var showListPicker = false
    @State private var shareableLink: ShareableRecipeLink?
    @State private var isCreatingShare = false
    @State private var showShareError = false
    @State private var tagFadeEdges: Edge.Set = []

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
        guard let parsed = parseLeadingAmount(amountString) else { return amountString }

        let baseValue = parsed.value
        var val = baseValue * factor
        var unit = parsed.unit
        let unitLower = unit.lowercased()

        let fixedMeasures = ["fio", "a gosto"]
        if fixedMeasures.contains(where: { unitLower.contains($0) }) {
            return amountString
        }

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

        let nonFractionUnits = ["g", "kg", "ml"]
        let firstUnit = unitLower.split(separator: " ").first.map(String.init) ?? ""
        let shouldUseFraction = !unit.isEmpty && !nonFractionUnits.contains(firstUnit)

        let formattedValue: String
        if shouldUseFraction {
            formattedValue = formatFraction(val)
        } else {
            let formatter = NumberFormatter()
            formatter.minimumFractionDigits = 0
            formatter.maximumFractionDigits = firstUnit == "g" ? 0 : 2
            formattedValue = formatter.string(from: NSNumber(value: val)) ?? "\(val)"
        }

        unit = scaledParentheticalMeasurement(in: unit, factor: factor)
        return unit.isEmpty ? formattedValue : "\(formattedValue) \(unit)"
    }

    private func parseLeadingAmount(_ text: String) -> (value: Double, unit: String)? {
        let nsText = text as NSString
        let fullRange = NSRange(location: 0, length: nsText.length)
        let fractionPattern = #"^\s*(?:(\d+)\s+)?(\d+)\s*/\s*(\d+)\s*(.*)$"#

        if let regex = try? NSRegularExpression(pattern: fractionPattern),
           let match = regex.firstMatch(in: text, range: fullRange) {
            let whole = match.range(at: 1).location == NSNotFound
                ? 0
                : Int(nsText.substring(with: match.range(at: 1))) ?? 0
            let numerator = Double(nsText.substring(with: match.range(at: 2))) ?? 0
            let denominator = Double(nsText.substring(with: match.range(at: 3))) ?? 0
            guard denominator > 0 else { return nil }
            return (Double(whole) + numerator / denominator, nsText.substring(with: match.range(at: 4)))
        }

        let decimalPattern = #"^\s*(\d+(?:[\.,]\d+)?)\s*(.*)$"#
        guard let regex = try? NSRegularExpression(pattern: decimalPattern),
              let match = regex.firstMatch(in: text, range: fullRange),
              let value = Double(
                nsText.substring(with: match.range(at: 1)).replacingOccurrences(of: ",", with: ".")
              ) else { return nil }
        return (value, nsText.substring(with: match.range(at: 2)))
    }

    private func formatFraction(_ val: Double) -> String {
        let whole = Int(val)
        let frac = val - Double(whole)

        let commonFractions = (2...12).flatMap { denominator in
            (1..<denominator).map { numerator in
                (value: Double(numerator) / Double(denominator),
                 label: "\(numerator / greatestCommonDivisor(numerator, denominator))/\(denominator / greatestCommonDivisor(numerator, denominator))")
            }
        }

        if let nearest = commonFractions.min(by: {
            abs(frac - $0.value) < abs(frac - $1.value)
        }), abs(frac - nearest.value) < 0.025 {
            return whole > 0 ? "\(whole) \(nearest.label)" : nearest.label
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

    private func greatestCommonDivisor(_ lhs: Int, _ rhs: Int) -> Int {
        var a = lhs
        var b = rhs
        while b != 0 {
            (a, b) = (b, a % b)
        }
        return a
    }

    private func scaledParentheticalMeasurement(in unit: String, factor: Double) -> String {
        let pattern = #"\((\d+(?:[\.,]\d+)?)\s*(g|kg|ml|l)\)"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else {
            return unit
        }
        let nsUnit = unit as NSString
        guard let match = regex.firstMatch(
            in: unit,
            range: NSRange(location: 0, length: nsUnit.length)
        ), let value = Double(
            nsUnit.substring(with: match.range(at: 1)).replacingOccurrences(of: ",", with: ".")
        ) else { return unit }

        let measurementUnit = nsUnit.substring(with: match.range(at: 2))
        let formatter = NumberFormatter()
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = measurementUnit.lowercased() == "g" ? 0 : 2
        let scaled = formatter.string(from: NSNumber(value: value * factor)) ?? "\(value * factor)"
        return regex.stringByReplacingMatches(
            in: unit,
            range: NSRange(location: 0, length: nsUnit.length),
            withTemplate: "(\(scaled) \(measurementUnit))"
        )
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
        .sheet(isPresented: $showListPicker) {
            RecipeListPicker(recipeID: recipeID)
                .environmentObject(store)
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
        .padding(.horizontal, 22)
        .padding(.top, 12)
    }

    // MARK: - Header Image

    private var headerImage: some View {
        RecipeImage(imageName: recipe.imageName, imageData: recipe.imageData)
            .frame(maxWidth: .infinity)
            .frame(height: 430)
            .clipped()
    }

    private func circleButton(
        icon: String,
        tint: Color = Color.appTextPrimary,
        action: @escaping () -> Void
    ) -> some View {

        Button(action: action) {

            Image(systemName: icon)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 52, height: 52)
                .background(
                    Circle()
                        .fill(Color.appCircleButton)
                )
        }
    }

    private var optionsMenu: some View {

        Menu {

            Button {
                showListPicker = true
            } label: {
                Label("Add to List", systemImage: "folder.badge.plus")
            }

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
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Color.appTextPrimary)
                .frame(width: 52, height: 52)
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
                .frame(width: 54, height: 5)
                .frame(maxWidth: .infinity)
                .padding(.top, 12)

            HStack(alignment: .center, spacing: 12) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(recipe.tags.enumerated()), id: \.offset) { _, tag in
                            TagChip(title: tag, isProminent: true)
                        }
                    }
                }
                .onScrollGeometryChange(for: Edge.Set.self) { geometry in
                    let leadingOffset = geometry.contentOffset.x + geometry.contentInsets.leading
                    let trailingOffset = geometry.contentSize.width
                        - geometry.containerSize.width
                        - geometry.contentOffset.x
                        + geometry.contentInsets.trailing
                    var edges: Edge.Set = []
                    if leadingOffset > 2 { edges.insert(.leading) }
                    if trailingOffset > 2 { edges.insert(.trailing) }
                    return edges
                } action: { _, newEdges in
                    tagFadeEdges = newEdges
                }
                .overlay(alignment: .leading) {
                    if tagFadeEdges.contains(.leading) {
                        horizontalTagFade(from: .leading)
                    }
                }
                .overlay(alignment: .trailing) {
                    if tagFadeEdges.contains(.trailing) {
                        horizontalTagFade(from: .trailing)
                    }
                }

                if recipe.wasImportedWithAI {
                    aiImportBadge
                }
            }

            HStack(spacing: 6) {

                Image(systemName: "book.closed.fill")
                    .font(.caption)
                    .foregroundStyle(Color.appAccent)

                Text(recipe.displaySource)
                    .font(.system(size: 17, weight: .medium))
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

            VStack(alignment: .leading, spacing: 6) {
                Text(recipe.title)
                    .font(.system(size: 32, weight: .bold))
                    .foregroundStyle(Color.appTextPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                Text(recipe.summary)
                    .font(.system(size: 17, weight: .regular))
                    .foregroundStyle(Color.appTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            infoRow

            segmentControl

            contentSection
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
        .padding(.bottom, 40)
        .background(
            Color.appBackground
                .clipShape(
                    RoundedRectangle(
                        cornerRadius: 38,
                        style: .continuous
                    )
                )
        )
        .offset(y: -38)
    }

    private var aiImportBadge: some View {
        ZStack {
            Circle()
                .fill(Color.appAccent.opacity(0.09))

            Circle()
                .fill(
                    LinearGradient(
                        colors: [
                            .white.opacity(0.14),
                            .white.opacity(0.02)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            Circle()
                .strokeBorder(
                    LinearGradient(
                        colors: [.white.opacity(0.32), Color.appAccent.opacity(0.1)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.6
                )

            Image(systemName: "sparkles")
                .font(.system(size: 21, weight: .semibold))
                .foregroundStyle(
                    LinearGradient(
                        colors: [Color.appAccent.opacity(0.68), Color.appAccent.opacity(0.9)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        }
        .frame(width: 52, height: 52)
            .accessibilityLabel(Text("Imported with AI"))
    }

    private func horizontalTagFade(from edge: Edge) -> some View {
        return LinearGradient(
            colors: edge == .leading
                ? [Color.appBackground, Color.appBackground.opacity(0)]
                : [Color.appBackground.opacity(0), Color.appBackground],
            startPoint: .leading,
            endPoint: .trailing
        )
        .frame(width: 24)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: - Info badges

    private var infoRow: some View {

        HStack(spacing: 22) {
            Spacer(minLength: 0)
            timeBadge

            Rectangle()
                .fill(Color.appTextSecondary.opacity(0.2))
                .frame(width: 2, height: 34)

            servingsBadge
            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
    }

    private var timeBadge: some View {

        VStack(spacing: 5) {
            Image(systemName: "clock.fill")
                .foregroundStyle(Color.appAccent)

            Text(recipe.formattedTime)
                .foregroundStyle(Color.appTextSecondary)
        }
        .font(.subheadline.weight(.semibold))
        .fixedSize(horizontal: true, vertical: false)
    }

    private var servingsBadge: some View {

        HStack(spacing: 12) {
            VStack(spacing: 5) {
                Image(systemName: "fork.knife")
                    .foregroundStyle(Color.appAccent)

                Text(localizedServingCount)
                    .foregroundStyle(Color.appTextSecondary)
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .frame(width: 92, alignment: .center)
            }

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

            resetServingsButton
        }
        .font(.subheadline.weight(.semibold))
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
                .font(.subheadline.weight(.bold))
                .foregroundStyle(
                    isDisabled
                        ? Color.appTextSecondary
                        : Color.appOnAccent
                )
                .frame(width: 28, height: 28)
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

    private var resetServingsButton: some View {
        let isReset = servings == recipe.servings

        return Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                servings = recipe.servings
            }
        } label: {
            Image(systemName: "arrow.counterclockwise")
                .font(.caption.weight(.bold))
                .foregroundStyle(Color.appTextSecondary)
                .frame(width: 28, height: 28)
                .background(Circle().fill(Color.appChip))
        }
        .buttonStyle(.plain)
        .disabled(isReset)
        .opacity(isReset ? 0.42 : 0.9)
        .accessibilityLabel(Text("Reset servings"))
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

                    HStack(spacing: 7) {
                        Text(segment.title)
                            .font(.subheadline.weight(.semibold))

                        if segment == .ingredients {
                            Text("\(segmentCount(for: segment))")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(
                                    selectedSegment == .ingredients
                                        ? Color.appAccent
                                        : Color.appOnAccent
                                )
                                .frame(minWidth: 22, minHeight: 22)
                                .background(
                                    Circle().fill(
                                        selectedSegment == .ingredients
                                            ? Color.appOnAccent
                                            : Color.appAccent
                                    )
                                )
                        }
                    }
                    .foregroundStyle(
                        selectedSegment == segment
                            ? Color.appOnAccent
                            : Color.appTextSecondary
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
        .frame(height: 50)
        .padding(4)
        .background(
            Capsule()
                .fill(Color.appChip)
        )
    }

    private func segmentCount(for segment: RecipeDetailSegment) -> Int {
        switch segment {
        case .ingredients: recipe.ingredients.count
        case .instructions: recipe.instructions.count
        }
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
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(Color.appAccent)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .frame(
                                minWidth: 24,
                                alignment: .trailing
                            )

                        VStack(alignment: .leading, spacing: 10) {
                            Text(step.text)
                                .font(.system(size: 17, weight: .regular))
                                .foregroundStyle(Color.appTextPrimary)

                            ingredientSupport(for: step)
                        }
                    }
                }
            }
        }
        .padding(22)
        .frame(
            maxWidth: .infinity,
            alignment: .leading
        )
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(Color.appChip.opacity(0.62))
        )
    }

    @ViewBuilder
    private func ingredientSupport(for step: InstructionStep) -> some View {
        let ingredients = ingredientsMentioned(in: step)

        if !ingredients.isEmpty {
            IngredientSupportChips(
                items: ingredients.map {
                    IngredientSupportItem(
                        id: $0.id,
                        amount: scaledAmount(for: $0.amount),
                        name: $0.name
                    )
                },
                background: ingredientSupportChipBackground
            )
        }
    }

    private func ingredientsMentioned(in step: InstructionStep) -> [Ingredient] {
        return recipe.orderedIngredients.filter { ingredient in
            guard ingredientIsExplicitlyMentioned(ingredient, in: step) else {
                return false
            }

            let firstMentionedStep = recipe.orderedInstructions.first {
                ingredientIsExplicitlyMentioned(ingredient, in: $0)
            }
            return firstMentionedStep?.id == step.id
        }
    }

    private func ingredientIsExplicitlyMentioned(
        _ ingredient: Ingredient,
        in step: InstructionStep
    ) -> Bool {
        let instructionWords = normalizedWords(in: step.text)
        let ignoredWords: Set<String> = [
            "com", "das", "dos", "para", "tipo", "uma", "the", "and", "with"
        ]
        let ingredientWords = normalizedWords(in: ingredient.name)
            .filter { $0.count >= 3 && !ignoredWords.contains($0) }

        guard !ingredientWords.isEmpty else { return false }
        return ingredientWords.contains(where: instructionWords.contains)
    }

    private func normalizedWords(in text: String) -> Set<String> {
        Set(
            text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: locale)
                .components(separatedBy: CharacterSet.alphanumerics.inverted)
                .filter { !$0.isEmpty }
        )
    }

    private var ingredientSupportChipBackground: Color {
        Color(
            light: Color(hex: "D9D9D9"),
            dark: Color(hex: "414141")
        )
    }

    private var ingredientsList: some View {

        VStack(alignment: .leading, spacing: 14) {

            if recipe.ingredients.isEmpty {

                Text("No ingredients added yet.")
                    .font(.subheadline)
                    .foregroundStyle(Color.appTextSecondary)

            } else {
                Grid(
                    alignment: .leading,
                    horizontalSpacing: 12,
                    verticalSpacing: 14
                ) {
                    ForEach(recipe.orderedIngredients) { ingredient in
                        GridRow(alignment: .firstTextBaseline) {
                            Text(scaledAmount(for: ingredient.amount))
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(Color.appAccent)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .contentTransition(.numericText())
                                .animation(.easeInOut(duration: 0.25), value: servings)
                                .gridColumnAlignment(.trailing)

                            Text(ingredient.name)
                                .font(.system(size: 17, weight: .regular))
                                .foregroundStyle(Color.appTextPrimary)
                                .gridColumnAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(22)
        .frame(
            maxWidth: .infinity,
            alignment: .leading
        )
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(Color.appChip.opacity(0.62))
        )
    }
}

private struct RecipeListPicker: View {
    @EnvironmentObject private var store: RecipeStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale

    let recipeID: UUID
    @State private var selectedListIDs: Set<UUID> = []

    private var recipe: Recipe? { store.recipe(with: recipeID) }

    var body: some View {
        NavigationStack {
            Group {
                if store.lists.isEmpty {
                    ContentUnavailableView(
                        "No Lists Yet",
                        systemImage: "folder",
                        description: Text("Create a list from the Lists tab first.")
                    )
                } else {
                    List(store.lists) { list in
                        Button {
                            if selectedListIDs.contains(list.id) {
                                selectedListIDs.remove(list.id)
                            } else {
                                selectedListIDs.insert(list.id)
                            }
                        } label: {
                            HStack(spacing: 14) {
                                Image(systemName: list.iconName)
                                    .foregroundStyle(.white)
                                    .frame(width: 38, height: 38)
                                    .background(
                                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                                            .fill(Color(hex: list.colorHex.replacingOccurrences(of: "#", with: "")))
                                    )

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(list.name)
                                        .foregroundStyle(Color.appTextPrimary)
                                    Text(localizedRecipeCount(list.recipes.count))
                                        .font(.caption)
                                        .foregroundStyle(Color.appTextSecondary)
                                }

                                Spacer()

                                Image(systemName: selectedListIDs.contains(list.id)
                                      ? "checkmark.circle.fill"
                                      : "circle")
                                    .font(.title3)
                                    .foregroundStyle(selectedListIDs.contains(list.id)
                                                     ? Color.appAccent
                                                     : Color.appTextSecondary)
                            }
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(Color.appSurface)
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .background(Color.appBackground)
            .navigationTitle("Add to List")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        save()
                        dismiss()
                    }
                    .disabled(store.lists.isEmpty)
                }
            }
            .onAppear {
                selectedListIDs = Set(
                    store.lists
                        .filter { list in list.recipes.contains { $0.id == recipeID } }
                        .map(\.id)
                )
            }
        }
    }

    private func localizedRecipeCount(_ count: Int) -> String {
        let key = count == 1 ? "lists.recipe_count.one" : "lists.recipe_count.other"
        let fallback = count == 1 ? "%lld recipe" : "%lld recipes"
        let format = AppLocalization.string(key, defaultValue: fallback, locale: locale)
        return String(format: format, locale: locale, Int64(count))
    }

    private func save() {
        guard let recipe else { return }
        for list in store.lists {
            let containsRecipe = list.recipes.contains { $0.id == recipeID }
            let shouldContainRecipe = selectedListIDs.contains(list.id)
            if shouldContainRecipe && !containsRecipe {
                store.add(recipe, to: list)
            } else if !shouldContainRecipe && containsRecipe {
                store.remove(recipe, from: list)
            }
        }
    }
}

private struct IngredientSupportItem: Identifiable {
    let id: UUID
    let amount: String
    let name: String
}

private struct IngredientSupportChips: View {
    let items: [IngredientSupportItem]
    let background: Color
    @State private var fadeEdges: Edge.Set = []

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) {
                ForEach(items) { item in
                    HStack(spacing: 5) {
                        Text(item.amount)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Color.appAccent)
                        Text(item.name)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Color.appTextSecondary)
                    }
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(background))
                }
            }
        }
        .onScrollGeometryChange(for: Edge.Set.self) { geometry in
            let leading = geometry.contentOffset.x + geometry.contentInsets.leading
            let trailing = geometry.contentSize.width - geometry.containerSize.width
                - geometry.contentOffset.x + geometry.contentInsets.trailing
            var edges: Edge.Set = []
            if leading > 2 { edges.insert(.leading) }
            if trailing > 2 { edges.insert(.trailing) }
            return edges
        } action: { _, edges in
            fadeEdges = edges
        }
        .mask {
            scrollFadeMask
        }
    }

    private var scrollFadeMask: some View {
        let fadesLeading = fadeEdges.contains(.leading)
        let fadesTrailing = fadeEdges.contains(.trailing)

        return LinearGradient(
            stops: [
                .init(color: fadesLeading ? .clear : .white, location: 0),
                .init(color: .white, location: fadesLeading ? 0.14 : 0),
                .init(color: .white, location: fadesTrailing ? 0.86 : 1),
                .init(color: fadesTrailing ? .clear : .white, location: 1)
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
    }
}
