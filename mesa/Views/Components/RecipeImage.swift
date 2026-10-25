import SwiftUI
import ImageIO

struct RecipeImage: View {
    let imageName: String
    var imageData: Data? = nil
    @Environment(\.displayScale) private var displayScale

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
            let side = min(geometry.size.width, geometry.size.height)
            let maxPixel = max(geometry.size.width, geometry.size.height) * displayScale

            Group {
                if let imageData,
                   let uiImage = RecipeImageCache.image(from: imageData, maxPixelSize: maxPixel) {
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

// MARK: - Cache

/// Decodifica a capa já reduzida ao tamanho de exibição e guarda em memória.
/// Antes, cada card decodificava o JPEG original (foto de câmera) a cada render.
enum RecipeImageCache {
    nonisolated(unsafe) private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 120
        return cache
    }()

    static func image(from data: Data, maxPixelSize: CGFloat) -> UIImage? {
        // Agrupa em faixas de 200px para reaproveitar o mesmo resultado em tamanhos parecidos.
        let bucket = max(200, Int((maxPixelSize / 200).rounded(.up)) * 200)
        let key = "\(data.count)-\(fingerprint(of: data))-\(bucket)" as NSString

        if let cached = cache.object(forKey: key) { return cached }

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: bucket
        ]

        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { return nil }

        let image = UIImage(cgImage: cgImage)
        cache.setObject(image, forKey: key)
        return image
    }

    /// Amostra início, meio e fim dos bytes: barato e suficiente para diferenciar capas.
    private static func fingerprint(of data: Data) -> Int {
        var hasher = Hasher()
        hasher.combine(data.prefix(256))
        hasher.combine(data.dropFirst(data.count / 2).prefix(256))
        hasher.combine(data.suffix(256))
        return hasher.finalize()
    }
}

extension UIImage {
    /// Reduz para caber em `maxDimension` (lado maior). Use antes de salvar/enviar a capa.
    func resizedToFit(maxDimension: CGFloat) -> UIImage {
        let longest = max(size.width, size.height)
        guard longest > maxDimension else { return self }

        let ratio = maxDimension / longest
        let newSize = CGSize(width: size.width * ratio, height: size.height * ratio)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1

        return UIGraphicsImageRenderer(size: newSize, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: newSize))
        }
    }
}
