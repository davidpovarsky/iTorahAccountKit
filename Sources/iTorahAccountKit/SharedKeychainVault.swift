import Foundation
import Security

/// Persists multi-account iTorah sessions in the shared Keychain access group so signing in
/// once automatically authenticates all compatible iTorah apps on the device.
final class SharedKeychainVault: @unchecked Sendable {
    private struct Snapshot: Codable {
        var activeSubject: String?
        var sessions: [ITorahAccountSession]
    }

    private let service: String
    private let accessGroup: String?
    private let accountKey = "sessions-snapshot-v1"

    init(service: String, accessGroup: String?) {
        self.service = service
        self.accessGroup = accessGroup
    }

    private func baseQuery(includeGroup: Bool) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: accountKey,
        ]
        if includeGroup, let accessGroup, !accessGroup.isEmpty {
            query[kSecAttrAccessGroup as String] = accessGroup
        }
        return query
    }

    func load() throws -> (activeSubject: String?, sessions: [ITorahAccountSession]) {
        if let snap = try readSnapshot(includeGroup: true) {
            return (snap.activeSubject, snap.sessions)
        }
        if accessGroup != nil, let snap = try readSnapshot(includeGroup: false) {
            return (snap.activeSubject, snap.sessions)
        }
        return (nil, [])
    }

    private func readSnapshot(includeGroup: Bool) throws -> Snapshot? {
        var query = baseQuery(includeGroup: includeGroup)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        // Only absence permits a legacy lookup. Locked or corrupt data is not an empty vault.
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = item as? Data else { throw VaultError.unavailable }
        return try JSONDecoder().decode(Snapshot.self, from: data)
    }

    private enum VaultError: Error { case unavailable }

    func save(activeSubject: String?, sessions: [ITorahAccountSession]) throws {
        let snap = Snapshot(activeSubject: activeSubject, sessions: sessions)
        let data = try JSONEncoder().encode(snap)
        guard writeData(data) else { throw VaultError.unavailable }
    }

    private func writeData(_ data: Data) -> Bool {
        let query = baseQuery(includeGroup: true)
        var status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            var add = query
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            add[kSecValueData as String] = data
            status = SecItemAdd(add as CFDictionary, nil)
        }
        return status == errSecSuccess
    }
}
