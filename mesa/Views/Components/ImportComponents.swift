import SwiftUI

// Peças compartilhadas pelas telas "Importar de vídeo" e "Importar de foto".

// MARK: - Card

struct ImportCard<Content: View>: View {
    private let title: LocalizedStringKey?
    private let footer: LocalizedStringKey?
    private let content: Content

    init(
        _ title: LocalizedStringKey? = nil,
        footer: LocalizedStringKey? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.footer = footer
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                Text(title)
                    .font(MesaTypography.title)
                    .foregroundStyle(Color.appTextPrimary)
            }

            content

            if let footer {
                Text(footer)
                    .font(MesaTypography.caption)
                    .foregroundStyle(Color.appTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.appSurface))
    }
}

// MARK: - Botão principal

struct ImportPrimaryButton: View {
    let title: LocalizedStringKey
    var systemImage: String? = nil
    var isLoading = false
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if isLoading {
                    ProgressView().tint(Color.appOnAccent)
                } else if let systemImage {
                    Image(systemName: systemImage)
                }
                Text(title)
            }
            .font(MesaTypography.title)
            .foregroundStyle(Color.appOnAccent)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(Capsule().fill(Color.appAccent))
            .opacity(isEnabled ? 1 : 0.45)
        }
        .buttonStyle(.plain)
    }
}

extension View {
    /// Barra fixa embaixo com o botão principal da tela.
    func importBottomBar<Bar: View>(@ViewBuilder _ bar: () -> Bar) -> some View {
        let barView = bar()
        return safeAreaInset(edge: .bottom) {
            barView
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 8)
                .background(.bar)
        }
    }
}

// MARK: - Avisos

struct ImportBanner: View {
    let icon: String
    let tint: Color
    var title: Text? = nil
    let message: Text

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: 30, height: 30)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(tint.opacity(0.14)))

            VStack(alignment: .leading, spacing: 2) {
                if let title {
                    title
                        .font(MesaTypography.subtitle)
                        .foregroundStyle(Color.appTextPrimary)
                }
                message
                    .font(MesaTypography.body)
                    .foregroundStyle(Color.appTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(tint.opacity(0.1)))
    }
}

/// Loading, erro, cota e informações sobre como a receita foi criada.
struct ImportStatusSection: View {
    let isLoading: Bool
    let loadingText: String
    let errorMessage: String?
    let isQuotaExhausted: Bool
    let outcome: RecipeImportOutcome?
    let needsInputFallback: String

    var body: some View {
        VStack(spacing: 12) {
            if isLoading {
                HStack(spacing: 12) {
                    ProgressView().tint(Color.appAccent)
                    Text(loadingText)
                        .font(MesaTypography.subtitle.weight(.regular))
                        .foregroundStyle(Color.appTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.appSurface))
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            if let errorMessage {
                ImportBanner(
                    icon: "exclamationmark.triangle.fill",
                    tint: .red,
                    message: Text(errorMessage)
                )
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            if isQuotaExhausted {
                ImportBanner(
                    icon: "clock.badge.exclamationmark.fill",
                    tint: .orange,
                    title: Text("Limite gratuito atingido"),
                    message: Text("As importações estão temporariamente indisponíveis. A cota será liberada automaticamente; tente novamente mais tarde.")
                )
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            if let outcome, outcome.needsInput {
                ImportBanner(
                    icon: "doc.badge.plus",
                    tint: Color.appAccent,
                    title: Text("Preciso de mais informações"),
                    message: Text(outcome.message ?? needsInputFallback)
                )
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            if let outcome, !outcome.sourceEvidence.isEmpty {
                ImportBanner(
                    icon: "checkmark.seal.fill",
                    tint: Color.appAccent,
                    title: Text("Como esta receita foi criada"),
                    message: Text(outcome.sourceEvidence.joined(separator: " • "))
                )
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            if let outcome, !outcome.estimatedFields.isEmpty {
                ImportBanner(
                    icon: "wand.and.stars",
                    tint: .orange,
                    message: Text("Estimado: \(outcome.estimatedFields.joined(separator: ", "))")
                )
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(.smooth(duration: 0.3), value: isLoading)
        .animation(.smooth(duration: 0.3), value: errorMessage)
        .animation(.smooth(duration: 0.3), value: isQuotaExhausted)
    }
}

// MARK: - Resultado

struct ImportedRecipesSection: View {
    let recipes: [Recipe]
    let onSave: (Recipe) -> Void

    var body: some View {
        if !recipes.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Text("Receitas importadas")
                        .font(MesaTypography.title)
                        .foregroundStyle(Color.appTextPrimary)

                    Text("\(recipes.count)")
                        .font(MesaTypography.caption.weight(.semibold))
                        .foregroundStyle(Color.appTextSecondary)
                        .monospacedDigit()
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Color.appSurface))
                }

                Text("Confira os detalhes gerados pela IA antes de salvar na sua coleção.")
                    .font(MesaTypography.caption)
                    .foregroundStyle(Color.appTextSecondary)

                ForEach(recipes) { recipe in
                    RecipePreviewCard(recipe: recipe, onSave: onSave)
                }
            }
            .transition(.opacity.combined(with: .move(edge: .bottom)))
        }
    }
}

struct RecipePreviewCard: View {
    @Bindable var recipe: Recipe
    let onSave: (Recipe) -> Void
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                TextField("Título", text: $recipe.title)
                    .font(MesaTypography.title)
                    .foregroundStyle(Color.appTextPrimary)

                if !recipe.summary.isEmpty {
                    TextField("Resumo", text: $recipe.summary, axis: .vertical)
                        .font(MesaTypography.subtitle.weight(.regular))
                        .foregroundStyle(Color.appTextSecondary)
                }
            }

            HStack(spacing: 6) {
                MetaBadge(icon: "clock", text: recipe.formattedTime)
                MetaBadge(icon: "fork.knife", text: recipe.formattedServings(locale: locale))
            }

            if !recipe.tags.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(Array(recipe.tags.enumerated()), id: \.offset) { _, tag in
                            TagChip(title: tag)
                        }
                    }
                }
                .scrollFade(.horizontal, leading: 16, trailing: 16)
            }

            sectionHeader("Ingredientes", count: recipe.ingredients.count)

            VStack(alignment: .leading, spacing: 10) {
                ForEach(recipe.ingredients) { item in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        TextField("Quantidade", text: Binding(
                            get: { item.amount }, set: { item.amount = $0 }
                        ))
                        .font(MesaTypography.title)
                        .foregroundStyle(Color.appAccent)
                        .frame(width: 104)

                        TextField("Ingrediente", text: Binding(
                            get: { item.name }, set: { item.name = $0 }
                        ), axis: .vertical)
                        .font(MesaTypography.title.weight(.regular))
                        .foregroundStyle(Color.appTextPrimary)
                    }
                }
            }

            sectionHeader("Modo de preparo", count: recipe.instructions.count)

            VStack(alignment: .leading, spacing: 12) {
                ForEach(recipe.orderedInstructions) { step in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text("\(step.number).")
                            .font(MesaTypography.title)
                            .foregroundStyle(Color.appAccent)
                            .frame(minWidth: 24, alignment: .leading)

                        TextField("Passo", text: Binding(
                            get: { step.text }, set: { step.text = $0 }
                        ), axis: .vertical)
                        .font(MesaTypography.title.weight(.regular))
                        .foregroundStyle(Color.appTextPrimary)
                    }
                }
            }

            ImportPrimaryButton(title: "Salvar receita", systemImage: "square.and.arrow.down") {
                onSave(recipe)
            }
            .padding(.top, 4)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.appSurface))
    }

    private func sectionHeader(_ title: LocalizedStringKey, count: Int) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(MesaTypography.subtitle)
                .foregroundStyle(Color.appTextPrimary)

            Text("\(count)")
                .font(MesaTypography.caption.weight(.semibold))
                .foregroundStyle(Color.appTextSecondary)
                .monospacedDigit()
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(Color.appChip))
        }
        .padding(.top, 4)
    }
}
