import SwiftUI

extension Color {

    init(hex: String) {
        let scanner = Scanner(string: hex)
        var rgbValue: UInt64 = 0
        scanner.scanHexInt64(&rgbValue)
        let r = Double((rgbValue & 0xFF0000) >> 16) / 255
        let g = Double((rgbValue & 0x00FF00) >> 8) / 255
        let b = Double(rgbValue & 0x0000FF) / 255
        self.init(red: r, green: g, blue: b)
    }

    /// Cor que muda automaticamente entre light/dark mode
    init(light: Color, dark: Color) {
        self.init(UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(dark) : UIColor(light)
        })
    }
}

extension Color {
    // Cor de destaque (laranja) — igual nos dois modos
    static let appAccent = Color(hex: "F68B1F")

    // Creme usado nas experiências de marca e telas de confirmação.
    static let appCreamBackground = Color(
        light: Color(hex: "FFF7EC"),
        dark: Color(hex: "1F1A15")
    )

    // Fundo geral da tela
    static let appBackground = Color(
        light: Color(hex: "F4F4F4"),
        dark: Color(hex: "1C1C1C")
    )

    // Fundo de cards / superfícies elevadas
    static let appSurface = Color(
        light: .white,
        dark: Color(hex: "2B2B2B")
    )

    // Fundo de chips não selecionados (categorias, tags)
    static let appChip = Color(
        light: Color(hex: "E8E8E8"),
        dark: Color(hex: "3A3A3A")
    )

    // Fundo dos botões circulares (voltar, favorito, menu)
    static let appCircleButton = Color(
        light: .white,
        dark: Color(hex: "2B2B2B")
    )

    // Texto/ícone usado EM CIMA de fundos laranja (badges, tab selecionada).
    // No dark mode vira quase-preto em vez de branco, igual ao concept.
    static let appOnAccent = Color(
        light: .white,
        dark: Color(hex: "1C1C1C")
    )

    static let appTextPrimary = Color(
        light: .black,
        dark: .white
    )

    static let appTextSecondary = Color(
        light: Color(hex: "6B6B6B"),
        dark: Color(hex: "A0A0A0")
    )
}
