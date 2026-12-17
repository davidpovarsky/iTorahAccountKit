import Foundation

/// A successful Register SMCP Shortcut action on this device for this account.
public struct ITorahSMCPDeviceRegistration: Codable, Equatable, Sendable {
    public static let didRegister = Notification.Name("iTorah.smcp.registrationChanged")
    private static let defaultsKey = "itorah.smcp.deviceRegistration"

    private let subject: String
    public let name: String
    public let version: String

    public static func record(subject: String, name: String, version: String, in defaults: UserDefaults) throws {
        let registration = Self(subject: subject, name: name, version: version)
        defaults.set(try JSONEncoder().encode(registration), forKey: defaultsKey)
        NotificationCenter.default.post(name: didRegister, object: nil)
    }

    public static func load(subject: String, from defaults: UserDefaults) -> Self? {
        guard let data = defaults.data(forKey: defaultsKey),
              let registration = try? JSONDecoder().decode(Self.self, from: data),
              registration.subject == subject else {
            return nil
        }
        return registration
    }
}
