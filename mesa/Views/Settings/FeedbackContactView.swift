import SwiftUI
import UIKit

struct FeedbackContactView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var isShowingEmailFallback = false

    private let email = "malumoreira.dev@gmail.com"

    var body: some View {
        VStack(spacing: 18) {
            Capsule()
                .fill(Color.appTextSecondary.opacity(0.3))
                .frame(width: 42, height: 5)
                .padding(.top, 8)

            HStack {
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.bold())
                        .foregroundStyle(Color.appTextSecondary)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(Color.appChip))
                }
                .accessibilityLabel(Text("Close"))
            }

            Image("MaluMoreira")
                .resizable()
                .scaledToFit()
                .frame(width: 128, height: 128)
                .clipShape(Circle())
                .overlay(Circle().stroke(Color.appAccent.opacity(0.25), lineWidth: 2))

            VStack(spacing: 5) {
                Text("Malu Moreira")
                    .font(.title3.bold())
                    .foregroundStyle(Color.appTextPrimary)

                Text(email)
                    .font(.subheadline)
                    .foregroundStyle(Color.appTextSecondary)
                    .textSelection(.enabled)
            }

            Text("Questions, ideas or found a problem? Send me a message — your feedback helps improve Mesa.")
                .font(.subheadline)
                .foregroundStyle(Color.appTextSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Button(action: sendEmail) {
                Label("Send an email", systemImage: "envelope.fill")
                    .fontWeight(.semibold)
                    .foregroundStyle(Color.appOnAccent)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color.appAccent)
                    )
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 24)
        .background(Color.appBackground)
        .alert("Email address copied", isPresented: $isShowingEmailFallback) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("No email app is configured. The address was copied so you can paste it into any email app.")
        }
    }

    private func sendEmail() {
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = email
        components.queryItems = [URLQueryItem(name: "subject", value: "Mesa Feedback")]

        guard let url = components.url else { return }
        openURL(url) { accepted in
            guard !accepted else { return }
            UIPasteboard.general.string = email
            isShowingEmailFallback = true
        }
    }
}
