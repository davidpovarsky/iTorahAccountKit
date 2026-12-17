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
