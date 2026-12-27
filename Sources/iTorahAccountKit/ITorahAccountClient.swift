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

    // Transport and server diagnostics can echo credentials. Strip them before constructing a public error.
    private func safeDetail(_ detail: String?, body: [String: String]?, bearerToken: String?) -> String? {
        guard let detail else { return nil }
        let secrets = [bearerToken, body?["password"], body?["identity_token"], body?["push_key"],
                       body?["app_password"], body?["api_token"]]
        guard !secrets.compactMap({ $0 }).contains(where: { !$0.isEmpty && detail.contains($0) }) else { return nil }
        return detail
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
            let detail = safeDetail(error.localizedDescription, body: body, bearerToken: bearerToken)
            throw ITorahAuthError.network(detail ?? URLError(.unknown).localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else {
            throw ITorahAuthError.network("No HTTP response")
        }
        let decoded = try? JSONDecoder().decode(AuthAPIResponse.self, from: data)
        guard (200..<300).contains(http.statusCode) else {
            let code = safeDetail(decoded?.error, body: body, bearerToken: bearerToken)
            throw ITorahAuthError.fromServer(status: http.statusCode, code: code ?? "http_\(http.statusCode)")
        }
        guard let decoded, decoded.ok != false,
              decoded.account?.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty != true else {
            throw ITorahAuthError.server(http.statusCode, "invalid_json")
        }
        return decoded
    }

    func signInWithApple(
        identityToken: String,
        fullName: String?,
        email: String?,
        deviceName: String,
        pushKey: String?
    ) async throws -> ITorahAccountSession {
        var payload: [String: String] = [
            "identity_token": identityToken,
            "device_name": deviceName,
        ]
        if let fullName, !fullName.isEmpty { payload["full_name"] = fullName }
        if let email, !email.isEmpty { payload["email"] = email }
        if let pushKey, !pushKey.isEmpty { payload["push_key"] = pushKey }
        return try await authenticate(path: "/api/auth/apple", payload: payload)
    }

    func linkApple(
        bearerToken: String,
        identityToken: String,
        fullName: String?,
        email: String?,
        deviceName: String,
        pushKey: String?
    ) async throws -> ITorahAccountSession {
        var payload: [String: String] = [
            "identity_token": identityToken,
            "device_name": deviceName,
        ]
        if let fullName, !fullName.isEmpty { payload["full_name"] = fullName }
        if let email, !email.isEmpty { payload["email"] = email }
        if let pushKey, !pushKey.isEmpty { payload["push_key"] = pushKey }
        let data = try await send(path: "/api/auth/apple", method: "POST", body: payload, bearerToken: bearerToken)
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

    func fetchProviders(bearerToken: String?) async throws -> [ITorahExternalProvider] {
        let data = try await sendRaw(path: "/api/auth/providers", method: "GET", body: nil, bearerToken: bearerToken)
        let decoded = try JSONDecoder().decode(ProvidersListResponse.self, from: data)
        return decoded.providers ?? []
    }

    func startExternalProvider(
        provider: String,
        intent: String,
        redirectURI: String,
        bundle: String? = nil,
        bearerToken: String?
    ) async throws -> URL {
        var body = ["intent": intent, "redirect_uri": redirectURI]
        if let bundle, !bundle.isEmpty {
            body["bundle"] = bundle
        }
        let data = try await sendRaw(path: "/api/auth/providers/\(provider)/start", method: "POST", body: body, bearerToken: bearerToken)
        let decoded = try JSONDecoder().decode(ProviderStartResponse.self, from: data)
        guard let raw = decoded.authorizeURL, let url = URL(string: raw) else {
            let code = safeDetail(decoded.error, body: body, bearerToken: bearerToken)
            throw ITorahAuthError.server(503, code ?? "provider_not_configured")
        }
        return url
    }

    func updateDisplayName(_ name: String, bearerToken: String) async throws -> ITorahAccount {
        let data = try await sendRaw(path: "/api/auth/profile", method: "POST", body: ["display_name": name], bearerToken: bearerToken)
        let decoded = try JSONDecoder().decode(ProfileUpdateResponse.self, from: data)
        guard let acct = decoded.account else { throw ITorahAuthError.server(500, "invalid_payload") }
        return acct
    }

    func fetchDevices(bearerToken: String) async throws -> [ITorahDeviceRecord] {
        let data = try await sendRaw(path: "/api/auth/devices", method: "GET", body: nil, bearerToken: bearerToken)
        let decoded = try JSONDecoder().decode(DevicesAPIResponse.self, from: data)
        return decoded.devices ?? []
    }

    func revokeOtherSessions(bearerToken: String) async throws {
        _ = try await sendRaw(path: "/api/auth/sessions/revoke-others", method: "POST", body: [:], bearerToken: bearerToken)
    }

    func fetchConnections(bearerToken: String) async throws -> (connections: [ITorahAuthorizedClient], endpoints: [ITorahMCPEndpoint]) {
        let data = try await sendRaw(path: "/api/auth/connections", method: "GET", body: nil, bearerToken: bearerToken)
        let decoded = try JSONDecoder().decode(ConnectionsAPIResponse.self, from: data)
        return (decoded.connections ?? [], ITorahMCPEndpoint.accountCatalog(decoded.endpoints ?? []))
    }

    func revokeConnection(clientID: String, bearerToken: String) async throws {
        _ = try await sendRaw(path: "/api/auth/connections/revoke", method: "POST", body: ["client_id": clientID], bearerToken: bearerToken)
    }

    func connectProviderCredentials(
        provider: String,
        appleID: String? = nil,
        appPassword: String? = nil,
        apiToken: String? = nil,
        bundle: String? = nil,
        bearerToken: String
    ) async throws {
        var body: [String: String] = [:]
        if let appleID, !appleID.isEmpty { body["apple_id"] = appleID }
        if let appPassword, !appPassword.isEmpty { body["app_password"] = appPassword }
        if let apiToken, !apiToken.isEmpty { body["api_token"] = apiToken }
        if let bundle, !bundle.isEmpty { body["bundle"] = bundle }
        _ = try await sendRaw(
            path: "/api/auth/providers/\(provider)/credentials",
            method: "POST",
            body: body,
            bearerToken: bearerToken
        )
    }

    func disconnectProvider(provider: String, bearerToken: String) async throws {
        _ = try await sendRaw(path: "/api/auth/providers/\(provider)/disconnect", method: "POST", body: [:], bearerToken: bearerToken)
    }

    private func sendRaw(
        path: String,
        method: String,
        body: [String: String]?,
        bearerToken: String?
    ) async throws -> Data {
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
            let detail = safeDetail(error.localizedDescription, body: body, bearerToken: bearerToken)
            throw ITorahAuthError.network(detail ?? URLError(.unknown).localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else {
            throw ITorahAuthError.network("No HTTP response")
        }
        guard (200..<300).contains(http.statusCode) else {
            let errObj = try? JSONDecoder().decode(AuthAPIResponse.self, from: data)
            let code = safeDetail(errObj?.error, body: body, bearerToken: bearerToken)
            throw ITorahAuthError.fromServer(status: http.statusCode, code: code ?? "http_\(http.statusCode)")
        }
        return data
    }

}
