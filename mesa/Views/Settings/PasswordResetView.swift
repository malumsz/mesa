import SwiftUI
import Supabase

struct PasswordResetView: View {
    @Environment(\.locale) private var locale
    @EnvironmentObject private var authManager: AuthManager
    @State private var password = ""
    @State private var confirmation = ""
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var didUpdate = false

    var body: some View {
        NavigationStack {
            if didUpdate {
                MesaStatusOverlay(
                    kind: .success,
                    title: localized("Senha redefinida!", fallback: "Password reset!"),
                    message: localized(
                        "Sua nova senha está pronta. Você já pode usar sua conta no Mesa.",
                        fallback: "Your new password is ready. You can use your Mesa account now."
                    ),
                    buttonTitle: localized("Continuar", fallback: "Continue")
                ) {
                    authManager.finishPasswordRecovery()
                }
            } else {
                ScrollView {
                    VStack(spacing: 20) {
                        Image(systemName: "lock.rotation")
                            .font(.system(size: 60))
                            .foregroundStyle(Color.appAccent)
                            .padding(.top, 28)

                        Text(localized("Crie uma nova senha", fallback: "Create a new password"))
                            .font(.title.bold())
                            .foregroundStyle(Color.appTextPrimary)

                        Text(localized(
                            "Use pelo menos 6 caracteres e confirme a nova senha.",
                            fallback: "Use at least 6 characters and confirm your new password."
                        ))
                        .font(.subheadline)
                        .foregroundStyle(Color.appTextSecondary)
                        .multilineTextAlignment(.center)

                        SecureField(localized("Nova senha", fallback: "New password"), text: $password)
                            .textContentType(.newPassword)
                            .resetFieldStyle()
                        SecureField(localized("Confirme a nova senha", fallback: "Confirm new password"), text: $confirmation)
                            .textContentType(.newPassword)
                            .resetFieldStyle()

                        if let errorMessage {
                            Text(errorMessage)
                                .font(.footnote)
                                .foregroundStyle(.red)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        Button {
                            Task { await savePassword() }
                        } label: {
                            Group {
                                if isLoading {
                                    ProgressView().tint(.white)
                                } else {
                                    Text(localized("Salvar nova senha", fallback: "Save new password"))
                                        .fontWeight(.semibold)
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.white)
                        .background(RoundedRectangle(cornerRadius: 16).fill(Color.appAccent))
                        .disabled(isLoading)
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 32)
                }
                .background(Color.appBackground)
                .navigationTitle(localized("Redefinir senha", fallback: "Reset password"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(localized("Cancelar", fallback: "Cancel")) {
                            Task { await authManager.cancelPasswordRecovery() }
                        }
                        .disabled(isLoading)
                    }
                }
            }
        }
        .interactiveDismissDisabled()
    }

    @MainActor
    private func savePassword() async {
        guard password.count >= 6 else {
            errorMessage = localized(
                "A senha deve ter pelo menos 6 caracteres.",
                fallback: "The password must contain at least 6 characters."
            )
            return
        }
        guard password == confirmation else {
            errorMessage = localized("As senhas não coincidem.", fallback: "The passwords do not match.")
            return
        }
        errorMessage = nil
        isLoading = true
        defer { isLoading = false }
        do {
            try await authManager.updateRecoveredPassword(password)
            password = ""
            confirmation = ""
            didUpdate = true
        } catch {
            if let authError = error as? AuthError, authError.errorCode == .weakPassword {
                errorMessage = localized("Escolha uma senha mais forte.", fallback: "Choose a stronger password.")
            } else {
                errorMessage = localized(
                    "Não foi possível salvar a senha. Solicite um novo link e tente novamente.",
                    fallback: "Could not save your password. Request a new link and try again."
                )
            }
        }
    }

    private func localized(_ key: String, fallback: String) -> String {
        AppLocalization.string(key, defaultValue: fallback, locale: locale)
    }
}

private extension View {
    func resetFieldStyle() -> some View {
        self
            .padding(.horizontal, 16)
            .frame(height: 52)
            .background(RoundedRectangle(cornerRadius: 14).fill(Color.appSurface))
            .overlay {
                RoundedRectangle(cornerRadius: 14)
                    .stroke(Color.appChip, lineWidth: 1)
            }
    }
}
