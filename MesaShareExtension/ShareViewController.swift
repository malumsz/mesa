import UIKit
import UniformTypeIdentifiers

final class ShareViewController: UIViewController {
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        let providers = extensionContext?.inputItems.compactMap { $0 as? NSExtensionItem }
            .flatMap { $0.attachments ?? [] } ?? []
        let urlType = UTType.url.identifier
        guard let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(urlType) }) else {
            extensionContext?.cancelRequest(withError: CocoaError(.fileReadUnknown))
            return
        }
        provider.loadItem(forTypeIdentifier: urlType) { [weak self] item, _ in
            guard let sharedURL = item as? URL,
                  var components = URLComponents(string: "mesa://import") else {
                self?.extensionContext?.completeRequest(returningItems: nil)
                return
            }
            components.queryItems = [URLQueryItem(name: "url", value: sharedURL.absoluteString)]
            guard let deepLink = components.url else { return }
            DispatchQueue.main.async {
                self?.extensionContext?.open(deepLink) { _ in
                    self?.extensionContext?.completeRequest(returningItems: nil)
                }
            }
        }
    }
}
