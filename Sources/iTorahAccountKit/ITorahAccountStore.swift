import Foundation
import Combine
#if canImport(UIKit)
import UIKit
#endif
#if canImport(UserNotifications)
import UserNotifications
#endif

protocol AccountSessionVault {
    func load() throws -> (activeSubject: String?, sessions: [ITorahAccountSession])
    func save(activeSubject: String?, sessions: [ITorahAccountSession]) throws
}

extension SharedKeychainVault: AccountSessionVault {}

@MainActor
public final class ITorahAccountStore: ObservableObject {
    public static let shared = ITorahAccountStore()

    @Published public private(set) var activeSession: ITorahAccountSession? {
        didSet {
            guard oldValue?.sessionToken != activeSession?.sessionToken ||
                    oldValue?.account.subject != activeSession?.account.subject else { return }
            invalidateRequests()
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
    private var vault: AccountSessionVault
    private var pendingRemovals = Set<String>()

    // A -> B -> A must invalidate old work even if the original token is still valid.
    private var selectionID = UUID()
    private var revocations: [String: Task<Void, Error>] = [:]
    private var connectionsRevision = UUID()
    private var profileRequestID = UUID()
    private var authenticationID = UUID()
    private var providerRequestID = UUID()
    private var authenticatingProvider: String?
    private var pendingOAuth: (redirect: URL, linkedSubject: String?)?

    private func invalidateRequests() {
        selectionID = UUID()
        revocations.removeAll()
        profileRequestID = UUID()
        authenticationID = UUID()
        authenticatingProvider = nil
        pendingOAuth = nil
    }

    private func beginAuthentication(provider: String? = nil) -> UUID {
        authenticatingProvider = provider
        authenticationID = UUID()
        pendingOAuth = nil
        return authenticationID
    }

    private func accept(_ session: ITorahAccountSession, requestID: UUID, linkedSubject: String? = nil) throws {
        guard requestID == authenticationID, !Task.isCancelled, try selectionStillStored(),
              linkedSubject == nil || linkedSubject == session.account.subject else {
            throw ITorahAuthError.unauthorized
        }
        profileRequestID = UUID()
        try upsertSession(session)
    }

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

    init(client: ITorahAccountClient, vault: AccountSessionVault) {
        self.configuration = client.configuration
        self.client = client
        self.vault = vault
        reloadFromSharedKeychain()
    }

    public func configure(
        _ configuration: ITorahAccountConfiguration,
        pushKeyProvider: (@MainActor () -> String?)? = nil
    ) {
        if self.configuration.keychainService != configuration.keychainService ||
            self.configuration.keychainAccessGroup != configuration.keychainAccessGroup {
            pendingRemovals.removeAll()
        }
        self.configuration = configuration
        self.client = ITorahAccountClient(configuration: configuration)
        self.vault = SharedKeychainVault(
            service: configuration.keychainService,
            accessGroup: configuration.keychainAccessGroup
        )
        invalidateRequests()
        self.pushKeyProvider = pushKeyProvider
        if !readSharedSessions() {
            savedSessions = []
            activeSession = nil
        }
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
        var allowedStatuses: [UNAuthorizationStatus] = [.authorized, .provisional]
        #if os(iOS)
        allowedStatuses.append(.ephemeral)
        #endif
        if settings.authorizationStatus == .notDetermined {
            let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
            guard granted else {
                throw NSError(
                    domain: "ITorahSMCP",
                    code: 1,
                    userInfo: [NSLocalizedDescriptionKey: NSLocalizedString("Notification permission is required to trigger iTorah SMCP in the background.", comment: "")]
                )
            }
        } else if !allowedStatuses.contains(settings.authorizationStatus) {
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

    public var otherSessions: [ITorahAccountSession] {
        guard let activeSession else { return [] }
        return savedSessions.filter {
            $0.account.subject != activeSession.account.subject &&
            $0.sessionToken != activeSession.sessionToken
        }
    }

    /// Presentation only. Do not use a label match to link identities, transfer
    /// credentials, revoke sessions, or rewrite the shared Keychain snapshot.
    public var visibleOtherSessions: [ITorahAccountSession] {
        guard let active = activeAccount else { return [] }
        func label(_ value: String) -> String {
            value.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping
        }
        let username = label(active.username).lowercased()
        let name = label(active.displayName)
        guard !username.isEmpty, !name.isEmpty else { return otherSessions }
        return otherSessions.filter {
            label($0.account.username).lowercased() != username || label($0.account.displayName) != name
        }
    }

    // Another app may have switched accounts or replaced the token during a network hop.
    private func selectionStillStored() throws -> Bool {
        let selection = selectionID
        guard readSharedSessions() else { throw CocoaError(.fileReadNoPermission) }
        return selection == selectionID
    }

    public func reloadFromSharedKeychain() {
        _ = readSharedSessions()
    }

    private func readSharedSessions() -> Bool {
        guard let loaded = try? vault.load() else { return false }
        var rows = loaded.sessions
        if !pendingRemovals.isEmpty {
            rows.removeAll { pendingRemovals.contains($0.sessionToken) }
            if rows.count == loaded.sessions.count {
                pendingRemovals.removeAll()
            } else {
                let subject = rows.first { $0.account.subject == loaded.activeSubject } ?? rows.first
                try? persist(subject?.account.subject, rows)
            }
        }
        let valid = rows.filter { !$0.sessionToken.isEmpty && !$0.account.subject.isEmpty }
        let selected = valid.first { $0.account.subject == loaded.activeSubject } ?? valid.first
        // Keep the selected legacy row, even when an alias with the same token came first.
        // Projection only: loading does not rewrite the v1 snapshot.
        var subjects = Set<String>()
        var tokens = Set<String>()
        savedSessions = valid.filter { row in
            if let selected, row.account.subject != selected.account.subject,
               row.sessionToken == selected.sessionToken { return false }
            guard !subjects.contains(row.account.subject), !tokens.contains(row.sessionToken) else { return false }
            subjects.insert(row.account.subject)
            tokens.insert(row.sessionToken)
            return true
        }
        activeSession = selected
        return true
    }

    private func persist(_ subject: String?, _ rows: [ITorahAccountSession]) throws {
        try vault.save(activeSubject: subject, sessions: rows)
        pendingRemovals.removeAll()
    }

    @discardableResult
    public func signIn(username: String, password: String) async throws -> ITorahAccountSession {
        let trimmed = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 3 else { throw ITorahAuthError.invalidUsername }
        guard password.count >= 8 else { throw ITorahAuthError.weakPassword }

        let requestID = beginAuthentication()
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
        try accept(session, requestID: requestID)
        return session
    }

    @discardableResult
    public func signUp(username: String, password: String) async throws -> ITorahAccountSession {
        let trimmed = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 3 else { throw ITorahAuthError.invalidUsername }
        guard password.count >= 8 else { throw ITorahAuthError.weakPassword }

        let requestID = beginAuthentication()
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
        try accept(session, requestID: requestID)
        return session
    }

    @discardableResult
    public func signInAsOwner(password: String) async throws -> ITorahAccountSession {
        guard !password.isEmpty else { throw ITorahAuthError.invalidCredentials }
        let requestID = beginAuthentication()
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
        try accept(session, requestID: requestID)
        return session
    }

    public func refreshActiveProfile() async {
        guard let current = activeSession else { return }
        let requestID = UUID()
        profileRequestID = requestID
        do {
            let profile = try await client.fetchProfile(token: current.sessionToken)
            guard requestID == profileRequestID, !Task.isCancelled, try selectionStillStored() else { return }
            guard var updated = activeSession else { return }
            if let account = profile.account {
                let sameAccount = account.subject == current.account.subject
                updated = ITorahAccountSession(
                    account: account,
                    sessionToken: current.sessionToken,
                    pushLinked: profile.pushLinked ?? (sameAccount && updated.pushLinked),
                    deviceID: profile.deviceID ?? (sameAccount ? updated.deviceID : nil),
                    updatedAt: Date()
                )
            }
            try upsertSession(updated)
            deviceCount = profile.deviceCount ?? deviceCount
            toolCount = profile.toolCount ?? toolCount
        } catch ITorahAuthError.unauthorized, ITorahAuthError.invalidCredentials {
            guard requestID == profileRequestID, !Task.isCancelled else { return }
            let readable = readSharedSessions()
            removeSessionLocally(token: current.sessionToken, readable: readable)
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
            let selection = selectionID
            let res = try await client.linkPush(token: current.sessionToken, pushKey: pushKey, deviceName: currentDeviceName())
            guard selection == selectionID, try selectionStillStored(), var updated = activeSession else { return }
            updated.pushLinked = res.pushLinked ?? true
            if let dev = res.deviceID { updated.deviceID = dev }
            updated.updatedAt = Date()
            try upsertSession(updated)
        } catch {
            // Will retry on next refresh/foreground.
        }
    }

    public func switchAccount(to subject: String) {
        guard let token = savedSessions.first(where: { $0.account.subject == subject })?.sessionToken else { return }
        guard readSharedSessions(), let match = savedSessions.first(where: { $0.account.subject == subject && $0.sessionToken == token }) else { return }
        do { try persist(subject, savedSessions) } catch { return }
        activeSession = match
        let selection = selectionID
        Task {
            guard selection == selectionID else { return }
            await refreshActiveProfile()
        }
    }

    public func signOut(subject: String? = nil) async {
        let targetSubject = subject ?? activeSession?.account.subject
        guard let targetSubject,
              let token = savedSessions.first(where: { $0.account.subject == targetSubject })?.sessionToken else { return }
        let readable = readSharedSessions()
        removeSessionLocally(token: token, readable: readable)
        await client.logout(token: token)
    }


    @discardableResult
    public func signInWithApple(
        identityToken: String,
        fullName: String? = nil,
        email: String? = nil,
        linkToActiveAccount: Bool = false
    ) async throws -> ITorahAccountSession {
        let requestID = beginAuthentication(provider: "apple")
        isBusy = true
        defer { isBusy = false }
        let pushKey = pushKeyProvider?()
        let session: ITorahAccountSession
        let linkedSubject = linkToActiveAccount ? activeAccount?.subject : nil
        if linkToActiveAccount {
            guard let current = activeSession else { throw ITorahAuthError.unauthorized }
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
        try accept(session, requestID: requestID, linkedSubject: linkedSubject)
        let selection = selectionID
        await refreshProviders()
        guard selection == selectionID else { throw ITorahAuthError.unauthorized }
        return session
    }

    public func refreshProviders() async {
        do {
            let selection = selectionID
            let requestID = UUID()
            providerRequestID = requestID
            let list = try await client.fetchProviders(bearerToken: activeSession?.sessionToken)
            guard selection == selectionID, requestID == providerRequestID else { return }
            if activeSession != nil, try !selectionStillStored() { return }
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
        let linking = intent == "link"
        guard let redirect = URL(string: redirectURI), let scheme = redirect.scheme, !scheme.isEmpty,
              !linking || activeSession != nil else { throw ITorahAuthError.unauthorized }
        let requestID = beginAuthentication(provider: provider)
        let url = try await client.startExternalProvider(
            provider: provider,
            intent: intent,
            redirectURI: redirectURI,
            bundle: bundle,
            bearerToken: linking ? activeSession?.sessionToken : nil
        )
        guard requestID == authenticationID, !Task.isCancelled else { throw ITorahAuthError.unauthorized }
        if linking, try !selectionStillStored() { throw ITorahAuthError.unauthorized }
        pendingOAuth = (redirect, linking ? activeAccount?.subject : nil)
        return url
    }

    @discardableResult
    public func completeExternalOAuthCallback(_ url: URL) async -> ITorahAccountSession? {
        guard let pending = pendingOAuth,
              url.scheme == pending.redirect.scheme, url.host == pending.redirect.host,
              url.port == pending.redirect.port, url.path == pending.redirect.path,
              url.user == nil, url.password == nil else { return nil }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        // A stale redirect must not consume the current attempt. The broker may use a separate provider state.
        let expected = URLComponents(url: pending.redirect, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let states = expected.filter { $0.name == "state" }
        if !states.isEmpty {
            guard states.count == 1, let state = states[0].value, !state.isEmpty,
                  items.filter({ $0.name == "state" }) == states else { return nil }
        }
        pendingOAuth = nil
        guard !items.contains(where: { $0.name == "error" }) else { return nil }
        let tokens = items.filter { $0.name == "session_token" }
        let requestID = authenticationID
        if tokens.isEmpty, pending.linkedSubject != nil {
            // A link-only callback does not replace the original login.
            await refreshProviders()
            // A failed provider refresh can leave the old selection cached.
            guard requestID == authenticationID, (try? selectionStillStored()) == true else { return nil }
            return activeSession
        }
        // Never persist a callback subject or copy a different account's device state.
        // Use the profile authenticated by this token, even when the callback names an alias.
        guard tokens.count == 1, let token = tokens[0].value, !token.isEmpty,
              let profile = try? await client.fetchProfile(token: token),
              let account = profile.account else { return nil }
        let session = ITorahAccountSession(account: account, sessionToken: token,
                                           pushLinked: profile.pushLinked ?? false, deviceID: profile.deviceID)
        do {
            try accept(session, requestID: requestID, linkedSubject: pending.linkedSubject)
        } catch {
            return nil
        }
        let selection = selectionID
        if let key = pushKeyProvider?(), !key.isEmpty {
            await linkPushKeyIfSignedIn(key)
        }
        guard selection == selectionID else { return nil }
        await refreshProviders()
        return selection == selectionID ? activeSession : nil
    }

    public func updateDisplayName(_ name: String) async throws {
        guard let current = activeSession else { throw ITorahAuthError.unauthorized }
        let selection = selectionID
        let updatedAccount = try await client.updateDisplayName(name, bearerToken: current.sessionToken)
        guard selection == selectionID, try selectionStillStored(), updatedAccount.subject == current.account.subject else {
            throw ITorahAuthError.unauthorized
        }
        profileRequestID = UUID()
        let updated = ITorahAccountSession(
            account: updatedAccount,
            sessionToken: current.sessionToken,
            pushLinked: activeSession?.pushLinked ?? false,
            deviceID: activeSession?.deviceID,
            updatedAt: Date()
        )
        try upsertSession(updated)
    }

    public func refreshDevices() async {
        guard let token = activeSession?.sessionToken else {
            devices = []
            return
        }
        let selection = selectionID
        if let list = try? await client.fetchDevices(bearerToken: token) {
            guard selection == selectionID, (try? selectionStillStored()) == true else { return }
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
            let selection = selectionID
            let revision = connectionsRevision
            let res = try await client.fetchConnections(bearerToken: token)
            guard selection == selectionID, revision == connectionsRevision, try selectionStillStored() else { return }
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
        if let pending = revocations[clientID] {
            return try await pending.value
        }
        let selection = selectionID
        let task = Task { [client] in
            guard selection == selectionID else { throw ITorahAuthError.unauthorized }
            defer {
                if selection == selectionID { revocations[clientID] = nil }
            }
            try await client.revokeConnection(clientID: clientID, bearerToken: token)
            guard selection == selectionID else { return }
            // A pre-revoke list can arrive after the server confirms removal.
            connectionsRevision = UUID()
            authorizedClients.removeAll { $0.id == clientID }
            await refreshConnections()
        }
        revocations[clientID] = task
        try await task.value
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
        let selection = selectionID
        try await client.disconnectProvider(provider: providerID, bearerToken: token)
        guard selection == selectionID else { return }
        if authenticatingProvider == providerID {
            _ = beginAuthentication()
        }
        await refreshProviders()
    }

    private func upsertSession(_ session: ITorahAccountSession) throws {
        // A verified profile can correct a legacy OAuth callback subject for this exact token.
        // Matching email, display name or provider metadata never establishes a binding.
        let rows = [session] + savedSessions.filter {
            $0.account.subject != session.account.subject && $0.sessionToken != session.sessionToken
        }
        try persist(session.account.subject, rows)
        savedSessions = rows
        activeSession = session
    }

    private func removeSessionLocally(token: String, readable: Bool) {
        // Another app may have corrected the subject or replaced the login during a request.
        guard savedSessions.contains(where: { $0.sessionToken == token }) else { return }
        pendingRemovals.insert(token)
        savedSessions.removeAll { $0.sessionToken == token }
        if activeSession?.sessionToken == token {
            activeSession = savedSessions.first
        }
        if readable { try? persist(activeSession?.account.subject, savedSessions) }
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
