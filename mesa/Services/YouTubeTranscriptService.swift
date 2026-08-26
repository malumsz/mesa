import Foundation

enum RecipeImportError: LocalizedError {
    case invalidYouTubeURL
    case duplicateRecipe
    case quotaExhausted
    case noConnection
    case serviceUnavailable
    case invalidResponse
    case server(statusCode: Int)

    var errorDescription: String? {
        switch self {
        case .invalidYouTubeURL:
            return String(localized: "import.error.invalid_url", defaultValue: "Insira um link válido de vídeo do YouTube.")
        case .duplicateRecipe:
            return String(localized: "import.error.duplicate", defaultValue: "Uma receita desse vídeo já está salva na sua coleção.")
        case .quotaExhausted:
            return String(localized: "import.error.quota", defaultValue: "O limite gratuito de importações foi atingido. Tente novamente mais tarde.")
        case .noConnection:
            return String(localized: "import.error.no_connection", defaultValue: "Não foi possível conectar. Verifique sua internet e tente novamente.")
        case .serviceUnavailable:
            return String(localized: "import.error.unavailable", defaultValue: "A importação está temporariamente indisponível. Tente novamente em alguns minutos.")
        case .invalidResponse:
            return String(localized: "import.error.invalid_response", defaultValue: "Não foi possível interpretar a receita retornada.")
        case .server:
            return String(localized: "import.error.generic", defaultValue: "Não foi possível importar essa receita.")
        }
    }
}

final class YouTubeTranscriptService {

    static let shared = YouTubeTranscriptService()

    private init() {}

    private let baseURL = BackendConfiguration.baseURL

    private func makeRequest(path: String) -> URLRequest {
        var request = URLRequest(url: baseURL.appending(path: path))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(BackendConfiguration.apiKey, forHTTPHeaderField: "X-API-Key")
        return request
    }

    private func parseErrorMessage(from data: Data, defaultMessage: String) -> String {
        struct ErrorResponse: Decodable {
            let detail: String
        }
        if let decoded = try? JSONDecoder().decode(ErrorResponse.self, from: data) {
            return decoded.detail
        }
        return String(data: data, encoding: .utf8) ?? defaultMessage
    }

    func fetchTranscript(from youtubeURL: String) async throws -> TranscriptResponse {
        var request = makeRequest(path: "/api/transcript")

        let body = TranscriptRequest(
            url: youtubeURL.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        request.httpBody = try JSONEncoder().encode(body)

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            let message = parseErrorMessage(from: data, defaultMessage: "Erro ao buscar transcrição.")
            throw NSError(
                domain: "YouTubeTranscriptService",
                code: httpResponse.statusCode,
                userInfo: [NSLocalizedDescriptionKey: message]
            )
        }

        return try JSONDecoder().decode(TranscriptResponse.self, from: data)
    }

    func parseRecipe(from transcript: String, sourceURL: String = "YouTube") async throws -> [Recipe] {
        var request = makeRequest(path: "/api/parse-recipe")

        let body = ParseRecipeRequest(transcript: transcript)
        request.httpBody = try JSONEncoder().encode(body)

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            let message = parseErrorMessage(from: data, defaultMessage: "Erro ao processar receita na IA.")
            throw NSError(
                domain: "YouTubeTranscriptService",
                code: httpResponse.statusCode,
                userInfo: [NSLocalizedDescriptionKey: message]
            )
        }

        let importResponse = try JSONDecoder().decode(RecipeImportResponse.self, from: data)
        return importResponse.recipes.map { $0.toDomain(sourceURL: sourceURL) }
    }

    func importRecipes(from youtubeURL: String) async throws -> [Recipe] {
        var request = makeRequest(path: "/api/import-recipe")
        let cleanURL = youtubeURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Self.isValidYouTubeURL(cleanURL) else {
            throw RecipeImportError.invalidYouTubeURL
        }
        request.httpBody = try JSONEncoder().encode(ImportRecipeRequest(url: cleanURL))

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch let error as URLError where [
            .notConnectedToInternet, .networkConnectionLost, .cannotConnectToHost,
            .cannotFindHost, .dnsLookupFailed, .timedOut
        ].contains(error.code) {
            throw RecipeImportError.noConnection
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw RecipeImportError.invalidResponse
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            switch httpResponse.statusCode {
            case 400, 422:
                throw RecipeImportError.invalidYouTubeURL
            case 429:
                throw RecipeImportError.quotaExhausted
            case 500...599:
                throw RecipeImportError.serviceUnavailable
            default:
                throw RecipeImportError.server(statusCode: httpResponse.statusCode)
            }
        }

        guard let importResponse = try? JSONDecoder().decode(RecipeImportResponse.self, from: data) else {
            throw RecipeImportError.invalidResponse
        }
        guard !importResponse.recipes.isEmpty else {
            throw RecipeImportError.invalidResponse
        }
        return importResponse.recipes.map { $0.toDomain(sourceURL: cleanURL) }
    }

    private static func isValidYouTubeURL(_ value: String) -> Bool {
        guard let components = URLComponents(string: value),
              components.scheme == "https",
              let host = components.host?.lowercased() else {
            return false
        }

        let validHosts = ["youtube.com", "www.youtube.com", "m.youtube.com", "youtu.be"]
        return validHosts.contains(host)
    }
}
