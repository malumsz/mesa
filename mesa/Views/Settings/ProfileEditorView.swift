import SwiftUI

struct ProfileEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @EnvironmentObject private var authManager: AuthManager

    @State private var displayName = ""
    @State private var isShowingAvatarEditor = false
    @State private var isSaving = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    Button {
                        isShowingAvatarEditor = true
                    } label: {
                        VStack(spacing: 10) {
                            ProfileAvatarView(
                                configuration: authManager.avatarConfiguration,
                                size: 104
                            )
                            Text(localized("Editar avatar", fallback: "Edit avatar"))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.appAccent)
                        }
                    }
                    .buttonStyle(.plain)

                    VStack(alignment: .leading, spacing: 8) {
                        Text(localized("Nome de exibição", fallback: "Display name"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.appTextSecondary)

                        TextField(localized("Seu nome", fallback: "Your name"), text: $displayName)
                            .textContentType(.name)
                            .textInputAutocapitalization(.words)
                            .padding(.horizontal, 16)
                            .frame(height: 52)
                            .background(RoundedRectangle(cornerRadius: 14).fill(Color.appSurface))
                            .overlay {
                                RoundedRectangle(cornerRadius: 14)
                                    .stroke(Color.appChip, lineWidth: 1)
                            }

                        Text(localized(
                            "Este nome aparecerá nas receitas que você compartilhar.",
                            fallback: "This name will appear on recipes you share."
                        ))
                            .font(.footnote)
                            .foregroundStyle(Color.appTextSecondary)
                    }
                }
                .padding(24)
            }
            .background(Color.appBackground)
            .navigationTitle(localized("Editar perfil", fallback: "Edit profile"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(localized("Cancelar", fallback: "Cancel")) { dismiss() }
                        .disabled(isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task { await save() }
                    } label: {
                        if isSaving {
                            ProgressView()
                        } else {
                            Text(localized("Salvar", fallback: "Save"))
                        }
                    }
                    .disabled(!isValid || isSaving)
                }
            }
            .sheet(isPresented: $isShowingAvatarEditor) {
                if let configuration = authManager.avatarConfiguration {
                    AvatarEditorView(configuration: configuration)
                        .environmentObject(authManager)
                        .environment(\.locale, locale)
                }
            }
            .alert(
                localized("Não foi possível salvar", fallback: "Unable to save"),
                isPresented: Binding(
                    get: { errorMessage != nil },
                    set: { if !$0 { errorMessage = nil } }
                )
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
            .onAppear {
                displayName = authManager.displayName ?? ""
            }
        }
    }

    private var normalizedName: String {
        displayName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isValid: Bool {
        !normalizedName.isEmpty && normalizedName.count <= 50
    }

    @MainActor
    private func save() async {
        guard isValid else { return }
        isSaving = true
        defer { isSaving = false }

        do {
            try await authManager.updateDisplayName(normalizedName)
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
