import SwiftUI

enum MesaStatusKind {
    case email
    case success
    case error
    case sharedRecipe

    var symbol: String {
        switch self {
        case .email: "envelope.fill"
        case .success: "checkmark"
        case .error: "exclamationmark"
        case .sharedRecipe: "fork.knife"
        }
    }

    var symbolColor: Color {
        switch self {
        case .error: Color(hex: "C74634")
        default: .appAccent
        }
    }
}

/// Branded feedback surface used instead of generic alerts for important flows.
struct MesaStatusCard: View {
    let kind: MesaStatusKind
    let title: String
    let message: String
    var detail: String? = nil
    let buttonTitle: String
    let action: () -> Void

    @State private var isVisible = false

    var body: some View {
        VStack(spacing: 0) {
            Image("MesaBrandIcon")
                .resizable()
                .scaledToFit()
                .frame(width: 62, height: 62)
                .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                .shadow(color: Color.appAccent.opacity(0.18), radius: 14, y: 7)
                .padding(.bottom, 28)

            ZStack {
                Circle()
                    .fill(kind.symbolColor.opacity(0.12))
                    .frame(width: 76, height: 76)

                Image(systemName: kind.symbol)
                    .font(.system(size: 29, weight: .bold))
                    .foregroundStyle(kind.symbolColor)
            }
            .scaleEffect(isVisible ? 1 : 0.72)
            .opacity(isVisible ? 1 : 0)
            .padding(.bottom, 22)

            Text(title)
                .font(.system(.title, design: .rounded, weight: .bold))
                .foregroundStyle(Color.appTextPrimary)
                .multilineTextAlignment(.center)

            Text(message)
                .font(.body)
                .foregroundStyle(Color.appTextSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .padding(.top, 10)

            if let detail {
                Text(detail)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.appTextPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .background(Capsule().fill(Color.appAccent.opacity(0.10)))
                    .padding(.top, 18)
            }

            Button(action: action) {
                Text(buttonTitle)
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.appOnAccent)
            .background(
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .fill(Color.appAccent)
            )
            .padding(.top, 30)
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 32)
        .frame(maxWidth: 430)
        .background(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(Color.appSurface)
                .shadow(color: .black.opacity(0.09), radius: 30, y: 14)
        )
        .padding(22)
        .onAppear {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.78)) {
                isVisible = true
            }
        }
    }
}

struct MesaStatusOverlay: View {
    let kind: MesaStatusKind
    let title: String
    let message: String
    var detail: String? = nil
    let buttonTitle: String
    let action: () -> Void

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Color.appCreamBackground
                    .ignoresSafeArea()

                ScrollView {
                    MesaStatusCard(
                        kind: kind,
                        title: title,
                        message: message,
                        detail: detail,
                        buttonTitle: buttonTitle,
                        action: action
                    )
                    .frame(minHeight: proxy.size.height)
                }
            }
        }
        .transition(.opacity.combined(with: .scale(scale: 0.98)))
    }
}

#Preview {
    MesaStatusOverlay(
        kind: .email,
        title: "Confira seu e-mail",
        message: "Enviamos um link para confirmar sua conta.",
        detail: "voce@exemplo.com",
        buttonTitle: "Voltar para entrar",
        action: {}
    )
}
