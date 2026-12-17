import XCTest
@testable import iTorahAccountKit

final class ITorahSMCPDeviceRegistrationTests: XCTestCase {
    func testRegistrationIsLocalToTheSignedInAccount() throws {
        let suite = "iTorahSMCPDeviceRegistrationTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        defaults.set(true, forKey: "itorah.smcp.shortcut.installed")
        defaults.set(2, forKey: "itorah.smcp.shortcut.runCount")
        XCTAssertNil(ITorahSMCPDeviceRegistration.load(subject: "account-a", from: defaults))

        try ITorahSMCPDeviceRegistration.record(subject: "account-a", name: "iTorah SMCP", version: "2.3", in: defaults)
        XCTAssertEqual(ITorahSMCPDeviceRegistration.load(subject: "account-a", from: defaults)?.version, "2.3")
        XCTAssertNil(ITorahSMCPDeviceRegistration.load(subject: "account-b", from: defaults))
    }
}
