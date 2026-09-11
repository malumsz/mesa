import SwiftUI
import Supabase

private enum AuthenticationMode {
    case signIn
    case signUp
}

struct AuthenticationView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @EnvironmentObject private var authManager: AuthManager

    @State private var mode: AuthenticationMode = .signIn
    @State private var email = ""
    @State private var displayName = ""
    @State private var password = ""
    @State private var passwordConfirmation = ""
    @State private var isLoading = false
    @State private var message: String?
    @State private var isShowingMessage = false
    @State private var confirmationEmail: String?

    private var isSignUp: Bool { mode == .signUp }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    Image(systemName: "person.crop.circle.badge.plus")
                        .font(.system(size: 64))
                        .foregroundStyle(Color.appAccent)
                        .padding(.top, 22)

                    VStack(spacing: 8) {
                        Text(localized(
                            isSignUp ? "Crie sua conta" : "Entre no Mesa",
                            fallback: isSignUp ? "Create your account" : "Sign in to Mesa"
                        ))
                            .font(.title.bold())
                            .foregroundStyle(Color.appTextPrimary)

                        Text(localized(
                            isSignUp
                                ? "Crie uma conta para sincronizar suas receitas futuramente."
                                : "Acesse sua conta para continuar.",
                            fallback: isSignUp
                                ? "Create an account to sync your recipes in the future."
                                : "Sign in to your account to continue."
                        ))
                            .font(.subheadline)
                            .foregroundStyle(Color.appTextSecondary)
                            .multilineTextAlignment(.center)
                    }

                    VStack(spacing: 14) {
                        if isSignUp {
                            TextField(localized("Nome de exibição", fallback: "Display name"), text: $displayName)
                                .textContentType(.name)
                                .textInputAutocapitalization(.words)
                                .autocorrectionDisabled()
                                .authFieldStyle()
                        }

                        TextField("E-mail", text: $email)
                            .textContentType(.emailAddress)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .authFieldStyle()

                        SecureField("Senha", text: $password)
                            .textContentType(isSignUp ? .newPassword : .password)
                            .authFieldStyle()

                        if isSignUp {
                            SecureField("Confirme a senha", text: $passwordConfirmation)
                                .textContentType(.newPassword)
                                .authFieldStyle()
                        }
                    }

                    Button {
                        Task { await submit() }
                    } label: {
                        Group {
                            if isLoading {
                                ProgressView().tint(.white)
                            } else {
                                Text(localized(
                                    isSignUp ? "Criar conta" : "Entrar",
                                    fallback: isSignUp ? "Create account" : "Sign in"
                                ))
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
                    .opacity(isLoading ? 0.75 : 1)

                    Button {
                        mode = isSignUp ? .signIn : .signUp
                        password = ""
                        passwordConfirmation = ""
                    } label: {
                        Text(localized(
                            isSignUp
                                ? "Já possui uma conta? Entrar"
                                : "Ainda não possui uma conta? Criar conta",
                            fallback: isSignUp
                                ? "Already have an account? Sign in"
                                : "Don't have an account yet? Create one"
                        ))
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.appAccent)
                    .disabled(isLoading)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 32)
            }
            .background(Color.appBackground)
            .navigationTitle(localized(
                isSignUp ? "Criar conta" : "Entrar",
                fallback: isSignUp ? "Create account" : "Sign in"
            ))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                        .disabled(isLoading)
                }
            }
            .alert(message ?? "", isPresented: $isShowingMessage) {
                Button("OK", role: .cancel) {}
            }
            .fullScreenCover(
                isPresented: Binding(
                    get: { confirmationEmail != nil },
                    set: { if !$0 { confirmationEmail = nil } }
                )
            ) {
                MesaStatusOverlay(
                    kind: .email,
                    title: localized("Confira seu e-mail", fallback: "Check your email"),
                    message: localized(
                        "Enviamos um link de confirmação. Toque nele para ativar sua conta no Mesa.",
                        fallback: "We sent you a confirmation link. Tap it to activate your Mesa account."
                    ),
                    detail: confirmationEmail,
                    buttonTitle: localized("Voltar para entrar", fallback: "Back to sign in")
                ) {
                    confirmationEmail = nil
                }
            }
        }
    }

    @MainActor
    private func submit() async {
        let normalizedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let normalizedDisplayName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)

        if isSignUp, normalizedDisplayName.isEmpty || normalizedDisplayName.count > 50 {
            showMessage(
                "Digite um nome de exibição com até 50 caracteres.",
                fallback: "Enter a display name up to 50 characters long."
            )
            return
        }

        guard normalizedEmail.contains("@"), normalizedEmail.contains(".") else {
            showMessage("Digite um e-mail válido.", fallback: "Enter a valid email address.")
            return
        }
        guard password.count >= 6 else {
            showMessage("A senha deve ter pelo menos 6 caracteres.", fallback: "The password must contain at least 6 characters.")
            return
        }
        if isSignUp, password != passwordConfirmation {
            showMessage("As senhas não coincidem.", fallback: "The passwords do not match.")
            return
        }

        isLoading = true
        defer { isLoading = false }

        do {
            if isSignUp {
                let result = try await authManager.signUp(
                    email: normalizedEmail,
                    password: password,
                    displayName: normalizedDisplayName,
                    language: locale.language.languageCode?.identifier == "en" ? "en" : "pt-BR"
                )
                switch result {
                case .signedIn:
                    dismiss()
                case .emailConfirmationRequired:
                    mode = .signIn
                    password = ""
                    passwordConfirmation = ""
                    confirmationEmail = normalizedEmail
                }
            } else {
                try await authManager.signIn(email: normalizedEmail, password: password)
                dismiss()
            }
        } catch {
            showMessage(for: error)
        }
    }

    private func showMessage(for error: Error) {
        guard let authError = error as? AuthError else {
            showMessage("Não foi possível conectar. Tente novamente.", fallback: "Unable to connect. Try again.")
            return
        }

        switch authError.errorCode {
        case .invalidCredentials:
            showMessage("E-mail ou senha incorretos.", fallback: "Incorrect email or password.")
        case .emailNotConfirmed:
            showMessage("Confirme seu e-mail antes de entrar.", fallback: "Confirm your email before signing in.")
        case .userAlreadyExists:
            showMessage("Já existe uma conta com este e-mail.", fallback: "An account with this email already exists.")
        case .weakPassword:
            showMessage("Escolha uma senha mais forte.", fallback: "Choose a stronger password.")
        default:
            showMessage("Não foi possível concluir. Tente novamente.", fallback: "Unable to complete the request. Try again.")
        }
    }

    private func showMessage(_ key: String, fallback: String) {
        message = localized(key, fallback: fallback)
        isShowingMessage = true
    }

    private func localized(_ key: String, fallback: String) -> String {
        AppLocalization.string(key, defaultValue: fallback, locale: locale)
    }
}

private extension View {
    func authFieldStyle() -> some View {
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
