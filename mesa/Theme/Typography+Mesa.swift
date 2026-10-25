import SwiftUI

/// A compact, shared type scale for every recipe surface.
///
/// The scale deliberately has only five roles: display, title, subtitle, body,
/// and caption.  This keeps a recipe page readable without adding one-off
/// styles for each card or control.
enum MesaTypography {
    static let display = Font.system(size: 28, weight: .bold, design: .rounded)
    static let title = Font.system(size: 16, weight: .semibold, design: .rounded)
    static let subtitle = Font.system(size: 14, weight: .semibold, design: .rounded)
    static let body = Font.system(size: 13, weight: .regular, design: .rounded)
    static let caption = Font.system(size: 12, weight: .regular, design: .rounded)
}
