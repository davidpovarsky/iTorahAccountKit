import CryptoKit
import XCTest
@testable import iTorahAccountKit

final class EnrollmentTests: XCTestCase {
    func testCanonicalProofBindsEndpointAndNamespace() throws {
        let body: [String: Any] = ["service": "pinkha", "namespace": ["space": "א/📖", "account": "a"]]
        let data = try EnrollmentProof.message("/api/auth/enrollments", body)
        XCTAssertEqual(String(decoding: data, as: UTF8.self), "itorah-v1\n/api/auth/enrollments\n" +
            #"{"namespace":{"account":"a","space":"\u05d0/\ud83d\udcd6"},"service":"pinkha"}"#)
        let key = Curve25519.Signing.PrivateKey()
        let signature = try key.signature(for: data)
        XCTAssertTrue(key.publicKey.isValidSignature(signature, for: data))
        XCTAssertFalse(key.publicKey.isValidSignature(signature,
            for: try EnrollmentProof.message("/api/auth/native-host", body)))
        XCTAssertEqual(EnrollmentProof.base64(Data([251, 255])), "-_8")
        XCTAssertEqual(EnrollmentProof.digest(key.publicKey.rawRepresentation).count, 64)
    }
}

extension EnrollmentTests {
    @MainActor func testEmptySessionCannotCreateKey() {
        XCTAssertThrowsError(try ITorahEnrolledHost(service: "pinkha", appID: Bundle.main.bundleIdentifier ?? "",
                                                   profile: "test", sessionToken: { "" }))
    }
}
