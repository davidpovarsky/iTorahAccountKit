import Foundation

struct AuthAPIResponse: Decodable {
    let ok: Bool?
    let sessionToken: String?
    let expiresIn: Int?
    let account: ITorahAccount?
    let pushLinked: Bool?
    let deviceID: String?
    let deviceCount: Int?
    let toolCount: Int?
    let error: String?

    enum CodingKeys: String, CodingKey {
        case ok
        case sessionToken = "session_token"
        case expiresIn = "expires_in"
        case account
        case pushLinked = "push_linked"
        case deviceID = "device_id"
        case deviceCount = "device_count"
        case toolCount = "tool_count"
        case error
    }
}

public final class ITorahAccountClient: @unchecked Sendable {
    public let configuration: ITorahAccountConfiguration
    private let session: URLSession

    public init(configuration: ITorahAccountConfiguration = .init(), session: URLSession = .shared) {
        self.configuration = configuration
        self.session = session
    }

    func authenticate(
        path: String,
        payload: [String: String]
    ) async throws -> ITorahAccountSession {
        let data = try await send(path: path, method: "POST", body: payload, bearerToken: nil)
        guard let account = data.account, let token = data.sessionToken, !token.isEmpty else {
            throw ITorahAuthError.server(500, "invalid_payload")
        }
        return ITorahAccountSession(
            account: account,
            sessionToken: token,
            pushLinked: data.pushLinked ?? false,
            deviceID: data.deviceID,
            updatedAt: Date()
        )
    }

    func fetchProfile(token: String) async throws -> AuthAPIResponse {
        try await send(path: "/api/auth/me", method: "GET", body: nil, bearerToken: token)
    }

    func linkPush(token: String, pushKey: String, deviceName: String?) async throws -> AuthAPIResponse {
        var payload = ["push_key": pushKey]
        if let deviceName, !deviceName.isEmpty {
            payload["device_name"] = deviceName
        }
        return try await send(path: "/api/auth/link-push", method: "POST", body: payload, bearerToken: token)
    }

    func logout(token: String) async {
        _ = try? await send(path: "/api/auth/logout", method: "POST", body: [:], bearerToken: token)
    }

    private func send(
        path: String,
        method: String,
        body: [String: String]?,
        bearerToken: String?
    ) async throws -> AuthAPIResponse {
        let base = configuration.baseURL.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: base + path) else {
            throw ITorahAuthError.network("Invalid URL")
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 20
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let bearerToken {
            request.setValue("Bearer \(bearerToken)", forHTTPHeaderField: "Authorization")
        }
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(body)
        }
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw ITorahAuthError.network(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else {
            throw ITorahAuthError.network("No HTTP response")
        }
        let decoded = try? JSONDecoder().decode(AuthAPIResponse.self, from: data)
        guard (200..<300).contains(http.statusCode) else {
            throw ITorahAuthError.fromServer(status: http.statusCode, code: decoded?.error ?? "http_\(http.statusCode)")
        }
        guard let decoded else {
            throw ITorahAuthError.server(http.statusCode, "invalid_json")
        }
        return decoded
    }
}
