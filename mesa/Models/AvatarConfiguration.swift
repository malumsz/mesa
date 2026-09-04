import Foundation

/// Configuração reproduzível do avatar Lorelei no preset Close Up.
/// As cores e o enquadramento pertencem ao preset e não são editáveis.
struct AvatarConfiguration: Codable, Equatable, Hashable, Sendable {
    static let style = "lorelei"
    static let preset = "close-up"

    static let hairOptions = variants(count: 48)
    static let eyesOptions = variants(count: 24)
    static let eyebrowsOptions = variants(count: 13)
    static let mouthOptions = (1...18).map { String(format: "happy%02d", $0) }
        + (1...9).map { String(format: "sad%02d", $0) }
    static let noseOptions = variants(count: 6)
    static let headOptions = variants(count: 4)
    static let glassesOptions = variants(count: 5)
    static let earringsOptions = variants(count: 3)
    static let beardOptions = variants(count: 2)

    let seed: String
    var hair: String
    var eyes: String
    var eyebrows: String
    var mouth: String
    var nose: String
    var head: String
    var glasses: String?
    var earrings: String?
    var beard: String?
    var hasFreckles: Bool
    var hasHairAccessory: Bool

    static func defaultConfiguration(userID: String) -> AvatarConfiguration {
        AvatarConfiguration(
            seed: userID,
            hair: hairOptions[0],
            eyes: eyesOptions[0],
            eyebrows: eyebrowsOptions[0],
            mouth: mouthOptions[0],
            nose: noseOptions[0],
            head: headOptions[0],
            glasses: nil,
            earrings: nil,
            beard: nil,
            hasFreckles: false,
            hasHairAccessory: false
        )
    }

    /// URL rasterizada para uso direto pelo `AsyncImage` do SwiftUI.
    /// As opções de cor e `scale=1.15` são exatamente as do preset Close Up.
    var imageURL: URL? {
        imageURL(size: 256)
    }

    func imageURL(size: Int) -> URL? {
        var queryItems = [
            URLQueryItem(name: "seed", value: seed),
            URLQueryItem(name: "size", value: String(min(max(size, 1), 256))),
            URLQueryItem(name: "scale", value: "1.15"),
            URLQueryItem(name: "backgroundColor", value: "f1ece4"),
            URLQueryItem(name: "skinColor", value: "fffdf9"),
            URLQueryItem(name: "hairColor", value: "2f2a24"),
            URLQueryItem(name: "outlineColor", value: "2f2a24"),
            URLQueryItem(name: "eyebrowsColor", value: "2f2a24"),
            URLQueryItem(name: "eyesColor", value: "2f2a24"),
            URLQueryItem(name: "noseColor", value: "2f2a24"),
            URLQueryItem(name: "mouthColor", value: "2f2a24"),
            URLQueryItem(name: "frecklesColor", value: "2f2a24"),
            URLQueryItem(name: "glassesColor", value: "2f2a24"),
            URLQueryItem(name: "earringsColor", value: "2f2a24"),
            URLQueryItem(name: "hairAccessoriesColor", value: "2f2a24"),
            URLQueryItem(name: "hairVariant", value: hair),
            URLQueryItem(name: "eyesVariant", value: eyes),
            URLQueryItem(name: "eyebrowsVariant", value: eyebrows),
            URLQueryItem(name: "mouthVariant", value: mouth),
            URLQueryItem(name: "noseVariant", value: nose),
            URLQueryItem(name: "headVariant", value: head)
        ]

        appendOptional(glasses, name: "glasses", to: &queryItems)
        appendOptional(earrings, name: "earrings", to: &queryItems)
        appendOptional(beard, name: "beard", to: &queryItems)
        queryItems.append(URLQueryItem(name: "frecklesProbability", value: hasFreckles ? "100" : "0"))
        queryItems.append(URLQueryItem(name: "hairAccessoriesProbability", value: hasHairAccessory ? "100" : "0"))
        if hasHairAccessory {
            queryItems.append(URLQueryItem(name: "hairAccessoriesVariant", value: "flowers"))
        }

        var components = URLComponents(string: "https://api.dicebear.com/10.x/\(Self.style)/png")
        components?.queryItems = queryItems
        return components?.url
    }

    private static func variants(count: Int) -> [String] {
        (1...count).map { String(format: "variant%02d", $0) }
    }

    private func appendOptional(
        _ value: String?,
        name: String,
        to queryItems: inout [URLQueryItem]
    ) {
        queryItems.append(URLQueryItem(name: "\(name)Probability", value: value == nil ? "0" : "100"))
        if let value {
            queryItems.append(URLQueryItem(name: "\(name)Variant", value: value))
        }
    }
}
