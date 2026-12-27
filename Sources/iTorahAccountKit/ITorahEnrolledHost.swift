import CryptoKit
import Foundation
import Security

private final class EnrollmentTransport: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

enum EnrollmentError: Error { case unavailable }

enum EnrollmentProof {
    static func base64(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    // The issuer signs compact, ASCII-escaped JSON. Only the fixed protocol keys are sorted.
    static func message(_ path: String, _ body: [String: Any]) throws -> Data {
        let json = try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys, .withoutEscapingSlashes])
        var result = Data(("itorah-v1\n" + path + "\n").utf8)
        for unit in String(decoding: json, as: UTF8.self).utf16 {
            if unit < 127 { result.append(UInt8(unit)) }
            else { result.append(contentsOf: String(format: "\\u%04x", UInt32(unit)).utf8) }
        }
        return result
    }

    static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    @MainActor static func key(app: String, profile: String) throws -> Curve25519.Signing.PrivateKey {
        guard !profile.isEmpty, Bundle.main.bundleIdentifier == app else { throw EnrollmentError.unavailable }
        let marker = "itorah.installation.v1"
        let install = UserDefaults.standard.string(forKey: marker) ?? UUID().uuidString
        UserDefaults.standard.set(install, forKey: marker)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: app + ".native-host.v1",
            kSecAttrAccount as String: digest(Data((install + "/" + profile).utf8)),
            kSecAttrSynchronizable as String: false
        ]
        var item: CFTypeRef?
        var load = query
        load[kSecReturnData as String] = true
        let status = SecItemCopyMatching(load as CFDictionary, &item)
        if status == errSecSuccess, let data = item as? Data {
            return try Curve25519.Signing.PrivateKey(rawRepresentation: data)
        }
        guard status == errSecItemNotFound else { throw EnrollmentError.unavailable }
        let key = Curve25519.Signing.PrivateKey()
        var add = query
        add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        add[kSecValueData as String] = key.rawRepresentation
        guard SecItemAdd(add as CFDictionary, nil) == errSecSuccess else { throw EnrollmentError.unavailable }
        return key
    }
}

/// Bind to a live host only after the app's own account and access checks have passed.
@MainActor public final class ITorahEnrolledHost {
    public let deviceID: String
    private let service: String
    private let appID: String
    private let key: Curve25519.Signing.PrivateKey
    private let originalSession: String
    private let sessionToken: @MainActor () throws -> String
    private var binding: (namespace: [String: String], scene: UUID, generation: UUID)?
    private var epoch = UUID()
    private var lease: (session: String, token: String, until: Date)?

    public init(service: String, appID: String, profile: String,
                sessionToken: @escaping @MainActor () throws -> String) throws {
        let session = try sessionToken()
        guard !session.isEmpty, !profile.isEmpty else { throw EnrollmentError.unavailable }
        self.originalSession = session
        // An explicit new login gets a new key. Reopening a revoked scene in the same login never does.
        let scope = profile + "/" + EnrollmentProof.digest(Data(session.utf8))
        let key = try EnrollmentProof.key(app: appID, profile: scope)
        self.key = key
        self.deviceID = EnrollmentProof.digest(key.publicKey.rawRepresentation)
        self.service = service
        self.appID = appID
        self.sessionToken = sessionToken
    }

    public func bind(app: String, account: String, workspace: String, space: String, scene: UUID, generation: UUID) {
        invalidate()
        binding = (["app": app, "account": account, "workspace": workspace, "space": space], scene, generation)
    }

    public func invalidate() {
        epoch = UUID()
        binding = nil
        lease = nil
    }

    public func accessToken(for resource: URL) async throws -> String {
        guard resource.absoluteString == "https://mcp.itorah.pp.ua/mcp", let binding else {
            throw EnrollmentError.unavailable
        }
        let session = try sessionToken()
        guard session == originalSession else { throw EnrollmentError.unavailable }
        if let lease {
            guard lease.session == session else { throw EnrollmentError.unavailable }
            if lease.until > Date() { return lease.token }
        }
        let expected = epoch
        let stable: [String: Any] = ["service": service, "app_id": appID, "device_id": deviceID,
                                     "namespace": binding.namespace]
        let enrolled = try await signed("enrollments", stable, session, expected)
        guard (try JSONSerialization.jsonObject(with: enrolled) as? [String: Any])?["ok"] as? Bool == true else {
            throw EnrollmentError.unavailable
        }
        var body = stable
        body["scene_id"] = binding.scene.uuidString.lowercased()
        body["generation"] = binding.generation.uuidString.lowercased()
        let data = try await signed("native-host", body, session, expected)
        struct Grant: Decodable { let access_token: String; let expires_in: Int; let client_id: String }
        let grant = try JSONDecoder().decode(Grant.self, from: data)
        guard grant.expires_in > 0, !grant.access_token.isEmpty, !grant.client_id.isEmpty,
              grant.access_token.rangeOfCharacter(from: .controlCharacters) == nil else {
            throw EnrollmentError.unavailable
        }
        lease = (session, grant.access_token, Date().addingTimeInterval(Double(grant.expires_in - 30)))
        return grant.access_token
    }

    public func revoke() async throws {
        let active = try sessionToken()
        let original = lease?.session
        invalidate()
        guard active == original else { throw EnrollmentError.unavailable }
        _ = try await post("enrollments/revoke", ["device_id": deviceID], active, epoch)
    }

    private func signed(_ path: String, _ row: [String: Any], _ session: String, _ expected: UUID) async throws -> Data {
        let reply = try await post("enrollments/challenge", [:], session, expected)
        struct Challenge: Decodable { let nonce: String }
        let challenge = try JSONDecoder().decode(Challenge.self, from: reply)
        let nonce = challenge.nonce
        guard !nonce.isEmpty else { throw EnrollmentError.unavailable }
        var body = row
        body["nonce"] = nonce
        body["public_key"] = EnrollmentProof.base64(key.publicKey.rawRepresentation)
        let message = try EnrollmentProof.message("/api/auth/" + path, body)
        body["signature"] = EnrollmentProof.base64(try key.signature(for: message))
        return try await post(path, body, session, expected)
    }

    private func post(_ path: String, _ body: [String: Any], _ session: String, _ expected: UUID) async throws -> Data {
        try Task.checkCancellation()
        guard epoch == expected, !session.isEmpty, try sessionToken() == session,
              session.rangeOfCharacter(from: .controlCharacters) == nil,
              let url = URL(string: "https://mcp.itorah.pp.ua/api/auth/" + path) else {
            throw EnrollmentError.unavailable
        }
        var request = URLRequest(url: url, timeoutInterval: 12)
        request.httpMethod = "POST"
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        request.setValue("Bearer " + session, forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.urlCache = nil
        let transport = URLSession(configuration: config, delegate: EnrollmentTransport(), delegateQueue: nil)
        defer { transport.invalidateAndCancel() }
        let (data, response) = try await transport.data(for: request)
        try Task.checkCancellation()
        guard epoch == expected, try sessionToken() == session,
              let http = response as? HTTPURLResponse, http.url == url, http.statusCode == 200,
              http.mimeType == "application/json", data.count <= 32768 else { throw EnrollmentError.unavailable }
        return data
    }
}
