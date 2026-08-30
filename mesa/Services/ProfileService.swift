import Foundation
import Supabase

/// Mantém os dados públicos mínimos usados para identificar o autor de uma receita.
@MainActor
enum ProfileService {
    static func fetchDisplayName(
        userID: UUID,
        client: SupabaseClient
    ) async throws -> String? {
        let profile: ProfileDisplayName = try await client
            .from("profiles")
            .select("display_name")
            .eq("id", value: userID)
            .single()
            .execute()
            .value
        return profile.displayName
    }

    static func updateDisplayName(
        _ displayName: String,
        userID: UUID,
        client: SupabaseClient
    ) async throws {
        try await client
            .from("profiles")
            .update(ProfileDisplayName(displayName: displayName))
            .eq("id", value: userID)
            .execute()
    }

    static func upsert(
        userID: UUID,
        avatar: AvatarConfiguration,
        client: SupabaseClient
    ) async throws {
        let profile = ProfileUpsert(userID: userID, avatar: avatar)
        try await client
            .from("profiles")
            .upsert(profile, onConflict: "id", returning: .minimal)
            .execute()
    }
}

private struct ProfileDisplayName: Codable {
    let displayName: String?

    enum CodingKeys: String, CodingKey {
        case displayName = "display_name"
    }
}

private struct ProfileUpsert: Encodable {
    let id: UUID
    let avatarProvider: String
    let avatarStyle: String
    let avatarPreset: String
    let avatarSeed: String
    let avatarHair: String
    let avatarEyes: String
    let avatarEyebrows: String
    let avatarMouth: String
    let avatarNose: String
    let avatarHead: String
    let avatarGlasses: String?
    let avatarEarrings: String?
    let avatarBeard: String?
    let avatarFreckles: Bool
    let avatarHairAccessory: Bool

    init(userID: UUID, avatar: AvatarConfiguration) {
        id = userID
        avatarProvider = "dicebear"
        avatarStyle = AvatarConfiguration.style
        avatarPreset = AvatarConfiguration.preset
        avatarSeed = avatar.seed
        avatarHair = avatar.hair
        avatarEyes = avatar.eyes
        avatarEyebrows = avatar.eyebrows
        avatarMouth = avatar.mouth
        avatarNose = avatar.nose
        avatarHead = avatar.head
        avatarGlasses = avatar.glasses
        avatarEarrings = avatar.earrings
        avatarBeard = avatar.beard
        avatarFreckles = avatar.hasFreckles
        avatarHairAccessory = avatar.hasHairAccessory
    }

    enum CodingKeys: String, CodingKey {
        case id
        case avatarProvider = "avatar_provider"
        case avatarStyle = "avatar_style"
        case avatarPreset = "avatar_preset"
        case avatarSeed = "avatar_seed"
        case avatarHair = "avatar_hair"
        case avatarEyes = "avatar_eyes"
        case avatarEyebrows = "avatar_eyebrows"
        case avatarMouth = "avatar_mouth"
        case avatarNose = "avatar_nose"
        case avatarHead = "avatar_head"
        case avatarGlasses = "avatar_glasses"
        case avatarEarrings = "avatar_earrings"
        case avatarBeard = "avatar_beard"
        case avatarFreckles = "avatar_freckles"
        case avatarHairAccessory = "avatar_hair_accessory"
    }
}
