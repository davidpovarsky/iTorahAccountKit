import AuthenticationServices
import Foundation
import UIKit

@MainActor
final class ITorahOAuthSessionRunner: NSObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = ITorahOAuthSessionRunner()
    private var activeSession: ASWebAuthenticationSession?

    func run(url: URL, callbackScheme: String = "itorahsettings") async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(url: url, callbackURLScheme: callbackScheme) { [weak self] callbackURL, error in
                Task { @MainActor in
                    self?.activeSession = nil
                    if let error {
                        continuation.resume(throwing: error)
                    } else if let callbackURL {
                        continuation.resume(returning: callbackURL)
                    } else {
                        continuation.resume(throwing: CancellationError())
                    }
                }
            }
            session.presentationContextProvider = self
            session.prefersEphemeralWebBrowserSession = false
            self.activeSession = session
            if !session.start() {
                self.activeSession = nil
                continuation.resume(throwing: CancellationError())
            }
        }
    }

    nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            if let keyWindow = scenes.flatMap(\.windows).first(where: \.isKeyWindow) {
                return keyWindow
            }
            if let window = scenes.first?.windows.first {
                return window
            }
            if let scene = scenes.first {
                return ASPresentationAnchor(windowScene: scene)
            }
            return ASPresentationAnchor()
        }
    }
}
