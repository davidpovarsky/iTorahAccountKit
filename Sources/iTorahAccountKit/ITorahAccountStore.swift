import Foundation
#if canImport(UIKit)
import UIKit
#endif
#if canImport(UserNotifications)
import UserNotifications
#endif

@MainActor
public final class ITorahAccountStore: ObservableObject {
    public static let shared = ITorahAccountStore()

    @Published public private(set) var activeSession: ITorahAccountSession? {
        didSet {
            guard oldValue?.sessionToken != activeSession?.sessionToken else { return }
            devices = []
            providers = []
            authorizedClients = []
            mcpEndpoints = []
            deviceCount = 0
            toolCount = 0
        }
    }
    @Published public private(set) var savedSessions: [ITorahAccountSession] = []
    @Published public private(set) var isBusy = false
    @Published public private(set) var deviceCount = 0
    @Published public private(set) var toolCount = 0
    @Published public private(set) var providers: [ITorahExternalProvider] = []
    @Published public private(set) var mcpEndpoints: [ITorahMCPEndpoint] = []
    @Published public private(set) var authorizedClients: [ITorahAuthorizedClient] = []
    @Published public private(set) var devices: [ITorahDeviceRecord] = []

    public var activeAccount: ITorahAccount? { activeSession?.account }
    public var isSignedIn: Bool { activeSession != nil }
    public var configuration: ITorahAccountConfiguration

    private var client: ITorahAccountClient
    private var vault: SharedKeychainVault
    private var pushKeyProvider: (@MainActor () -> String?)?
    private var smcpTriggerHandler: (@Sendable () async throws -> Void)?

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

    /// Registers the host app's silent local notification trigger (e.g. `iTorahShortcutsKit`
    /// `iTorahHostBridge.submit` with `.silent` delivery) so tapping Sync/Run inside the app
    /// wakes `iTorah SMCP` in the background via its `WFNotificationTrigger` without opening
    /// Apple's Shortcuts app.
    public func setSMCPTriggerHandler(_ handler: @escaping @Sendable () async throws -> Void) {
        self.smcpTriggerHandler = handler
    }

    /// Fires a silent local notification trigger so `iTorah SMCP` runs automatically in the
    /// background via iOS notification automation without launching the Shortcuts app.
    public func triggerSMCPShortcutViaNotification() async throws {
        if let handler = smcpTriggerHandler {
            try await handler()
            return
        }
        #if canImport(UserNotifications)
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        if settings.authorizationStatus == .notDetermined {
            let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
            guard granted else {
                throw NSError(
                    domain: "ITorahSMCP",
                    code: 1,
                    userInfo: [NSLocalizedDescriptionKey: NSLocalizedString("Notification permission is required to trigger iTorah SMCP in the background.", comment: "")]
                )
            }
        } else if ![.authorized, .provisional, .ephemeral].contains(settings.authorizationStatus) {
            throw NSError(
                domain: "ITorahSMCP",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: NSLocalizedString("Enable notifications for iTorah Account in Settings to run iTorah SMCP automatically.", comment: "")]
            )
        }
        let content = UNMutableNotificationContent()
        content.title = "SMCP: Sync"
        content.body = "iTorah SMCP"
        content.interruptionLevel = .passive
        content.sound = nil
        content.userInfo = ["itorah_smcp_local_trigger": true]
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 0.25, repeats: false)
        let request = UNNotificationRequest(
            identifier: "com.itorah.smcp.local-trigger.\(UUID().uuidString)",
            content: content,
            trigger: trigger
        )
        try await center.add(request)
        #endif
    }

    public func reloadFromSharedKeychain() {
        let loaded = vault.load()
        savedSessions = uniqueAccountRows(loaded.sessions)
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
            guard activeSession?.sessionToken == current.sessionToken else { return }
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
            guard activeSession?.sessionToken == current.sessionToken else { return }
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
            guard activeSession?.sessionToken == current.sessionToken else { return }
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
            guard savedSessions.contains(where: { $0.account.subject == targetSubject && $0.sessionToken == token }) else { return }
        }
        removeSessionLocally(subject: targetSubject)
    }


    @discardableResult
    public func signInWithApple(
        identityToken: String,
        fullName: String? = nil,
        email: String? = nil,
        linkToActiveAccount: Bool = false
    ) async throws -> ITorahAccountSession {
        isBusy = true
        defer { isBusy = false }
        let pushKey = pushKeyProvider?()
        let session: ITorahAccountSession
        if linkToActiveAccount, let current = activeSession {
            session = try await client.linkApple(
                bearerToken: current.sessionToken,
                identityToken: identityToken,
                fullName: fullName,
                email: email,
                deviceName: currentDeviceName(),
                pushKey: pushKey
            )
        } else {
            session = try await client.signInWithApple(
                identityToken: identityToken,
                fullName: fullName,
                email: email,
                deviceName: currentDeviceName(),
                pushKey: pushKey
            )
        }
        upsertSession(session, activate: true)
        await refreshProviders()
        return session
    }

    public func refreshProviders() async {
        do {
            let token = activeSession?.sessionToken
            let list = try await client.fetchProviders(bearerToken: token)
            guard token == activeSession?.sessionToken else { return }
            providers = uniqueAccountRows(list)
        } catch {
            // Keep previous providers list on transient offline errors.
        }
    }

    public func requestProviderAuthorizeURL(
        provider: String,
        intent: String = "link",
        redirectURI: String = "itorahsettings://oauth/callback",
        bundle: String? = nil
    ) async throws -> URL {
        try await client.startExternalProvider(
            provider: provider,
            intent: intent,
            redirectURI: redirectURI,
            bundle: bundle,
            bearerToken: activeSession?.sessionToken
        )
    }

    @discardableResult
    public func completeExternalOAuthCallback(_ url: URL) async -> ITorahAccountSession? {
        guard let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else {
            return nil
        }
        let map = Dictionary(items.compactMap { item in item.value.map { (item.name, $0) } }, uniquingKeysWith: { _, latest in latest })
        if let token = map["session_token"], !token.isEmpty,
           let subject = map["subject"], !subject.isEmpty {
            let name = map["account"] ?? "iTorah Account"
            let uname = map["username"] ?? name
            let acct = ITorahAccount(subject: subject, username: uname, displayName: name, kind: "customer")
            let sess = ITorahAccountSession(account: acct, sessionToken: token, pushLinked: activeSession?.pushLinked ?? false)
            upsertSession(sess, activate: true)
            if let pk = pushKeyProvider?(), !pk.isEmpty {
                await linkPushKeyIfSignedIn(pk)
            }
            await refreshActiveProfile()
            await refreshProviders()
            return sess
        }
        await refreshProviders()
        return activeSession
    }

    public func updateDisplayName(_ name: String) async throws {
        guard let current = activeSession else { throw ITorahAuthError.unauthorized }
        let updatedAccount = try await client.updateDisplayName(name, bearerToken: current.sessionToken)
        guard activeSession?.sessionToken == current.sessionToken else { throw ITorahAuthError.unauthorized }
        let updated = ITorahAccountSession(
            account: updatedAccount,
            sessionToken: current.sessionToken,
            pushLinked: current.pushLinked,
            deviceID: current.deviceID,
            updatedAt: Date()
        )
        upsertSession(updated, activate: true)
    }

    public func refreshDevices() async {
        guard let token = activeSession?.sessionToken else {
            devices = []
            return
        }
        if let list = try? await client.fetchDevices(bearerToken: token) {
            guard token == activeSession?.sessionToken else { return }
            devices = uniqueAccountRows(list)
        }
    }

    public func revokeOtherSessions() async throws {
        guard let token = activeSession?.sessionToken else { throw ITorahAuthError.unauthorized }
        try await client.revokeOtherSessions(bearerToken: token)
    }

    public func refreshConnections() async {
        guard let token = activeSession?.sessionToken else {
            authorizedClients = []
            return
        }
        do {
            let res = try await client.fetchConnections(bearerToken: token)
            guard token == activeSession?.sessionToken else { return }
            authorizedClients = uniqueAccountRows(res.connections)
            if !res.endpoints.isEmpty {
                mcpEndpoints = uniqueAccountRows(res.endpoints)
            }
        } catch {
            // Keep cached values on transient network errors.
        }
    }

    public func revokeAuthorizedClient(_ clientID: String) async throws {
        guard let token = activeSession?.sessionToken else {
            throw ITorahAuthError.unauthorized
        }
        try await client.revokeConnection(clientID: clientID, bearerToken: token)
        await refreshConnections()
    }

    public func connectCredentialsProvider(
        _ providerID: String,
        appleID: String? = nil,
        appPassword: String? = nil,
        apiToken: String? = nil,
        bundle: String? = nil
    ) async throws {
        guard let token = activeSession?.sessionToken else {
            throw ITorahAuthError.unauthorized
        }
        try await client.connectProviderCredentials(
            provider: providerID,
            appleID: appleID,
            appPassword: appPassword,
            apiToken: apiToken,
            bundle: bundle,
            bearerToken: token
        )
        await refreshProviders()
    }

    public func disconnectProvider(_ providerID: String) async throws {
        guard let token = activeSession?.sessionToken else {
            throw ITorahAuthError.unauthorized
        }
        try await client.disconnectProvider(provider: providerID, bearerToken: token)
        await refreshProviders()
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

// Preserve server ordering and keep distinct identities even when names match.
func uniqueAccountRows<Row: Identifiable>(_ rows: [Row]) -> [Row] {
    var seen = Set<Row.ID>()
    return rows.filter { seen.insert($0.id).inserted }
}
