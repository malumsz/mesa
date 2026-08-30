import SwiftUI

struct AvatarEditorView: View {
    @EnvironmentObject private var authManager: AuthManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale

    @State private var selection: AvatarConfiguration
    @State private var activeFeature: AvatarFeature?
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(configuration: AvatarConfiguration) {
        _selection = State(initialValue: configuration)
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 24) {
                    ProfileAvatarView(configuration: selection, size: 190)
                        .id(selection)
                        .padding(.top, 12)

                    Text("Toque em uma característica para ver e escolher suas opções. As cores e o enquadramento são definidos pelo preset Close Up.")
                        .font(.footnote)
                        .foregroundStyle(Color.appTextSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    VStack(spacing: 0) {
                        ForEach(Array(AvatarFeature.allCases.enumerated()), id: \.element) { index, feature in
                            featureRow(feature)
                            if index < AvatarFeature.allCases.count - 1 {
                                Divider().overlay(Color.appChip)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .background(RoundedRectangle(cornerRadius: 20).fill(Color.appSurface))
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 30)
            }
            .background(Color.appBackground)
            .navigationTitle("Editar avatar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                        .disabled(isSaving)
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task { await save() }
                    } label: {
                        if isSaving {
                            ProgressView().tint(Color.appAccent)
                        } else {
                            Text("Salvar").fontWeight(.semibold)
                        }
                    }
                    .disabled(isSaving)
                }
            }
            .sheet(item: $activeFeature) { feature in
                AvatarFeaturePicker(feature: feature, selection: $selection)
                    .environment(\.locale, locale)
            }
            .alert(
                localized("Não foi possível salvar o avatar", fallback: "Unable to save avatar"),
                isPresented: Binding(
                    get: { errorMessage != nil },
                    set: { if !$0 { errorMessage = nil } }
                )
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private func featureRow(_ feature: AvatarFeature) -> some View {
        Button {
            activeFeature = feature
        } label: {
            HStack(spacing: 14) {
                Image(systemName: feature.icon)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Color.appAccent)
                    .frame(width: 42, height: 42)
                    .background(Circle().fill(Color.appAccent.opacity(0.12)))

                Text(feature.title)
                    .foregroundStyle(Color.appTextPrimary)

                Spacer()

                Text(feature.currentDescription(in: selection, locale: locale))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Color.appTextSecondary)

                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(Color.appTextSecondary)
            }
            .contentShape(Rectangle())
            .padding(.vertical, 10)
        }
        .buttonStyle(.plain)
    }

    @MainActor
    private func save() async {
        isSaving = true
        defer { isSaving = false }

        do {
            try await authManager.updateAvatar(selection)
            dismiss()
        } catch {
            errorMessage = localized(
                "Verifique sua conexão e tente novamente.",
                fallback: "Check your connection and try again."
            )
        }
    }

    private func localized(_ key: String, fallback: String) -> String {
        AppLocalization.string(key, defaultValue: fallback, locale: locale)
    }
}

private struct AvatarFeaturePicker: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale

    let feature: AvatarFeature
    @Binding var selection: AvatarConfiguration

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                LazyVGrid(columns: columns, spacing: 14) {
                    ForEach(Array(feature.options.enumerated()), id: \.offset) { index, option in
                        let candidate = feature.applying(option, to: selection)
                        let isSelected = feature.isSelected(option, in: selection)

                        Button {
                            selection = candidate
                            dismiss()
                        } label: {
                            VStack(spacing: 7) {
                                ZStack {
                                    ProfileAvatarView(configuration: candidate, size: 88)

                                    if isSelected {
                                        Circle()
                                            .stroke(Color.appAccent, lineWidth: 4)
                                            .frame(width: 94, height: 94)
                                    }
                                }

                                Text(feature.optionTitle(at: index, locale: locale))
                                    .font(.caption.weight(isSelected ? .semibold : .regular))
                                    .foregroundStyle(isSelected ? Color.appAccent : Color.appTextSecondary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(20)
            }
            .background(Color.appBackground)
            .navigationTitle(feature.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

private enum AvatarFeature: String, CaseIterable, Identifiable {
    case hair, eyes, eyebrows, mouth, nose, head, glasses, earrings, beard, freckles, hairAccessory

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .hair: "Cabelo"
        case .eyes: "Olhos"
        case .eyebrows: "Sobrancelhas"
        case .mouth: "Boca"
        case .nose: "Nariz"
        case .head: "Formato do rosto"
        case .glasses: "Óculos"
        case .earrings: "Brincos"
        case .beard: "Barba"
        case .freckles: "Sardas"
        case .hairAccessory: "Acessório de cabelo"
        }
    }

    var icon: String {
        switch self {
        case .hair: "person.crop.circle"
        case .eyes: "eye"
        case .eyebrows: "eyebrow"
        case .mouth: "mouth"
        case .nose: "nose"
        case .head: "face.smiling"
        case .glasses: "eyeglasses"
        case .earrings: "sparkles"
        case .beard: "mustache"
        case .freckles: "circle.grid.3x3.fill"
        case .hairAccessory: "camera.macro"
        }
    }

    var options: [String?] {
        switch self {
        case .hair: AvatarConfiguration.hairOptions.map(Optional.some)
        case .eyes: AvatarConfiguration.eyesOptions.map(Optional.some)
        case .eyebrows: AvatarConfiguration.eyebrowsOptions.map(Optional.some)
        case .mouth: AvatarConfiguration.mouthOptions.map(Optional.some)
        case .nose: AvatarConfiguration.noseOptions.map(Optional.some)
        case .head: AvatarConfiguration.headOptions.map(Optional.some)
        case .glasses: [nil] + AvatarConfiguration.glassesOptions.map(Optional.some)
        case .earrings: [nil] + AvatarConfiguration.earringsOptions.map(Optional.some)
        case .beard: [nil] + AvatarConfiguration.beardOptions.map(Optional.some)
        case .freckles, .hairAccessory: [nil, "enabled"]
        }
    }

    func applying(_ option: String?, to configuration: AvatarConfiguration) -> AvatarConfiguration {
        var result = configuration
        switch self {
        case .hair: result.hair = option ?? result.hair
        case .eyes: result.eyes = option ?? result.eyes
        case .eyebrows: result.eyebrows = option ?? result.eyebrows
        case .mouth: result.mouth = option ?? result.mouth
        case .nose: result.nose = option ?? result.nose
        case .head: result.head = option ?? result.head
        case .glasses: result.glasses = option
        case .earrings: result.earrings = option
        case .beard: result.beard = option
        case .freckles: result.hasFreckles = option != nil
        case .hairAccessory: result.hasHairAccessory = option != nil
        }
        return result
    }

    func isSelected(_ option: String?, in configuration: AvatarConfiguration) -> Bool {
        switch self {
        case .hair: configuration.hair == option
        case .eyes: configuration.eyes == option
        case .eyebrows: configuration.eyebrows == option
        case .mouth: configuration.mouth == option
        case .nose: configuration.nose == option
        case .head: configuration.head == option
        case .glasses: configuration.glasses == option
        case .earrings: configuration.earrings == option
        case .beard: configuration.beard == option
        case .freckles: configuration.hasFreckles == (option != nil)
        case .hairAccessory: configuration.hasHairAccessory == (option != nil)
        }
    }

    func currentDescription(in configuration: AvatarConfiguration, locale: Locale) -> String {
        guard let index = options.firstIndex(where: { isSelected($0, in: configuration) }) else { return "" }
        return optionTitle(at: index, locale: locale)
    }

    func optionTitle(at index: Int, locale: Locale) -> String {
        if options[index] == nil {
            return AppLocalization.string("Nenhum", defaultValue: "None", locale: locale)
        }
        if self == .freckles || self == .hairAccessory {
            return AppLocalization.string("Ativado", defaultValue: "On", locale: locale)
        }
        let visibleIndex = options.first == nil ? index : index + 1
        return AppLocalization.string("Opção", defaultValue: "Option", locale: locale) + " \(visibleIndex)"
    }
}
