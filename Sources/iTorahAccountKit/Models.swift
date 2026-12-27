import Foundation

public struct ITorahAccount: Codable, Equatable, Hashable, Identifiable, Sendable {
    public let subject: String
    public let username: String
    public let displayName: String
    public let kind: String

    public var id: String { subject }

    public init(subject: String, username: String, displayName: String, kind: String = "customer") {
        self.subject = subject
        self.username = username
        self.displayName = displayName
        self.kind = kind
    }

    public var initials: String {
        let source = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallback = username.trimmingCharacters(in: .whitespacesAndNewlines)
        let raw = source.isEmpty ? fallback : source
        // Strip @domain from emails so "davidpovarski1@gmail.com" produces "D" (or "DP" for "david.povarsky@..."), never "DG".
        let core: String
        if let at = raw.firstIndex(of: "@") {
            core = String(raw[..<at])
        } else {
            core = raw
        }
        let parts = core.split { $0 == " " || $0 == "." || $0 == "_" || $0 == "-" }
        let letters = parts.prefix(2).compactMap { $0.first.map { String($0).uppercased() } }.joined()
        if !letters.isEmpty { return letters }
        return String(core.prefix(1)).uppercased()
    }

    enum CodingKeys: String, CodingKey {
        case subject
        case username
        case displayName = "display_name"
        case kind
    }
}

public struct ITorahAccountSession: Codable, Equatable, Identifiable, Sendable {
    public let account: ITorahAccount
    public let sessionToken: String
    public var pushLinked: Bool
    public var deviceID: String?
    public var updatedAt: Date

    public var id: String { account.subject }

    public init(
        account: ITorahAccount,
        sessionToken: String,
        pushLinked: Bool = false,
        deviceID: String? = nil,
        updatedAt: Date = Date()
    ) {
        self.account = account
        self.sessionToken = sessionToken
        self.pushLinked = pushLinked
        self.deviceID = deviceID
        self.updatedAt = updatedAt
    }
}

public struct ITorahAccountConfiguration: Sendable {
    public let baseURL: URL
    public let appGroupID: String
    public let keychainAccessGroup: String?
    public let keychainService: String
    public let manageAccountURL: URL?

    public init(
        baseURL: URL = ITorahAccountConfiguration.defaultBaseURL(),
        appGroupID: String = "group.com.itorah.shared",
        keychainAccessGroup: String? = ITorahAccountConfiguration.defaultKeychainAccessGroup(),
        keychainService: String = "com.itorah.shared.account.sessions.v1",
        manageAccountURL: URL? = URL(string: "itorahsettings://account")
    ) {
        self.baseURL = baseURL
        self.appGroupID = appGroupID
        self.keychainAccessGroup = keychainAccessGroup
        self.keychainService = keychainService
        self.manageAccountURL = manageAccountURL
    }

    public static func defaultBaseURL() -> URL {
        if let raw = Bundle.main.infoDictionary?["iTorahAccountBaseURL"] as? String,
           let url = URL(string: raw),
           url.scheme == "https" {
            return url
        }
        return URL(string: "https://mcp.itorah.pp.ua")!
    }

    public static func defaultKeychainAccessGroup() -> String? {
        guard let raw = Bundle.main.infoDictionary?["SharedKeychainAccessGroup"] as? String,
              !raw.isEmpty,
              !raw.contains("$(") else {
            return nil
        }
        return raw
    }
}

public enum ITorahAuthError: LocalizedError, Equatable, Sendable {
    case invalidUsername
    case weakPassword
    case usernameTaken
    case invalidCredentials
    case rateLimited
    case unauthorized
    case network(String)
    case server(Int, String)

    public var errorDescription: String? {
        switch self {
        case .invalidUsername:
            return NSLocalizedString("itorah.auth.error.invalidUsername", bundle: .module, comment: "")
        case .weakPassword:
            return NSLocalizedString("itorah.auth.error.weakPassword", bundle: .module, comment: "")
        case .usernameTaken:
            return NSLocalizedString("itorah.auth.error.usernameTaken", bundle: .module, comment: "")
        case .invalidCredentials:
            return NSLocalizedString("itorah.auth.error.invalidCredentials", bundle: .module, comment: "")
        case .rateLimited:
            return NSLocalizedString("itorah.auth.error.rateLimited", bundle: .module, comment: "")
        case .unauthorized:
            return NSLocalizedString("itorah.auth.error.unauthorized", bundle: .module, comment: "")
        case .network(let detail):
            let fmt = NSLocalizedString("itorah.auth.error.network", bundle: .module, comment: "")
            return String(format: fmt, detail)
        case .server(let code, let raw):
            let fmt = NSLocalizedString("itorah.auth.error.server", bundle: .module, comment: "")
            return String(format: fmt, code, raw)
        }
    }

    static func fromServer(status: Int, code: String) -> ITorahAuthError {
        // A transient response cannot establish that the stored session was revoked.
        if status == 429 { return .rateLimited }
        if status == 408 || status >= 500 { return .server(status, code) }
        switch code {
        case "invalid_username": return .invalidUsername
        case "weak_password": return .weakPassword
        case "username_taken": return .usernameTaken
        case "invalid_credentials", "access_denied": return .invalidCredentials
        case "rate_limited", "temporarily_locked": return .rateLimited
        case "unauthorized": return .unauthorized
        default:
            if status == 401 { return .invalidCredentials }
            return .server(status, code)
        }
    }
}
public struct ITorahMCPEndpoint: Codable, Equatable, Hashable, Identifiable, Sendable {
    public let id: String
    public let slug: String
    public let url: String
    public let title: String
    public let description: String
    public let primary: Bool

    public init(id: String, slug: String, url: String, title: String, description: String, primary: Bool) {
        self.id = id
        self.slug = slug
        self.url = url
        self.title = title
        self.description = description
        self.primary = primary
    }
}

extension ITorahMCPEndpoint {
    private static let nativeServices = [
        ("hanlin", "mcp", "נבון"), ("maayanot", "maayanot", "מעיינות"),
        ("vreader", "asufot", "אסופות"), ("pinkha", "ktavim", "כתבים"),
        ("tachlit", "tachlit", "תכלית"), ("notebook", "machberet", "מחברת")
    ]

    /// Offline fallback is opt-in to the release's registered hosts. Never assume
    /// the presence of an app proves the deployment has enabled its OAuth issuer.
    public static func nativeFallback(registered: Set<String>) -> [Self] {
        nativeServices.compactMap { key, slug, title in
            guard registered.contains(key) || registered.contains(slug) else { return nil }
            return Self(id: key, slug: slug, url: "https://mcp.itorah.pp.ua/" + slug,
                        title: title, description: "", primary: true)
        }
    }

    static func accountCatalog(_ rows: [Self]) -> [Self] {
        var seen = Set<String>()
        return rows.compactMap { item in
            guard let (key, _, title) = nativeServices.first(where: {
                $0.0 == item.slug || $0.1 == item.slug
            }) else { return item }
            guard seen.insert(key).inserted else { return nil }
            return Self(id: item.id, slug: item.slug, url: item.url, title: title,
                        description: item.description, primary: item.primary)
        }
    }
}

extension ITorahMCPEndpoint {
    /// The visible name of one of our apps, by its current or earlier key.
    public static func productName(for key: String) -> String? {
        nativeServices.first { $0.0 != "hanlin" && ($0.0 == key || $0.1 == key) }?.2
    }
}

/// What the connection screen shows: everything together, each app, and the rest folded away.
public struct ITorahMCPConnectionGroups: Equatable, Sendable {
    public let together: ITorahMCPEndpoint?
    public let apps: [ITorahMCPEndpoint]
    public let more: [ITorahMCPEndpoint]

    private static let appOrder = [["maayanot"], ["asufot", "vreader"], ["ktavim", "pinkha"], ["tachlit"], ["machberet", "notebook"]]
    private static let moreOrder = ["smcp", "conduit", "push", "transit"]

    public init(_ endpoints: [ITorahMCPEndpoint]) {
        together = endpoints.first { $0.slug == "mcp" || $0.slug == "hanlin" }
        var apps = Self.appOrder.compactMap { keys in endpoints.first { keys.contains($0.slug) } }
        // Tachlit's older cloud address stands for it until the app's own one is active.
        if !apps.contains(where: { $0.slug == "tachlit" }), let cloud = endpoints.first(where: { $0.slug == "lorvex" }) {
            apps.append(cloud)
        }
        self.apps = apps
        let shown = Set((apps + [together].compactMap { $0 }).map(\.slug))
        let rest = endpoints.filter { !shown.contains($0.slug) }
        more = Self.moreOrder.compactMap { slug in rest.first { $0.slug == slug } }
            + rest.filter { !Self.moreOrder.contains($0.slug) }
    }
}

public struct ITorahAuthorizedClient: Codable, Equatable, Hashable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let service: String
    public let expires: Int?
    public let tokens: Int?

    public init(id: String, name: String, service: String, expires: Int? = nil, tokens: Int? = nil) {
        self.id = id
        self.name = name
        self.service = service
        self.expires = expires
        self.tokens = tokens
    }
}

struct ConnectionsAPIResponse: Decodable {
    let ok: Bool?
    let connections: [ITorahAuthorizedClient]?
    let endpoints: [ITorahMCPEndpoint]?
}


public struct ITorahDeviceRecord: Codable, Equatable, Hashable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let kind: String
    public let pushEnabled: Bool
    public let toolCount: Int
    public let lastSeen: Int?

    enum CodingKeys: String, CodingKey {
        case id, name, kind
        case pushEnabled = "push_enabled"
        case toolCount = "tool_count"
        case lastSeen = "last_seen"
    }
}

struct DevicesAPIResponse: Decodable {
    let ok: Bool?
    let devices: [ITorahDeviceRecord]?
    let pushLinked: Bool?
    let hasLocation: Bool?
    let toolCount: Int?

    enum CodingKeys: String, CodingKey {
        case ok, devices
        case pushLinked = "push_linked"
        case hasLocation = "has_location"
        case toolCount = "tool_count"
    }
}

struct ProfileUpdateResponse: Decodable {
    let ok: Bool?
    let account: ITorahAccount?
}
