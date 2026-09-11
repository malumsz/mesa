import SwiftUI

struct AnimatedSplashView: View {
    let onFinished: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var bowlVisible = false
    @State private var ingredientsVisible = false
    @State private var screenOpacity = 1.0
    @State private var lettersVisible = false
    @State private var irisScale: CGFloat = 1

    // Original 1024-point SVG coordinates keep all layers aligned exactly.
    private let ingredients: [(asset: String, surface: CGFloat, depth: CGFloat)] = [
        ("MesaLeafLeft", 500, 270),
        ("MesaLeafRight", 412, 240),
        ("MesaPepper", 615, 390),
        ("MesaSeedLarge", 574, 85),
        ("MesaSeedSmall", 470, 65)
    ]

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width * 0.82, proxy.size.height * 0.52, 380)
            ZStack {
                // Matches the static launch screen for a seamless handoff.
                Color(red: 243 / 255, green: 115 / 255, blue: 23 / 255)
                ZStack {
                    layer("MesaBowl")
                    // Composite the left contours before fading so overlaps stay uniform.
                    contourLayer("MesaLeavesContour", delay: 0.24)
                    contourLayer("MesaPepperContour", delay: 0.63)
                    ForEach(ingredients.indices, id: \.self) { index in
                        emergingLayer(ingredients[index].asset, index: index, side: side)
                    }
                }
                .frame(width: side, height: side)
                .scaleEffect(bowlVisible || reduceMotion ? 1 : 0.94)
                .offset(y: -side * 0.18 + (bowlVisible || reduceMotion ? 0 : 12))
                .opacity(bowlVisible ? 1 : 0)

                wordmark(scale: side / 322)
                    .position(x: proxy.size.width / 2, y: proxy.size.height / 2 + side * 0.58)
            }
            .opacity(screenOpacity)
            .mask {
                Circle()
                    .frame(
                        width: hypot(proxy.size.width, proxy.size.height),
                        height: hypot(proxy.size.width, proxy.size.height)
                    )
                    .scaleEffect(irisScale)
                    .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
            }
            .task { await play() }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    private func wordmark(scale: CGFloat) -> some View {
        let letters: [(asset: String, width: CGFloat)] = [
            ("MesaSplashLetterM", 61),
            ("MesaSplashLetterE", 40),
            ("MesaSplashLetterS", 38),
            ("MesaSplashLetterA", 38)
        ]
        return HStack(spacing: 0) {
            ForEach(letters.indices, id: \.self) { index in
                layer(letters[index].asset)
                    .frame(width: letters[index].width * scale, height: 42 * scale)
                    .offset(y: lettersVisible || reduceMotion ? 0 : 40 * scale)
                    .opacity(lettersVisible ? 1 : 0)
                    .animation(
                        reduceMotion ? .easeOut(duration: 0.2) :
                            .timingCurve(0.215, 0.61, 0.355, 1, duration: 0.5)
                            .delay(Double(index) * 0.08),
                        value: lettersVisible
                    )
            }
        }
    }

    private func contourLayer(_ name: String, delay: Double) -> some View {
        layer(name)
            .compositingGroup()
            .opacity(ingredientsVisible ? 1 : 0)
            .animation(
                .easeInOut(duration: reduceMotion ? 0.2 : 0.38)
                    .delay(reduceMotion ? 0 : delay),
                value: ingredientsVisible
            )
    }

    private func emergingLayer(_ name: String, index: Int, side: CGFloat) -> some View {
        let ingredient = ingredients[index]
        return layer(name)
            .offset(y: ingredientsVisible || reduceMotion ? 0 : (ingredient.depth + 48) / 1024 * side)
            .opacity(reduceMotion && !ingredientsVisible ? 0 : 1)
            .mask(alignment: .top) {
                // Fade below the final silhouette so the settled artwork stays opaque.
                VStack(spacing: 0) {
                    Rectangle()
                        .frame(height: ingredient.surface / 1024 * side)
                    LinearGradient(
                        colors: [.black, .clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 48 / 1024 * side)
                }
            }
            .animation(
                reduceMotion ? .easeOut(duration: 0.2) :
                    .timingCurve(0.22, 0.75, 0.25, 1, duration: 0.68)
                    .delay(Double(index) * 0.2),
                value: ingredientsVisible
            )
    }

    private func layer(_ name: String) -> some View {
        Image(name)
            .resizable()
            .scaledToFit()
    }

    @MainActor
    private func play() async {
        do {
            try await Task.sleep(for: .milliseconds(100))
            withAnimation(.easeOut(duration: reduceMotion ? 0.2 : 0.54)) {
                bowlVisible = true
            }
            try await Task.sleep(for: .milliseconds(reduceMotion ? 0 : 300))
            ingredientsVisible = true
            try await Task.sleep(for: .milliseconds(reduceMotion ? 0 : 1_500))
            lettersVisible = true
            try await Task.sleep(for: .milliseconds(reduceMotion ? 400 : 900))
            if reduceMotion {
                withAnimation(.easeInOut(duration: 0.35)) {
                    screenOpacity = 0
                }
            } else {
                withAnimation(.timingCurve(0.65, 0, 0.85, 0.35, duration: 0.6)) {
                    irisScale = 0
                }
            }
            try await Task.sleep(for: .milliseconds(reduceMotion ? 350 : 620))
            onFinished()
        } catch {
            // A removed splash must not finish a cancelled presentation.
        }
    }
}

#Preview {
    AnimatedSplashView(onFinished: {})
}
