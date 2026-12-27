import XCTest
@testable import iTorahAccountKit

private final class TestVault: AccountSessionVault {
    var subject: String?
    var rows: [ITorahAccountSession] = []
    var writes = 0
    var readBlocked = false
    var writeBlocked = false

    func load() throws -> (activeSubject: String?, sessions: [ITorahAccountSession]) {
        if readBlocked { throw CocoaError(.fileReadNoPermission) }
        return (subject, rows)
    }
    func save(activeSubject: String?, sessions: [ITorahAccountSession]) throws {
        if writeBlocked { throw CocoaError(.fileWriteNoPermission) }
        subject = activeSubject
        rows = sessions
        writes += 1
    }
}

// Route every request through fixtures, including background refreshes after a switch.
private final class ProfileProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        let url = request.url!
        let bearer = request.value(forHTTPHeaderField: "Authorization")
        let account = bearer == "Bearer b" ? "B" : "A"
        let payload: String
        switch url.path {
        case "/api/auth/me":
            if bearer == "Bearer offline" {
                client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
                return
            }
            payload = #"{"ok":true,"account":{"subject":"\#(account)","username":"same","display_name":"Same","kind":"customer"}}"#
        case "/api/auth/login", "/api/auth/apple":
            payload = #"{"ok":true,"session_token":"a","account":{"subject":"A","username":"same","display_name":"Same","kind":"customer"}}"#
        case "/api/auth/providers":
            payload = #"{"providers":[]}"#
        case "/api/auth/logout":
            payload = #"{"ok":true}"#
        default:
            payload = #"{"authorize_url":"https://example.invalid/start"}"#
        }
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(payload.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

@MainActor
final class AccountBindingTests: XCTestCase {
    private func row(_ subject: String, _ token: String) -> ITorahAccountSession {
        .init(account: .init(subject: subject, username: "same", displayName: "Same"), sessionToken: token)
    }

    private func store(_ vault: TestVault) -> ITorahAccountStore {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [ProfileProtocol.self]
        let client = ITorahAccountClient(
            configuration: .init(baseURL: URL(string: "https://example.invalid")!),
            session: URLSession(configuration: config)
        )
        return ITorahAccountStore(client: client, vault: vault)
    }

    private func callback(_ token: String) -> URL {
        URL(string: "itorahsettings://oauth/callback?subject=alias&session_token=\(token)")!
    }

    func testSwitcherExcludesRepeatedActiveLabelWithoutMergingOrDeletingSessions() {
        let vault = TestVault()
        let a = row("A", "a")
        let b = row("B", "b")
        vault.rows = [a, b]
        vault.subject = "A"
        let sut = store(vault)
        XCTAssertTrue(sut.visibleOtherSessions.isEmpty)
        XCTAssertEqual(sut.otherSessions.map(\.id), ["B"])
        XCTAssertEqual(vault.writes, 0)
        let c = ITorahAccountSession(account: .init(subject: "C", username: "different", displayName: "Same"), sessionToken: "c")
        let d = ITorahAccountSession(account: .init(subject: "D", username: "same", displayName: "Different"), sessionToken: "d")
        vault.rows = [a, b, c, d]
        sut.reloadFromSharedKeychain()
        XCTAssertEqual(Set(sut.visibleOtherSessions.map(\.id)), ["C", "D"])
        sut.switchAccount(to: "C")
        XCTAssertEqual(sut.activeAccount?.subject, "C")
        XCTAssertEqual(sut.savedSessions.count, 4)
    }

    func testLegacyProjectionPreservesSelectedRowAndDistinctNamesakes() async {
        let vault = TestVault()
        vault.rows = [row("legacy", "a"), row("A", "a"), row("B", "b"), row("B", "older")]
        vault.subject = "A"
        let sut = store(vault)
        XCTAssertEqual(sut.activeAccount?.subject, "A")
        XCTAssertEqual(sut.otherSessions.map(\.id), ["B"])
        XCTAssertEqual(vault.writes, 0)
        sut.switchAccount(to: "B")
        let restarted = store(vault)
        XCTAssertEqual(restarted.activeAccount?.subject, "B")
        XCTAssertEqual(restarted.otherSessions.map(\.id), ["A"])
        await restarted.signOut()
        XCTAssertEqual(store(vault).activeAccount?.subject, "A")
        XCTAssertTrue(restarted.otherSessions.isEmpty)
    }

    func testAuthenticatedProfileCorrectsLegacySubjectOnceAndSurvivesRestart() async {
        let vault = TestVault()
        var alias = row("alias", "a")
        alias.deviceID = "legacy-device"
        alias.pushLinked = true
        vault.rows = [alias, row("B", "b")]
        vault.subject = "alias"
        let sut = store(vault)
        await sut.refreshActiveProfile()
        XCTAssertEqual(sut.activeAccount?.subject, "A")
        XCTAssertNil(sut.activeSession?.deviceID)
        XCTAssertEqual(sut.activeSession?.pushLinked, false)
        XCTAssertEqual(store(vault).savedSessions.map(\.id), ["A", "B"])
    }

    func testLoginAndLinkedMethodsShowOneAccount() async throws {
        let sut = store(TestVault())
        _ = try await sut.signIn(username: "same", password: "fixture-password")
        _ = try await sut.signInWithApple(identityToken: "fixture", linkToActiveAccount: true)
        for provider in ["google", "github"] {
            _ = try await sut.requestProviderAuthorizeURL(provider: provider, intent: "link")
            let result = await sut.completeExternalOAuthCallback(callback(provider))
            XCTAssertEqual(result?.id, "A")
            XCTAssertEqual(sut.savedSessions.map(\.id), ["A"])
            XCTAssertTrue(sut.otherSessions.isEmpty)
        }
    }

    func testOAuthVerifiesProfileBeforeSavingAndDoesNotCopyPushLink() async throws {
        let vault = TestVault()
        var current = row("B", "b")
        current.pushLinked = true
        vault.rows = [current]
        let sut = store(vault)
        _ = try await sut.requestProviderAuthorizeURL(provider: "google", intent: "login")
        let profile = await sut.completeExternalOAuthCallback(callback("a"))
        XCTAssertEqual(profile?.id, "A")
        XCTAssertEqual(profile?.pushLinked, false)
        XCTAssertEqual(sut.otherSessions, [current])
        XCTAssertEqual(vault.rows.map(\.id), ["A", "B"])
    }

    func testUnsolicitedOfflineAndMismatchedLinksCannotReplaceActive() async throws {
        let vault = TestVault()
        vault.rows = [row("B", "b")]
        let sut = store(vault)
        let unsolicited = await sut.completeExternalOAuthCallback(callback("a"))
        XCTAssertNil(unsolicited)
        for token in ["offline", "a"] {
            _ = try await sut.requestProviderAuthorizeURL(provider: "github", intent: "link")
            let result = await sut.completeExternalOAuthCallback(callback(token))
            XCTAssertNil(result)
        }
        do {
            _ = try await sut.signInWithApple(identityToken: "fixture", linkToActiveAccount: true)
            XCTFail("An authenticated link may not switch accounts")
        } catch ITorahAuthError.unauthorized {}
        XCTAssertEqual(sut.activeAccount?.subject, "B")
        XCTAssertEqual(vault.writes, 0)
    }

    func testLinkRequiresCurrentAccountAndLogoutInvalidatesLogin() async throws {
        let vault = TestVault()
        let sut = store(vault)
        do {
            _ = try await sut.signInWithApple(identityToken: "fixture", linkToActiveAccount: true)
            XCTFail("An explicit link must never fall back to sign in")
        } catch ITorahAuthError.unauthorized {}
        _ = try await sut.signInWithApple(identityToken: "fixture")
        _ = try await sut.requestProviderAuthorizeURL(provider: "google", intent: "login")
        await sut.signOut()
        let result = await sut.completeExternalOAuthCallback(callback("b"))
        XCTAssertNil(result)
        XCTAssertNil(store(vault).activeSession)
    }

    func testFailureAndReplayNeverPersistCallbackClaims() async throws {
        let vault = TestVault()
        let sut = store(vault)
        _ = try await sut.requestProviderAuthorizeURL(provider: "google", intent: "login")
        let wrongRoute = await sut.completeExternalOAuthCallback(URL(string: "other://oauth/callback?session_token=a")!)
        XCTAssertNil(wrongRoute)
        let ambiguous = await sut.completeExternalOAuthCallback(
            URL(string: "itorahsettings://oauth/callback?session_token=a&session_token=b")!
        )
        XCTAssertNil(ambiguous)
        let replay = await sut.completeExternalOAuthCallback(callback("a"))
        XCTAssertNil(replay)
        XCTAssertEqual(vault.writes, 0)
    }

    func testAccountChangeAndReturnInvalidatesPendingCallback() async throws {
        let vault = TestVault()
        vault.rows = [row("A", "a"), row("B", "b")]
        let sut = store(vault)
        _ = try await sut.requestProviderAuthorizeURL(provider: "google", intent: "login")
        vault.subject = "B"
        sut.reloadFromSharedKeychain()
        vault.subject = "A"
        sut.reloadFromSharedKeychain()
        let stale = await sut.completeExternalOAuthCallback(callback("b"))
        XCTAssertNil(stale)
        XCTAssertEqual(sut.activeAccount?.subject, "A")
        XCTAssertEqual(vault.writes, 0)
    }
}

private final class ConnectionProtocol: URLProtocol {
    @MainActor static var handler: ((ConnectionProtocol) -> Void)?
    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host == "connections.invalid"
    }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Task { @MainActor in Self.handler?(self) }
    }
    override func stopLoading() {}

    func reply(_ json: String, status: Int = 200) {
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(json.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

@MainActor
final class ConnectionRefreshTests: XCTestCase {
    func testDelayedListAfterRevocation() async throws {
        try await exerciseDelayedList(revoke: true)
    }

    func testDelayedListAfterAccountSwitch() async throws {
        try await exerciseDelayedList(revoke: false)
    }

    private func makeStore(vault: TestVault = TestVault()) -> ITorahAccountStore {
        vault.subject = "first"
        vault.rows = ["first", "second"].map {
            .init(account: .init(subject: $0, username: "same", displayName: "Same"), sessionToken: $0)
        }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [ConnectionProtocol.self]
        let client = ITorahAccountClient(
            configuration: .init(baseURL: URL(string: "https://connections.invalid")!),
            session: URLSession(configuration: config)
        )
        return ITorahAccountStore(client: client, vault: vault)
    }

    func testRevokeDuringResumeThenSwitchDoesNotRefreshNewAccount() async throws {
        defer { ConnectionProtocol.handler = nil }
        let store = makeStore()
        let pending = expectation(description: "Revoke in flight")
        var delayed: ConnectionProtocol?
        var reads = 0
        ConnectionProtocol.handler = { request in
            switch request.request.url?.path {
            case "/api/auth/connections/revoke":
                XCTAssertEqual(request.request.value(forHTTPHeaderField: "Authorization"), "Bearer first")
                XCTAssertNil(delayed)
                delayed = request
                pending.fulfill()
            case "/api/auth/me":
                request.reply(#"{"ok":true,"account":{"subject":"second","username":"same","display_name":"Same","kind":"customer"}}"#)
            case "/api/auth/connections":
                reads += 1
                XCTAssertEqual(request.request.value(forHTTPHeaderField: "Authorization"), "Bearer second")
                request.reply(#"{"connections":[{"id":"one","name":"Other","service":"test"}]}"#)
            default:
                XCTFail("Unexpected endpoint")
                request.reply("{}", status: 404)
            }
        }
        let revoke = Task { try await store.revokeAuthorizedClient("one") }
        await fulfillment(of: [pending], timeout: 5)
        store.reloadFromSharedKeychain()
        let resumed = expectation(description: "Second request submitted")
        let duplicate = Task {
            resumed.fulfill()
            try await store.revokeAuthorizedClient("one")
        }
        await fulfillment(of: [resumed], timeout: 5)
        store.switchAccount(to: "second")
        await store.refreshConnections()
        try XCTUnwrap(delayed).reply(#"{"ok":true}"#)
        try await revoke.value
        try await duplicate.value
        XCTAssertEqual(reads, 1)
        XCTAssertEqual(store.authorizedClients.map(\.name), ["Other"])
    }

    private func exerciseDelayedList(revoke: Bool) async throws {
        defer { ConnectionProtocol.handler = nil }
        let store = makeStore()
        let granted = #"{"connections":[{"id":"one","name":"One","service":"test"}]}"#
        var subject = "first"
        var reads = 0
        var revocations = 0
        var linkedAgain = false
        let pending = expectation(description: "Second list in flight")
        var delayed: ConnectionProtocol?
        ConnectionProtocol.handler = { request in
            switch request.request.url?.path {
            case "/api/auth/me":
                request.reply(#"{"ok":true,"account":{"subject":"second","username":"same","display_name":"Same","kind":"customer"}}"#)
            case "/api/auth/connections":
                reads += 1
                XCTAssertEqual(request.request.value(forHTTPHeaderField: "Authorization"), "Bearer \(subject)")
                switch reads {
                case 1: request.reply(granted)
                case 2:
                    delayed = request
                    pending.fulfill()
                default:
                    if linkedAgain {
                        request.reply(granted)
                    } else {
                        request.reply("{}", status: revocations > 0 ? 503 : 200)
                    }
                }
            case "/api/auth/connections/revoke":
                XCTAssertEqual(request.request.httpMethod, "POST")
                revocations += 1
                request.reply(#"{"ok":true}"#)
            default:
                XCTFail("Unexpected endpoint")
                request.reply("{}", status: 404)
            }
        }
        await store.refreshConnections()
        XCTAssertEqual(store.authorizedClients.map(\.id), ["one"])
        let refresh = Task { await store.refreshConnections() }
        await fulfillment(of: [pending], timeout: 5)
        if revoke {
            async let first: Void = store.revokeAuthorizedClient("one")
            async let second: Void = store.revokeAuthorizedClient("one")
            _ = try await (first, second)
            XCTAssertEqual(revocations, 1)
        } else {
            subject = "second"
            store.switchAccount(to: subject)
            XCTAssertEqual(store.activeAccount?.subject, subject)
            await store.refreshConnections()
        }
        XCTAssertTrue(store.authorizedClients.isEmpty)
        try XCTUnwrap(delayed).reply(granted)
        await refresh.value
        XCTAssertTrue(store.authorizedClients.isEmpty)
        if revoke {
            linkedAgain = true
            await store.refreshConnections()
            XCTAssertEqual(store.authorizedClients.map(\.id), ["one"])
            XCTAssertEqual(revocations, 1)
        }
    }
}

extension ConnectionRefreshTests {
    func testTransientHTTPStatusCannotSignOutEvenWithAuthErrorBody() async {
        defer { ConnectionProtocol.handler = nil }
        let store = makeStore()
        for status in [503, 429, 408, 401] {
            ConnectionProtocol.handler = { request in
                request.reply(#"{"error":"unauthorized"}"#, status: status)
            }
            await store.refreshActiveProfile()
            XCTAssertEqual(store.activeAccount?.subject, status == 401 ? "second" : "first", "HTTP \(status)")
        }
    }
}

extension AccountBindingTests {
    func testAnotherAppsLogoutSurvivesStaleProfileAndSwitch() async {
        let vault = TestVault()
        vault.rows = [row("A", "a"), row("B", "b")]
        let first = store(vault)
        let other = store(vault)
        await first.signOut()
        await other.refreshActiveProfile()
        other.switchAccount(to: "A")
        XCTAssertEqual(other.activeAccount?.subject, "B")
        XCTAssertEqual(store(vault).savedSessions.map(\.id), ["B"])
    }

    func testOlderStoreCannotRemoveReplacementLoginOrLoseAnotherAccount() async throws {
        let vault = TestVault()
        vault.rows = [row("A", "old")]
        let stale = store(vault)
        _ = try await store(vault).signIn(username: "same", password: "fixture-password")
        await stale.signOut()
        XCTAssertEqual(store(vault).activeSession?.sessionToken, "a")

        vault.rows = [row("A", "a")]
        let other = store(vault)
        vault.rows.append(row("B", "b"))
        await other.refreshActiveProfile()
        XCTAssertEqual(store(vault).savedSessions.map(\.id), ["A", "B"])
    }
}

extension ConnectionRefreshTests {
    func testLogoutClearsLocalSessionBeforeNetworkReply() async throws {
        defer { ConnectionProtocol.handler = nil }
        let store = makeStore()
        let pending = expectation(description: "Remote logout pending")
        var delayed: ConnectionProtocol?
        ConnectionProtocol.handler = { request in
            delayed = request
            pending.fulfill()
        }
        let logout = Task { await store.signOut() }
        await fulfillment(of: [pending], timeout: 5)
        XCTAssertEqual(store.activeAccount?.subject, "second")
        store.reloadFromSharedKeychain()
        XCTAssertEqual(store.activeAccount?.subject, "second")
        try XCTUnwrap(delayed).reply("{}", status: 503)
        await logout.value
    }
}

extension AccountBindingTests {
    func testUnavailableSnapshotCannotBeOverwrittenByLogin() async {
        let vault = TestVault()
        vault.rows = [row("B", "b")]
        vault.readBlocked = true
        let sut = store(vault)
        do {
            _ = try await sut.signIn(username: "same", password: "fixture-password")
            XCTFail("Login must not replace an unreadable snapshot")
        } catch {}
        vault.readBlocked = false
        sut.reloadFromSharedKeychain()
        XCTAssertEqual(sut.savedSessions.map(\.id), ["B"])
        XCTAssertEqual(vault.writes, 0)
    }

    func testFailedSaveCannotPublishNewLoginOrSwitch() async {
        let vault = TestVault()
        vault.rows = [row("B", "b"), row("C", "c")]
        let sut = store(vault)
        vault.writeBlocked = true
        do {
            _ = try await sut.signIn(username: "same", password: "fixture-password")
            XCTFail("Login was not saved")
        } catch {}
        XCTAssertEqual(sut.activeAccount?.subject, "B")
        sut.switchAccount(to: "C")
        XCTAssertEqual(sut.activeAccount?.subject, "B")
        XCTAssertEqual(sut.savedSessions, vault.rows)
    }

    func testFailedLogoutWriteCannotRestoreSessionOnReload() async {
        let vault = TestVault()
        vault.rows = [row("A", "a"), row("B", "b")]
        let sut = store(vault)
        vault.writeBlocked = true
        await sut.signOut()
        vault.writeBlocked = false
        sut.reloadFromSharedKeychain()
        XCTAssertEqual(sut.activeAccount?.subject, "B")
        XCTAssertEqual(store(vault).savedSessions.map(\.id), ["B"])
    }
}

extension ConnectionRefreshTests {
    func testConfirmedRevocationWhileLockedIsRetriedAfterUnlock() async {
        defer { ConnectionProtocol.handler = nil }
        let vault = TestVault()
        let store = makeStore(vault: vault)
        ConnectionProtocol.handler = { request in
            vault.readBlocked = true
            request.reply("{}", status: 401)
        }
        await store.refreshActiveProfile()
        XCTAssertEqual(store.activeAccount?.subject, "second")
        XCTAssertEqual(vault.writes, 0)
        vault.readBlocked = false
        store.reloadFromSharedKeychain()
        XCTAssertEqual(vault.rows.map(\.id), ["second"])
    }
}

extension AccountBindingTests {
    func testCallbackMustPreserveRedirectStateExactlyOnce() async throws {
        let vault = TestVault()
        let sut = store(vault)
        let redirect = "itorahsettings://oauth/callback?state=current"
        _ = try await sut.requestProviderAuthorizeURL(provider: "google", intent: "login", redirectURI: redirect)
        for suffix in ["&state=old", "", "&state=current&state=old"] {
            let result = await sut.completeExternalOAuthCallback(URL(string: callback("b").absoluteString + suffix)!)
            XCTAssertNil(result)
            XCTAssertEqual(vault.writes, 0)
        }
        let valid = URL(string: redirect + "&session_token=a")!
        let result = await sut.completeExternalOAuthCallback(valid)
        XCTAssertEqual(result?.id, "A")
        let replay = await sut.completeExternalOAuthCallback(valid)
        XCTAssertNil(replay)
    }

    func testDisconnectInvalidatesPendingLinkForThatProvider() async throws {
        let vault = TestVault()
        vault.rows = [row("A", "old")]
        let sut = store(vault)
        _ = try await sut.requestProviderAuthorizeURL(provider: "google")
        try await sut.disconnectProvider("google")
        let result = await sut.completeExternalOAuthCallback(callback("a"))
        XCTAssertNil(result)
        XCTAssertEqual(sut.activeSession?.sessionToken, "old")
        XCTAssertEqual(vault.writes, 0)
    }
}

extension ConnectionRefreshTests {
    func testDelayedProviderListCannotUndoDisconnect() async throws {
        defer { ConnectionProtocol.handler = nil }
        let store = makeStore()
        let pending = expectation(description: "Pre-disconnect provider list")
        var delayed: ConnectionProtocol?
        ConnectionProtocol.handler = { request in
            if request.request.url?.path == "/api/auth/providers", delayed == nil {
                delayed = request
                pending.fulfill()
            } else {
                request.reply(#"{"ok":true,"providers":[]}"#)
            }
        }
        let refresh = Task { await store.refreshProviders() }
        await fulfillment(of: [pending], timeout: 5)
        try await store.disconnectProvider("google")
        try XCTUnwrap(delayed).reply(#"""
        {"providers":[{"id":"google","category":"test","title_en":"","title_he":"","subtitle_en":"",
        "subtitle_he":"","icon":"","supports_login":true,"configured":true,"connected":true}]}
        """#)
        await refresh.value
        XCTAssertTrue(store.providers.isEmpty)
    }
}

extension ConnectionRefreshTests {
    func testRequestSecretsAreNotReflectedInErrors() async {
        defer { ConnectionProtocol.handler = nil }
        let store = makeStore()
        ConnectionProtocol.handler = { request in
            switch request.request.url?.path {
            case "/api/auth/login":
                request.reply(#"{"error":"rejected fixture-password"}"#, status: 400)
            case "/api/auth/providers/google/start":
                request.reply(#"{"error":"rejected Bearer first"}"#)
            default:
                request.reply(#"{"error":"rejected fixture-api-key"}"#, status: 503)
            }
        }
        for secret in ["fixture-password", "fixture-api-key", "first"] {
            do {
                switch secret {
                case "fixture-password":
                    _ = try await store.signIn(username: "fixture", password: secret)
                case "fixture-api-key":
                    try await store.connectCredentialsProvider("google", apiToken: secret)
                default:
                    _ = try await store.requestProviderAuthorizeURL(provider: "google")
                }
                XCTFail("Expected failure")
            } catch {
                XCTAssertFalse(String(describing: error).contains(secret))
                XCTAssertFalse(error.localizedDescription.contains(secret))
            }
        }
    }
}

extension ConnectionRefreshTests {
    func testLogoutFollowsOriginalTokenAcrossSharedProfileChanges() async {
        defer { ConnectionProtocol.handler = nil }
        var logouts = 0
        ConnectionProtocol.handler = { request in
            XCTAssertEqual(request.request.url?.path, "/api/auth/logout")
            XCTAssertEqual(request.request.value(forHTTPHeaderField: "Authorization"), "Bearer first")
            logouts += 1
            request.reply("{}")
        }
        for corrected in [true, false] {
            let vault = TestVault()
            let store = makeStore(vault: vault)
            let subject = corrected ? "verified" : "first"
            vault.subject = subject
            vault.rows[0] = .init(account: .init(subject: subject, username: "same", displayName: "Same"),
                                  sessionToken: corrected ? "first" : "replacement")
            await store.signOut()
            XCTAssertEqual(store.activeSession?.sessionToken, corrected ? "second" : "replacement")
            XCTAssertEqual(vault.rows.map(\.sessionToken), corrected ? ["second"] : ["replacement", "second"])
        }
        XCTAssertEqual(logouts, 2)
    }

    func testUnauthorizedProfileRemovesOnlyRevokedTokenAfterSharedSwitch() async {
        defer { ConnectionProtocol.handler = nil }
        let vault = TestVault()
        let store = makeStore(vault: vault)
        ConnectionProtocol.handler = { request in
            vault.subject = "second"
            request.reply("{}", status: 401)
        }
        await store.refreshActiveProfile()
        XCTAssertEqual(store.activeAccount?.subject, "second")
        XCTAssertEqual(vault.rows.map(\.id), ["second"])
    }
}

extension ConnectionRefreshTests {
    func testAppleLinkResponseAfterDisconnectCannotReplaceLogin() async throws {
        defer { ConnectionProtocol.handler = nil }
        let vault = TestVault()
        let store = makeStore(vault: vault)
        let pending = expectation(description: "Apple link in flight")
        var delayed: ConnectionProtocol?
        ConnectionProtocol.handler = { request in
            if request.request.url?.path == "/api/auth/apple" {
                delayed = request
                pending.fulfill()
            } else {
                request.reply(#"{"ok":true,"providers":[]}"#)
            }
        }
        let link = Task { try await store.signInWithApple(identityToken: "fixture", linkToActiveAccount: true) }
        await fulfillment(of: [pending], timeout: 5)
        try await store.disconnectProvider("apple")
        try XCTUnwrap(delayed).reply(#"""
        {"ok":true,"session_token":"late","account":{"subject":"first","username":"same","display_name":"Same","kind":"customer"}}
        """#)
        do {
            _ = try await link.value
            XCTFail("The disconnected link must not complete")
        } catch ITorahAuthError.unauthorized {}
        XCTAssertEqual(store.activeSession?.sessionToken, "first")
        XCTAssertEqual(vault.writes, 0)
    }
}

extension ConnectionRefreshTests {
    func testSharedSwitchDiscardsAccountListsAndLinkConfirmation() async throws {
        defer { ConnectionProtocol.handler = nil }
        for path in ["providers", "devices", "connections", "offline"] {
            let vault = TestVault()
            let store = makeStore(vault: vault)
            ConnectionProtocol.handler = { request in
                if request.request.url?.path == "/api/auth/providers/google/start" {
                    request.reply(#"{"authorize_url":"https://example.invalid/start"}"#)
                    return
                }
                if path == "offline" {
                    vault.subject = "second"
                    request.reply("{}", status: 503)
                    return
                }
                XCTAssertEqual(request.request.url?.path, "/api/auth/" + path)
                vault.subject = "second"
                request.reply(#"""
                {"providers":[{"id":"google","category":"test","title_en":"","title_he":"","subtitle_en":"",
                "subtitle_he":"","icon":"","supports_login":true,"configured":true,"connected":true}],
                "devices":[{"id":"one","name":"One","kind":"test","push_enabled":true,"tool_count":1}],
                "connections":[{"id":"one","name":"One","service":"test"}]}
                """#)
            }
            switch path {
            case "providers", "offline":
                _ = try await store.requestProviderAuthorizeURL(provider: "google")
                let result = await store.completeExternalOAuthCallback(URL(string: "itorahsettings://oauth/callback")!)
                XCTAssertNil(result)
                XCTAssertTrue(store.providers.isEmpty)
            case "devices":
                await store.refreshDevices()
                XCTAssertTrue(store.devices.isEmpty)
            default:
                await store.refreshConnections()
                XCTAssertTrue(store.authorizedClients.isEmpty)
            }
            XCTAssertEqual(store.activeAccount?.subject, "second", path)
            XCTAssertEqual(vault.writes, 0)
        }
    }

    func testSharedLogoutDuringLinkStartDiscardsAuthorizationURL() async throws {
        defer { ConnectionProtocol.handler = nil }
        let vault = TestVault()
        let store = makeStore(vault: vault)
        ConnectionProtocol.handler = { request in
            vault.rows = []
            vault.subject = nil
            request.reply(#"{"authorize_url":"https://example.invalid/start"}"#)
        }
        do {
            _ = try await store.requestProviderAuthorizeURL(provider: "google")
            XCTFail("A link must not start after shared logout")
        } catch ITorahAuthError.unauthorized {}
        XCTAssertNil(store.activeAccount)
        XCTAssertEqual(vault.writes, 0)
    }
}
