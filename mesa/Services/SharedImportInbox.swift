import Foundation
import Combine

@MainActor
final class SharedImportInbox: ObservableObject {
    @Published var pendingURL: String?

    func handle(_ url: URL) -> Bool {
        guard url.scheme == "mesa", url.host == "import",
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let value = components.queryItems?.first(where: { $0.name == "url" })?.value,
              URL(string: value) != nil else { return false }
        pendingURL = value
        return true
    }

    func consume() -> String? {
        defer { pendingURL = nil }
        return pendingURL
    }
}
