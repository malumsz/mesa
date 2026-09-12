import Foundation
import Combine

@MainActor
final class SharedImportInbox: ObservableObject {
    @Published var pendingURL: String?
    private let groupID = "group.malu.mesa"
    private let pendingKey = "pendingSharedRecipeURLs"

    func handle(_ url: URL) -> Bool {
        guard url.scheme == "mesa", url.host == "import",
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let value = components.queryItems?.first(where: { $0.name == "url" })?.value,
              let sharedURL = URL(string: value),
              ["http", "https"].contains(sharedURL.scheme?.lowercased() ?? ""),
              sharedURL.host != nil else { return false }
        pendingURL = value
        return true
    }

    func loadSharedURL() {
        guard pendingURL == nil,
              let defaults = UserDefaults(suiteName: groupID),
              let value = defaults.stringArray(forKey: pendingKey)?.first else { return }
        pendingURL = value
    }

    func consume() -> String? {
        defer { pendingURL = nil }
        if let pendingURL,
           let defaults = UserDefaults(suiteName: groupID) {
            var values = defaults.stringArray(forKey: pendingKey) ?? []
            if values.first == pendingURL {
                values.removeFirst()
                defaults.set(values, forKey: pendingKey)
            }
        }
        return pendingURL
    }
}
