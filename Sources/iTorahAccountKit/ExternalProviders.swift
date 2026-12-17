import Foundation

public struct ITorahExternalProvider: Codable, Equatable, Hashable, Identifiable, Sendable {
    public let id: String
    public let category: String
    public let titleEN: String
    public let titleHE: String
    public let subtitleEN: String
    public let subtitleHE: String
    public let icon: String
    public let supportsLogin: Bool
    public let configured: Bool
    public let connected: Bool
    public let connectedEmail: String?
    public let connectedName: String?
    public let scopes: String?
    public let callbackURL: String?
    public let authMode: String?
    public let credentialKind: String?
    public let credentialHelpURL: String?

    public var isCredentialBased: Bool {
        authMode == "credentials"
    }

    public var isHebrewLocale: Bool {
        Locale.preferredLanguages.first?.hasPrefix("he") == true
    }

    public var localizedTitle: String {
        isHebrewLocale ? titleHE : titleEN
    }

    public var localizedSubtitle: String {
        isHebrewLocale ? subtitleHE : subtitleEN
    }

    enum CodingKeys: String, CodingKey {
        case id, category, icon, configured, connected, scopes
        case titleEN = "title_en"
        case titleHE = "title_he"
        case subtitleEN = "subtitle_en"
        case subtitleHE = "subtitle_he"
        case supportsLogin = "supports_login"
        case connectedEmail = "connected_email"
        case connectedName = "connected_name"
        case callbackURL = "callback_url"
        case authMode = "auth_mode"
        case credentialKind = "credential_kind"
        case credentialHelpURL = "credential_help_url"
    }
}

struct ProvidersListResponse: Decodable {
    let ok: Bool?
    let signedIn: Bool?
    let providers: [ITorahExternalProvider]?
    let error: String?

    enum CodingKeys: String, CodingKey {
        case ok, providers, error
        case signedIn = "signed_in"
    }
}

struct ProviderStartResponse: Decodable {
    let ok: Bool?
    let provider: String?
    let authorizeURL: String?
    let error: String?

    enum CodingKeys: String, CodingKey {
        case ok, provider, error
        case authorizeURL = "authorize_url"
    }
}
