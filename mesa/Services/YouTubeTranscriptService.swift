import Foundation
import Supabase

struct RecipeImportOutcome {
    let recipes: [Recipe]
    let needsInput: Bool
    let message: String?
    let suggestedInputs: [String]
    let sourceKind: String
    let usedApify: Bool
    let estimatedFields: [String]
    let sourceEvidence: [String]
}

enum RecipeImportError: LocalizedError {
    case invalidVideoURL
    case duplicateRecipe
    case videoTooLong
    case videoTooLarge
    case videoUnavailable
    case quotaExhausted
    case noConnection
    case serviceUnavailable
    case invalidResponse
    case server(statusCode: Int)

    var errorDescription: String? {
        switch self {
        case .invalidVideoURL:
            return AppLocalization.string("import.error.invalid_url", defaultValue: "Enter a valid YouTube, TikTok, Instagram, or recipe website link.")
        case .duplicateRecipe:
            return AppLocalization.string("import.error.duplicate", defaultValue: "A recipe from this link is already saved in your collection.")
        case .videoTooLong:
            return AppLocalization.string("import.error.video_too_long", defaultValue: "Imported videos must be no longer than 3 minutes.")
        case .videoTooLarge:
            return AppLocalization.string("import.error.video_too_large", defaultValue: "Imported videos must be no larger than 100 MB.")
        case .videoUnavailable:
            return AppLocalization.string("import.error.video_unavailable", defaultValue: "This media could not be accessed. Make sure it is public or add text, screenshots, or a saved video.")
        case .quotaExhausted:
            return AppLocalization.string("import.error.quota", defaultValue: "The free import limit has been reached. Try again later.")
        case .noConnection:
            return AppLocalization.string("import.error.no_connection", defaultValue: "Unable to connect. Check your internet connection and try again.")
        case .serviceUnavailable:
            return AppLocalization.string("import.error.unavailable", defaultValue: "Import is temporarily unavailable. Try again in a few minutes.")
        case .invalidResponse:
            return AppLocalization.string("import.error.invalid_response", defaultValue: "The returned recipe could not be interpreted.")
        case .server:
            return AppLocalization.string("import.error.generic", defaultValue: "This recipe could not be imported.")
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

    func importRecipes(from videoURL: String) async throws -> RecipeImportOutcome {
        let cleanURL = videoURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Self.isValidVideoURL(cleanURL) else {
            throw RecipeImportError.invalidVideoURL
        }
        if let url = URL(string: cleanURL), Self.isRecipeWebsite(url),
           let evidence = try? await RecipeWebsiteExtractor.extract(from: url) {
            try Task.checkCancellation()
            let outcome = try await importContent(
                text: evidence,
                imageDataURLs: [],
                sourceURL: cleanURL
            )
            return RecipeImportOutcome(
                recipes: outcome.recipes,
                needsInput: outcome.needsInput,
                message: outcome.message,
                suggestedInputs: outcome.suggestedInputs,
                sourceKind: "website",
                usedApify: outcome.usedApify,
                estimatedFields: outcome.estimatedFields,
                sourceEvidence: outcome.sourceEvidence
            )
        }
        try Task.checkCancellation()
        var request = makeRequest(path: "/api/import-recipe")
        request.httpBody = try JSONEncoder().encode(
            ImportRecipeRequest(
                url: cleanURL,
                language: AppLocalization.locale.identifier == "en" ? "en" : "pt-BR"
            )
        )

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
            case 400:
                throw RecipeImportError.invalidVideoURL
            case 413:
                throw RecipeImportError.videoTooLarge
            case 422:
                throw RecipeImportError.videoTooLong
            case 429:
                throw RecipeImportError.quotaExhausted
            case 502:
                throw RecipeImportError.videoUnavailable
            case 500...599:
                throw RecipeImportError.serviceUnavailable
            default:
                throw RecipeImportError.server(statusCode: httpResponse.statusCode)
            }
        }

        guard let importResponse = try? JSONDecoder().decode(RecipeImportResponse.self, from: data) else {
            throw RecipeImportError.invalidResponse
        }
        guard !importResponse.recipes.isEmpty || importResponse.status == "needs_input" else {
            throw RecipeImportError.invalidResponse
        }
        return makeOutcome(importResponse, sourceURL: cleanURL)
    }

    func importContent(text: String, imageDataURLs: [String], sourceURL: String) async throws -> RecipeImportOutcome {
        var request = makeRequest(path: "/api/import-content")
        request.httpBody = try JSONEncoder().encode(ImportContentRequest(
            text: text,
            imageDataURLs: imageDataURLs,
            sourceURL: sourceURL,
            language: currentLanguage
        ))
        return try await performImport(request, sourceURL: sourceURL)
    }

    func importLocalVideo(
        fileURL: URL,
        userID: UUID,
        progress: @MainActor @escaping (LocalVideoImportStage) -> Void
    ) async throws -> RecipeImportOutcome {
        let values = try fileURL.resourceValues(forKeys: [.fileSizeKey])
        guard (values.fileSize ?? 0) <= 100 * 1024 * 1024 else {
            throw RecipeImportError.videoTooLarge
        }

        progress(.extractingEvidence)
        let evidence = try await LocalVideoEvidenceExtractor.extract(
            from: fileURL,
            language: currentLanguage
        )
        if !evidence.isEmpty {
            progress(.analyzingEvidence)
            let evidenceOutcome = try await importContent(
                text: evidence.recognizedText,
                imageDataURLs: evidence.imageDataURLs,
                sourceURL: "local-video"
            )
            if !evidenceOutcome.needsInput, !evidenceOutcome.recipes.isEmpty {
                return evidenceOutcome
            }
        }

        progress(.reducingVideo)
        let reducedURL = await LocalVideoEvidenceExtractor.makeReducedVideoCopy(from: fileURL)
        let uploadURL = reducedURL ?? fileURL
        defer {
            if let reducedURL {
                try? FileManager.default.removeItem(at: reducedURL)
            }
        }

        progress(.uploadingVideoFallback)
        let session = try await SupabaseService.client.auth.session
        let fileExtension = uploadURL.pathExtension.lowercased()
        let storagePath = "\(userID.uuidString)/\(UUID().uuidString).\(fileExtension)"
        try await SupabaseService.client.storage
            .from("recipe-imports")
            .upload(storagePath, fileURL: uploadURL, options: FileOptions(contentType: videoContentType(fileExtension)))

        var request = makeRequest(path: "/api/import-uploaded-video")
        request.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder().encode(
            ImportUploadedVideoRequest(storagePath: storagePath, language: currentLanguage)
        )
        do {
            return try await performImport(request, sourceURL: "local-video")
        } catch {
            _ = try? await SupabaseService.client.storage.from("recipe-imports").remove(paths: [storagePath])
            throw error
        }
    }

    private var currentLanguage: String {
        AppLocalization.locale.identifier == "en" ? "en" : "pt-BR"
    }

    private func performImport(_ request: URLRequest, sourceURL: String) async throws -> RecipeImportOutcome {
        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch let error as URLError where [
            .notConnectedToInternet, .networkConnectionLost, .cannotConnectToHost,
            .cannotFindHost, .dnsLookupFailed, .timedOut
        ].contains(error.code) {
            throw RecipeImportError.noConnection
        }
        guard let http = response as? HTTPURLResponse else { throw RecipeImportError.invalidResponse }
        guard (200...299).contains(http.statusCode) else {
            switch http.statusCode {
            case 401, 403: throw RecipeImportError.serviceUnavailable
            case 413: throw RecipeImportError.videoTooLarge
            case 422: throw RecipeImportError.videoTooLong
            case 429: throw RecipeImportError.quotaExhausted
            case 500...599: throw RecipeImportError.serviceUnavailable
            default: throw RecipeImportError.server(statusCode: http.statusCode)
            }
        }
        guard let decoded = try? JSONDecoder().decode(RecipeImportResponse.self, from: data) else {
            throw RecipeImportError.invalidResponse
        }
        return makeOutcome(decoded, sourceURL: sourceURL)
    }

    private func makeOutcome(_ response: RecipeImportResponse, sourceURL: String) -> RecipeImportOutcome {
        RecipeImportOutcome(
            recipes: response.recipes.map { $0.toDomain(sourceURL: sourceURL) },
            needsInput: response.status == "needs_input",
            message: response.message,
            suggestedInputs: response.suggestedInputs,
            sourceKind: response.sourceKind,
            usedApify: response.usedApify,
            estimatedFields: response.recipes.flatMap(\.estimatedFields),
            sourceEvidence: response.recipes.flatMap(\.sourceEvidence)
        )
    }

    private func videoContentType(_ fileExtension: String) -> String {
        fileExtension == "mov" ? "video/quicktime" : (fileExtension == "m4v" ? "video/x-m4v" : "video/mp4")
    }

    private static func isValidVideoURL(_ value: String) -> Bool {
        guard let components = URLComponents(string: value),
              components.scheme == "https",
              let host = components.host?.lowercased() else {
            return false
        }

        return !host.isEmpty
    }

    private static func isRecipeWebsite(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return !["youtube.com", "youtu.be", "tiktok.com", "instagram.com"].contains {
            host == $0 || host.hasSuffix("." + $0)
        }
    }
}
