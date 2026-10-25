import SwiftUI

/// Fade suave nas bordas de um scroll, só aparece do lado em que ainda existe conteúdo.
/// Usa `onScrollGeometryChange` (nativo) para saber onde o conteúdo continua
/// e uma máscara para esmaecer, então funciona em ScrollView e List.
struct ScrollFade: ViewModifier {
    let axis: Axis
    var leadingLength: CGFloat
    var trailingLength: CGFloat

    @State private var edges: Edge.Set = []

    func body(content: Content) -> some View {
        let axis = self.axis

        content
            .onScrollGeometryChange(for: Edge.Set.self) { geometry in
                var result: Edge.Set = []
                switch axis {
                case .horizontal:
                    let lead = geometry.contentOffset.x + geometry.contentInsets.leading
                    let trail = geometry.contentSize.width - geometry.containerSize.width
                        - geometry.contentOffset.x + geometry.contentInsets.trailing
                    if lead > 2 { result.insert(.leading) }
                    if trail > 2 { result.insert(.trailing) }
                case .vertical:
                    let top = geometry.contentOffset.y + geometry.contentInsets.top
                    let bottom = geometry.contentSize.height - geometry.containerSize.height
                        - geometry.contentOffset.y + geometry.contentInsets.bottom
                    if top > 2 { result.insert(.top) }
                    if bottom > 2 { result.insert(.bottom) }
                }
                return result
            } action: { _, newValue in
                withAnimation(.easeOut(duration: 0.2)) {
                    edges = newValue
                }
            }
            .mask { maskView }
    }

    @ViewBuilder
    private var maskView: some View {
        switch axis {
        case .horizontal:
            HStack(spacing: 0) {
                fade(active: edges.contains(.leading), from: .leading, to: .trailing)
                    .frame(width: leadingLength)
                Rectangle()
                fade(active: edges.contains(.trailing), from: .trailing, to: .leading)
                    .frame(width: trailingLength)
            }
        case .vertical:
            VStack(spacing: 0) {
                fade(active: edges.contains(.top), from: .top, to: .bottom)
                    .frame(height: leadingLength)
                Rectangle()
                fade(active: edges.contains(.bottom), from: .bottom, to: .top)
                    .frame(height: trailingLength)
            }
        }
    }

    /// Opaco quando não há mais conteúdo daquele lado, gradiente quando há.
    private func fade(active: Bool, from: UnitPoint, to: UnitPoint) -> some View {
        ZStack {
            Rectangle().opacity(active ? 0 : 1)
            LinearGradient(colors: [.clear, .black], startPoint: from, endPoint: to)
                .opacity(active ? 1 : 0)
        }
    }
}

extension View {
    /// - Parameters:
    ///   - leading: tamanho do fade no começo (esquerda ou topo)
    ///   - trailing: tamanho do fade no fim (direita ou base)
    func scrollFade(_ axis: Axis, leading: CGFloat = 24, trailing: CGFloat = 24) -> some View {
        modifier(ScrollFade(axis: axis, leadingLength: leading, trailingLength: trailing))
    }
}
