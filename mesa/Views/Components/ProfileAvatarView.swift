import SwiftUI
import UIKit

struct ProfileAvatarView: View {
    let configuration: AvatarConfiguration?
    var size: CGFloat

    @State private var image: UIImage?
    @State private var didFail = false

    private var imageURL: URL? {
        configuration?.imageURL(size: Int(min(size * 2, 256)))
    }

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else if didFail || imageURL == nil {
                placeholder
            } else {
                ProgressView()
                    .tint(Color.appAccent)
            }
        }
        .frame(width: size, height: size)
        .background(Color.appAccent.opacity(0.12))
        .clipShape(Circle())
        .overlay(Circle().stroke(Color.appAccent.opacity(0.25), lineWidth: 1))
        .task(id: imageURL) {
            await loadImage()
        }
    }

    @MainActor
    private func loadImage() async {
        image = nil
        didFail = false
        guard let imageURL else {
            didFail = true
            return
        }

        do {
            let data = try await AvatarImageService.shared.data(for: imageURL)
            guard !Task.isCancelled, let loadedImage = UIImage(data: data) else { return }
            image = loadedImage
        } catch is CancellationError {
            // A configuração mudou; a nova task cuidará da próxima imagem.
        } catch {
            didFail = true
        }
    }

    private var placeholder: some View {
        Image(systemName: "person.crop.circle.fill")
            .resizable()
            .scaledToFit()
            .foregroundStyle(Color.appAccent)
            .padding(size * 0.08)
    }
}

/// Compartilha cache e ritmo de downloads entre a preview principal e todas as miniaturas.
private actor AvatarImageService {
    static let shared = AvatarImageService()

    private var cache: [URL: Data] = [:]
    private var nextRequestDate = Date.distantPast
    private let requestInterval: TimeInterval = 0.14

    func data(for url: URL) async throws -> Data {
        if let cached = cache[url] {
            return cached
        }

        var lastError: Error?
        for attempt in 0..<3 {
            try Task.checkCancellation()
            if attempt > 0 {
                try await Task.sleep(for: .milliseconds(500 * attempt))
            }

            try await waitForRequestSlot()

            do {
                let (data, response) = try await URLSession.shared.data(from: url)
                guard let httpResponse = response as? HTTPURLResponse else {
                    throw AvatarImageError.invalidResponse
                }

                if httpResponse.statusCode == 429 {
                    lastError = AvatarImageError.rateLimited
                    continue
                }

                guard (200..<300).contains(httpResponse.statusCode) else {
                    throw AvatarImageError.httpStatus(httpResponse.statusCode)
                }

                cache[url] = data
                return data
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                lastError = error
            }
        }

        throw lastError ?? AvatarImageError.invalidResponse
    }

    private func waitForRequestSlot() async throws {
        let now = Date()
        let scheduledDate = max(now, nextRequestDate)
        nextRequestDate = scheduledDate.addingTimeInterval(requestInterval)
        let delay = scheduledDate.timeIntervalSince(now)

        if delay > 0 {
            try await Task.sleep(for: .seconds(delay))
        }
    }
}

private enum AvatarImageError: Error {
    case invalidResponse
    case rateLimited
    case httpStatus(Int)
}
