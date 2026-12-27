import XCTest
@testable import iTorahAccountKit

final class ITorahAccountKitTests: XCTestCase {
    func testAccountInitialsGeneration() {
        let a = ITorahAccount(subject: "sub-1", username: "david@itorah.org", displayName: "David Povarsky")
        XCTAssertEqual(a.initials, "DP")
        let b = ITorahAccount(subject: "sub-2", username: "avi_cohen", displayName: "")
        XCTAssertEqual(b.initials, "AC")
    }

    func testErrorMappingAndLocalizedMessages() {
        XCTAssertEqual(ITorahAuthError.fromServer(status: 409, code: "username_taken"), .usernameTaken)
        XCTAssertEqual(ITorahAuthError.fromServer(status: 400, code: "weak_password"), .weakPassword)
        XCTAssertEqual(ITorahAuthError.fromServer(status: 401, code: "unknown"), .invalidCredentials)
        XCTAssertEqual(ITorahAuthError.fromServer(status: 429, code: "unknown"), .rateLimited)
        XCTAssertNotNil(ITorahAuthError.weakPassword.errorDescription)
    }

    func testSessionRoundTripEncoding() throws {
        let acct = ITorahAccount(subject: "s1", username: "test@itorah.org", displayName: "Test User")
        let sess = ITorahAccountSession(account: acct, sessionToken: "tok-123", pushLinked: true, deviceID: "dev-1")
        let data = try JSONEncoder().encode(sess)
        let decoded = try JSONDecoder().decode(ITorahAccountSession.self, from: data)
        XCTAssertEqual(decoded.account, acct)
        XCTAssertEqual(decoded.sessionToken, "tok-123")
        XCTAssertTrue(decoded.pushLinked)
        XCTAssertEqual(decoded.deviceID, "dev-1")
    }

    func testEmailInitialsIgnoreDomain() {
        let a1 = ITorahAccount(subject: "s1", username: "davidpovarski1@gmail.com", displayName: "davidpovarski1@gmail.com")
        XCTAssertEqual(a1.initials, "D")
        let a2 = ITorahAccount(subject: "s2", username: "david.povarsky@gmail.com", displayName: "david.povarsky@gmail.com")
        XCTAssertEqual(a2.initials, "DP")
        let a3 = ITorahAccount(subject: "s3", username: "davidpovarski1@gmail.com", displayName: "דוד פוברסקי")
        XCTAssertEqual(a3.initials, "דפ")
    }
}

extension ITorahAccountKitTests {
    func testAccountRowsPreserveDistinctIDsWithTheSameName() {
        let first = ITorahAccount(subject: "1", username: "one", displayName: "Sam")
        let second = ITorahAccount(subject: "2", username: "two", displayName: "Sam")
        XCTAssertEqual(uniqueAccountRows([first, second, first]), [first, second])
    }
}

extension ITorahAccountKitTests {
    func testNativeEndpointsRequireRegistrationAndPreserveLegacyResources() throws {
        XCTAssertTrue(ITorahMCPEndpoint.nativeFallback(registered: []).isEmpty)
        let registered: Set<String> = ["hanlin", "maayanot", "vreader", "pinkha", "tachlit", "notebook", "asufot"]
        let catalog = ITorahMCPEndpoint.nativeFallback(registered: registered)
        XCTAssertEqual(catalog.map(\.slug), ["mcp", "maayanot", "asufot", "ktavim", "tachlit", "machberet"])
        let old = ITorahMCPEndpoint(id: "vreader", slug: "vreader", url: "https://gateway.test/mcp/vreader",
                                    title: "אסופה", description: "", primary: true)
        let cloud = ITorahMCPEndpoint(id: "lorvex", slug: "lorvex", url: "https://mcp.itorah.pp.ua/lorvex",
                                      title: "Lorvex", description: "", primary: false)
        let rows = ITorahMCPEndpoint.accountCatalog([old, cloud] + catalog)
        XCTAssertEqual(rows.count, 7)
        XCTAssertEqual(rows.first?.title, "אסופות")
        XCTAssertEqual(rows.first?.url, old.url)
        XCTAssertEqual(rows[1], cloud)
        XCTAssertTrue(rows.contains { $0.title == "כתבים" })
    }
}

extension ITorahAccountKitTests {
    private func endpoint(_ slug: String) -> ITorahMCPEndpoint {
        ITorahMCPEndpoint(id: slug, slug: slug, url: "https://mcp.itorah.pp.ua/" + slug, title: slug, description: "", primary: false)
    }

    func testConnectionScreenShowsAppsFirstAndLosesNothing() {
        // Before activation: only Tachlit's cloud address stands for an app, and there is no combined row.
        let before = ["gsd", "transit", "lorvex", "smcp"].map(endpoint)
        let early = ITorahMCPConnectionGroups(before)
        XCTAssertNil(early.together)
        XCTAssertEqual(early.apps.map(\.slug), ["lorvex"])
        XCTAssertEqual(early.more.map(\.slug), ["smcp", "transit", "gsd"])

        // After it, with old and new keys mixed: every address still appears exactly once.
        let after = ["notebook", "lorvex", "pinkha", "mcp", "tachlit", "push", "asufot", "maayanot"].map(endpoint)
        let full = ITorahMCPConnectionGroups(after)
        XCTAssertEqual(full.together?.slug, "mcp")
        XCTAssertEqual(full.apps.map(\.slug), ["maayanot", "asufot", "pinkha", "tachlit", "notebook"])
        XCTAssertEqual(full.more.map(\.slug), ["push", "lorvex"])
    }

    func testConnectedAgentNamesTheAppByAnyOfItsKeys() {
        XCTAssertEqual(ITorahMCPEndpoint.productName(for: "vreader"), "אסופות")
        XCTAssertEqual(ITorahMCPEndpoint.productName(for: "asufot"), "אסופות")
        XCTAssertNil(ITorahMCPEndpoint.productName(for: "hanlin"))
        XCTAssertNil(ITorahMCPEndpoint.productName(for: "transit"))
    }
}
