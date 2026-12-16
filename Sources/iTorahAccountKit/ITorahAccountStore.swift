import Foundation
#if canImport(UIKit)
import UIKit
#endif

@MainActor
public final class ITorahAccountStore: ObservableObject {
    public static let shared = ITorahAccountStore()

    @Published public private(set) var activeSession: ITorahAccountSession?
    @Published public private(set) var savedSessions: [ITorahAccountSession] = []
    @Published public private(set) var isBusy = false
    @Published public private(set) var deviceCount = 0
    @Published public private(set) var toolCount = 0

    public var activeAccount: ITorahAccount? { activeSession?.account }
    public var isSignedIn: Bool { activeSession != nil }
    public var configuration: ITorahAccountConfiguration

    private var client: ITorahAccountClient
    private var vault: SharedKeychainVault
    private var pushKeyProvider: (@MainActor () -> String?)?

    public init(configuration: ITorahAccountConfiguration = .init()) {
        self.configuration = configuration
        self.client = ITorahAccountClient(configuration: configuration)
        self.vault = SharedKeychainVault(
            service: configuration.keychainService,
            accessGroup: configuration.keychainAccessGroup
        )
        reloadFromSharedKeychain()
    }

    public func configure(
        _ configuration: ITorahAccountConfiguration,
        pushKeyProvider: (@MainActor () -> String?)? = nil
    ) {
        self.configuration = configuration
        self.client = ITorahAccountClient(configuration: configuration)
        self.vault = SharedKeychainVault(
            service: configuration.keychainService,
            accessGroup: configuration.keychainAccessGroup
        )
        self.pushKeyProvider = pushKeyProvider
        reloadFromSharedKeychain()
    }

    public func setPushKeyProvider(_ provider: @escaping @MainActor () -> String?) {
        self.pushKeyProvider = provider
    }

    public func reloadFromSharedKeychain() {
        let loaded = vault.load()
        savedSessions = loaded.sessions
        if let activeID = loaded.activeSubject,
           let match = loaded.sessions.first(where: { $0.account.subject == activeID }) {
            activeSession = match
        } else {
            activeSession = loaded.sessions.first
        }
    }

    @discardableResult
    public func signIn(username: String, password: String) async throws -> ITorahAccountSession {
        let trimmed = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 3 else { throw ITorahAuthError.invalidUsername }
        guard password.count >= 8 else { throw ITorahAuthError.weakPassword }

        isBusy = true
        defer { isBusy = false }
        var payload = [
            "username": trimmed,
            "password": password,
            "device_name": currentDeviceName(),
        ]
        if let pushKey = pushKeyProvider?(), !pushKey.isEmpty {
            payload["push_key"] = pushKey
        }
        let session = try await client.authenticate(path: "/api/auth/login", payload: payload)
        upsertSession(session, activate: true)
        return session
    }

    @discardableResult
    public func signUp(username: String, password: String) async throws -> ITorahAccountSession {
        let trimmed = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 3 else { throw ITorahAuthError.invalidUsername }
        guard password.count >= 8 else { throw ITorahAuthError.weakPassword }

        isBusy = true
        defer { isBusy = false }
        var payload = [
            "username": trimmed,
            "password": password,
            "device_name": currentDeviceName(),
        ]
        if let pushKey = pushKeyProvider?(), !pushKey.isEmpty {
            payload["push_key"] = pushKey
        }
        let session = try await client.authenticate(path: "/api/auth/signup", payload: payload)
        upsertSession(session, activate: true)
        return session
    }

    @discardableResult
    public func signInAsOwner(password: String) async throws -> ITorahAccountSession {
        guard !password.isEmpty else { throw ITorahAuthError.invalidCredentials }
        isBusy = true
        defer { isBusy = false }
        var payload = [
            "account_type": "owner",
            "password": password,
            "device_name": currentDeviceName(),
        ]
        if let pushKey = pushKeyProvider?(), !pushKey.isEmpty {
            payload["push_key"] = pushKey
        }
        let session = try await client.authenticate(path: "/api/auth/login", payload: payload)
        upsertSession(session, activate: true)
        return session
    }

    public func refreshActiveProfile() async {
        guard let current = activeSession else { return }
        do {
            let profile = try await client.fetchProfile(token: current.sessionToken)
            var updated = current
            if let account = profile.account {
                updated = ITorahAccountSession(
                    account: account,
                    sessionToken: current.sessionToken,
                    pushLinked: profile.pushLinked ?? current.pushLinked,
                    deviceID: current.deviceID,
                    updatedAt: Date()
                )
            }
            deviceCount = profile.deviceCount ?? deviceCount
            toolCount = profile.toolCount ?? toolCount
            upsertSession(updated, activate: true)
        } catch ITorahAuthError.unauthorized, ITorahAuthError.invalidCredentials {
            removeSessionLocally(subject: current.account.subject)
        } catch {
            // Keep cached session on transient offline errors.
        }
    }

    public func linkPushKeyIfSignedIn(_ pushKey: String) async {
        guard let current = activeSession,
              pushKey.range(of: "^[a-f0-9]{64}$", options: .regularExpression) != nil else {
            return
        }
        do {
            let res = try await client.linkPush(token: current.sessionToken, pushKey: pushKey, deviceName: currentDeviceName())
            var updated = current
            updated.pushLinked = res.pushLinked ?? true
            if let dev = res.deviceID { updated.deviceID = dev }
            updated.updatedAt = Date()
            upsertSession(updated, activate: true)
        } catch {
            // Will retry on next refresh/foreground.
        }
    }

    public func switchAccount(to subject: String) {
        guard let match = savedSessions.first(where: { $0.account.subject == subject }) else { return }
        activeSession = match
        vault.save(activeSubject: match.account.subject, sessions: savedSessions)
        Task { await refreshActiveProfile() }
    }

    public func signOut(subject: String? = nil) async {
        let targetSubject = subject ?? activeSession?.account.subject
        guard let targetSubject else { return }
        if let token = savedSessions.first(where: { $0.account.subject == targetSubject })?.sessionToken {
            await client.logout(token: token)
        }
        removeSessionLocally(subject: targetSubject)
    }

    private func upsertSession(_ session: ITorahAccountSession, activate: Bool) {
        savedSessions.removeAll { $0.account.subject == session.account.subject }
        savedSessions.insert(session, at: 0)
        if activate {
            activeSession = session
        }
        vault.save(activeSubject: activeSession?.account.subject, sessions: savedSessions)
    }

    private func removeSessionLocally(subject: String) {
        savedSessions.removeAll { $0.account.subject == subject }
        if activeSession?.account.subject == subject {
            activeSession = savedSessions.first
        }
        vault.save(activeSubject: activeSession?.account.subject, sessions: savedSessions)
    }

    private func currentDeviceName() -> String {
        #if canImport(UIKit)
        return UIDevice.current.name
        #else
        return "iTorah Device"
        #endif
    }
}
