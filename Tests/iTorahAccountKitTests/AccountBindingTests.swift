import XCTest
@testable import iTorahAccountKit

private final class TestVault: AccountSessionVault {
    var subject: String?
    var rows: [ITorahAccountSession] = []
    var writes = 0

    func load() -> (activeSubject: String?, sessions: [ITorahAccountSession]) { (subject, rows) }
    func save(activeSubject: String?, sessions: [ITorahAccountSession]) {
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
