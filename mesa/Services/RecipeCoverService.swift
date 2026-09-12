import Foundation
import Supabase

@MainActor
enum RecipeCoverService {
    struct Payload: Encodable {
        let title: String
        let ingredients: String
        let instructions: String
    }
    private struct Result: Decodable { let image_base64: String }
    private struct Failure: Decodable { let detail: String }

    static func generate(title: String, ingredients: String, instructions: String) async throws -> Data {
        let session = try await SupabaseService.client.auth.session
        var request = URLRequest(url: BackendConfiguration.baseURL.appending(path: "/api/recipe-cover"))
        request.httpMethod = "POST"
        request.timeoutInterval = 75
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(BackendConfiguration.apiKey, forHTTPHeaderField: "X-API-Key")
        request.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder().encode(Payload(
            title: String(title.prefix(160)), ingredients: String(ingredients.prefix(800)),
            instructions: String(instructions.prefix(600))))
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            let code = (try? JSONDecoder().decode(Failure.self, from: data))?.detail
            let message: String
            switch code {
            case "cover_user_limit": message = "You've used today's 10 cover attempts. Try again tomorrow."
            case "cover_daily_limit": message = "Today's cover limit has been reached. Try again tomorrow."
            default: message = "Cover generation is unavailable. Please try again later."
            }
            throw NSError(domain: "RecipeCover", code: 1, userInfo: [NSLocalizedDescriptionKey:
                AppLocalization.string(message, defaultValue: message)])
        }
        let result = try JSONDecoder().decode(Result.self, from: data)
        guard let image = Data(base64Encoded: result.image_base64) else { throw URLError(.cannotDecodeContentData) }
        return image
    }
}
