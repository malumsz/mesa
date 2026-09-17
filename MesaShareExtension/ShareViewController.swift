import UIKit
import UniformTypeIdentifiers

final class ShareViewController: UIViewController {
    private let groupID = "group.malu.mesa"
    private let pendingKey = "pendingSharedRecipeURLs"
    private let messageLabel = UILabel()
    private let doneButton = UIButton(type: .system)
    private var didStart = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        messageLabel.textAlignment = .center
        messageLabel.numberOfLines = 0
        messageLabel.font = .preferredRoundedFont(forTextStyle: .body)
        messageLabel.text = localized("Recebendo link…", "Receiving link…")
        doneButton.setTitle(localized("Concluir", "Done"), for: .normal)
        doneButton.titleLabel?.font = .preferredRoundedFont(forTextStyle: .headline)
        doneButton.isHidden = true
        doneButton.addTarget(self, action: #selector(finish), for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [messageLabel, doneButton])
        stack.axis = .vertical
        stack.spacing = 24
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.layoutMarginsGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: view.layoutMarginsGuide.trailingAnchor),
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            doneButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        ])
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !didStart else { return }
        didStart = true
        let items = extensionContext?.inputItems.compactMap { $0 as? NSExtensionItem } ?? []
        let providers = items.flatMap { $0.attachments ?? [] }
        loadURL(from: providers, at: 0) { [weak self] url in
            DispatchQueue.main.async {
                guard let self else { return }
                let fallback = items.compactMap { $0.attributedContentText?.string }
                    .compactMap(Self.firstWebURL).first
                guard let url = url ?? fallback else {
                    self.showError(self.localized("Nenhum link de receita encontrado.", "No recipe link found."))
                    return
                }
                guard let defaults = UserDefaults(suiteName: self.groupID) else {
                    self.showError(self.localized("Não foi possível enviar ao Mesa.", "Could not send to Mesa."))
                    return
                }
                var pending = defaults.stringArray(forKey: self.pendingKey) ?? []
                pending.append(url.absoluteString)
                defaults.set(Array(pending.suffix(20)), forKey: self.pendingKey)
                self.messageLabel.text = self.localized(
                    "Link enviado! Abra o Mesa para importar a receita.",
                    "Link sent! Open Mesa to import the recipe."
                )
                self.doneButton.isHidden = false
            }
        }
    }

    private func loadURL(from providers: [NSItemProvider], at index: Int, typeIndex: Int = 0, completion: @escaping (URL?) -> Void) {
        guard index < providers.count else { completion(nil); return }
        let provider = providers[index]
        let types = [UTType.url.identifier, UTType.plainText.identifier]
        guard typeIndex < types.count else {
            loadURL(from: providers, at: index + 1, completion: completion)
            return
        }
        let type = types[typeIndex]
        guard provider.hasItemConformingToTypeIdentifier(type) else {
            loadURL(from: providers, at: index, typeIndex: typeIndex + 1, completion: completion)
            return
        }
        provider.loadItem(forTypeIdentifier: type, options: nil) { [weak self] item, _ in
            let url: URL?
            if let item = item as? URL, Self.isWebURL(item) {
                url = item
            } else if let text = item as? String {
                url = Self.firstWebURL(in: text)
            } else if let data = item as? Data, let text = String(data: data, encoding: .utf8) {
                url = Self.firstWebURL(in: text)
            } else {
                url = nil
            }
            if let url { completion(url) }
            else { self?.loadURL(from: providers, at: index, typeIndex: typeIndex + 1, completion: completion) }
        }
    }

    private static func isWebURL(_ url: URL) -> Bool {
        ["http", "https"].contains(url.scheme?.lowercased() ?? "") && url.host != nil
    }

    private static func firstWebURL(in text: String) -> URL? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return detector.matches(in: text, range: range).compactMap(\.url).first(where: isWebURL)
    }

    private func showError(_ message: String) {
        messageLabel.text = message
        doneButton.isHidden = false
    }

    private func localized(_ portuguese: String, _ english: String) -> String {
        Locale.preferredLanguages.first?.hasPrefix("pt") == true ? portuguese : english
    }

    @objc private func finish() {
        extensionContext?.completeRequest(returningItems: nil)
    }
}

private extension UIFont {
    static func preferredRoundedFont(forTextStyle textStyle: TextStyle) -> UIFont {
        let font = preferredFont(forTextStyle: textStyle)
        guard let descriptor = font.fontDescriptor.withDesign(.rounded) else { return font }
        return UIFont(descriptor: descriptor, size: 0)
    }
}
