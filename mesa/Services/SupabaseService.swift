import Foundation
import Supabase

/// Ponto único de acesso do Mesa aos recursos do Supabase.
/// Começaremos usando somente `client.auth` para contas e sessões.
enum SupabaseService {
    /// Página HTTPS mostra o resultado mesmo quando o navegador bloqueia deep links.
    static let emailConfirmationURL = BackendConfiguration.baseURL
        .appendingPathComponent("auth/confirmed")
    static let passwordRecoveryURL = URL(string: emailConfirmationURL.absoluteString + "#recovery")!

    /// Destino final usado pela página HTTPS para retornar ao aplicativo.
    static let appCallbackURL = URL(string: "mesa://auth-callback")!

    static let client = SupabaseClient(
        supabaseURL: SupabaseConfiguration.projectURL,
        supabaseKey: SupabaseConfiguration.publishableKey
    )
}
