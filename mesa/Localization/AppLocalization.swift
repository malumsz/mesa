import Foundation

/// Centraliza textos que precisam virar `String` fora de uma `Text` do SwiftUI.
/// Assim eles também respeitam o idioma escolhido dentro do Mesa.
enum AppLocalization {
    static var locale: Locale {
        let identifier = UserDefaults.standard.string(forKey: "appLanguage") ?? "pt-BR"
        return Locale(identifier: identifier)
    }

    static func string(
        _ key: String,
        defaultValue: String,
        locale: Locale = locale
    ) -> String {
        let language = locale.identifier.lowercased().hasPrefix("en") ? "en" : "pt-BR"
        guard let path = Bundle.main.path(forResource: language, ofType: "lproj"),
              let languageBundle = Bundle(path: path) else {
            return defaultValue
        }

        return languageBundle.localizedString(
            forKey: key,
            value: defaultValue,
            table: "Localizable"
        )
    }
}
