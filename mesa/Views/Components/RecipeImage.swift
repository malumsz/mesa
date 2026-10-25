import SwiftUI

struct RecipeImage: View {
    let imageName: String
    var imageData: Data? = nil

    private var placeholder: (icon: String, colors: [Color]) {
        switch imageName {
        case "recipe_teriyaki_chicken":
            return ("takeoutbag.and.cup.and.straw.fill", [Color(hex: "D9752A"), Color(hex: "F2B15A")])
        case "recipe_unstuffed_peppers":
            return ("flame.fill", [Color(hex: "C1442A"), Color(hex: "E8794F")])
        case "recipe_poached_eggs":
            return ("sun.max.fill", [Color(hex: "E0A62E"), Color(hex: "F5D77A")])
        case "recipe_pizza":
            return ("circle.grid.cross.fill", [Color(hex: "B5471F"), Color(hex: "E0895A")])
        default:
            return ("carrot.fill", [
                Color(light: Color(hex: "FFE9CF"), dark: Color(hex: "3A2A1A")),
                Color(light: Color(hex: "FFF5E8"), dark: Color(hex: "2B2118"))
            ])
        }
    }

    var body: some View {
        GeometryReader { geometry in
            Group {
                if let imageData, let uiImage = UIImage(data: imageData) {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                } else if let uiImage = UIImage(named: imageName) {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                } else {
                    ZStack {
                        LinearGradient(
                            colors: placeholder.colors,
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )

                        let side = min(geometry.size.width, geometry.size.height)

                        Circle()
                            .fill(Color.appAccent.opacity(0.16))
                            .frame(width: side * 0.56, height: side * 0.56)

                        Image(systemName: placeholder.icon)
                            .font(.system(size: side * 0.26, weight: .semibold))
                            .foregroundStyle(imageName.isEmpty ? Color.appAccent : .white.opacity(0.9))
                    }
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipped()
        }
    }
}
