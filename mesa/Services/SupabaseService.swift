import Foundation
import Supabase

/// Ponto único de acesso do Mesa aos recursos do Supabase.
/// Começaremos usando somente `client.auth` para contas e sessões.
enum SupabaseService {
    /// Destino usado pelos e-mails de confirmação para retornar ao aplicativo.
    static let authCallbackURL = URL(string: "mesa://auth-callback")!

    static let client = SupabaseClient(
        supabaseURL: SupabaseConfiguration.projectURL,
        supabaseKey: SupabaseConfiguration.publishableKey
    )
}
