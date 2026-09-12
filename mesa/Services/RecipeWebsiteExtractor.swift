import Foundation

enum RecipeWebsiteExtractor {
    static func extract(from url: URL) async throws -> String? {
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue("text/html", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let response = response as? HTTPURLResponse,
              (200...299).contains(response.statusCode),
              data.count <= 2 * 1024 * 1024,
              let html = String(data: data, encoding: .utf8) else { return nil }

        let pattern = #"<script\b[^>]*\btype\s*=\s*["']application/ld\+json["'][^>]*>(.*?)</script>"#
        let expression = try NSRegularExpression(
            pattern: pattern,
            options: [.caseInsensitive, .dotMatchesLineSeparators]
        )
        let range = NSRange(html.startIndex..<html.endIndex, in: html)
        for match in expression.matches(in: html, range: range) {
            guard let bodyRange = Range(match.range(at: 1), in: html),
                  let data = html[bodyRange].data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: data),
                  let recipe = firstRecipe(in: json),
                  let recipeData = try? JSONSerialization.data(withJSONObject: recipe, options: [.sortedKeys]),
                  let recipeText = String(data: recipeData, encoding: .utf8) else { continue }
            return "Receita Schema.org extraída da página. Preserve fielmente ingredientes, quantidades e instruções; apenas normalize e traduza para o idioma solicitado:\n" +
                String(recipeText.prefix(24_000))
        }
        return nil
    }

    private static func firstRecipe(in value: Any) -> [String: Any]? {
        if let values = value as? [Any] {
            return values.lazy.compactMap(firstRecipe).first
        }
        guard let object = value as? [String: Any] else { return nil }
        let types = object["@type"] as? [String] ?? (object["@type"] as? String).map { [$0] } ?? []
        if types.contains(where: { $0.caseInsensitiveCompare("Recipe") == .orderedSame }) {
            return object
        }
        for key in ["@graph", "mainEntity", "itemListElement"] {
            if let nested = object[key], let found = firstRecipe(in: nested) {
                return found
            }
        }
        return nil
    }
}
