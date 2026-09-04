import Combine
import Foundation

struct PendingRecipeShare: Identifiable, Equatable {
    let id: UUID
}

/// Guarda o link recebido até que a pessoa visualize ou feche a prévia.
/// A persistência também cobre o caso em que seja necessário entrar na conta primeiro.
@MainActor
final class RecipeShareInbox: ObservableObject {
    @Published var pendingShare: PendingRecipeShare?

    private let defaultsKey = "Mesa.pendingRecipeShareID"

    init() {
        if let value = UserDefaults.standard.string(forKey: defaultsKey),
           let id = UUID(uuidString: value) {
            pendingShare = PendingRecipeShare(id: id)
        }
    }

    func handle(_ url: URL) -> Bool {
        guard url.scheme == "mesa",
              url.host == "recipe-share",
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let value = components.queryItems?.first(where: { $0.name == "id" })?.value,
              let id = UUID(uuidString: value) else { return false }

        pendingShare = PendingRecipeShare(id: id)
        UserDefaults.standard.set(id.uuidString, forKey: defaultsKey)
        return true
    }

    func clear() {
        pendingShare = nil
        UserDefaults.standard.removeObject(forKey: defaultsKey)
    }
}
