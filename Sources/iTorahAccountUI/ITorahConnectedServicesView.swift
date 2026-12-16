import AuthenticationServices
import iTorahAccountKit
import SwiftUI

/// Universal Connected Accounts & External Services screen for every iTorah app
/// (Apple ID, Google Account, Gmail, Calendar, Drive, GitHub, Asana, Microsoft, Notion).
public struct ITorahConnectedServicesView: View {
    @ObservedObject private var store: ITorahAccountStore
    @State private var busyProviderID: String?
    @State private var errorMessage: String?
    @State private var successProviderTitle: String?
    @State private var confirmDisconnect: ITorahExternalProvider?
    @State private var successHaptic = 0
    @State private var appleLinkCoordinator: AppleSignInCoordinator?

    public init(store: ITorahAccountStore = .shared) {
        self.store = store
    }

    private var sections: [(id: String, titleKey: LocalizedStringKey, items: [ITorahExternalProvider])] {
        let grouped = Dictionary(grouping: store.providers, by: \.category)
        let order: [(String, LocalizedStringKey)] = [
            ("identity", "itorah.services.section.identity"),
            ("google", "itorah.services.section.google"),
            ("developer", "itorah.services.section.developer"),
            ("productivity", "itorah.services.section.productivity"),
        ]
        return order.compactMap { key, title in
            guard let items = grouped[key], !items.isEmpty else { return nil }
            return (key, title, items)
        }
    }

    public var body: some View {
        ZStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [.indigo, .blue],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .frame(width: 56, height: 56)
                            Image(systemName: "person.badge.key.fill")
                                .font(.system(size: 27, weight: .semibold))
                                .foregroundStyle(.white)
                        }
                        .padding(.top, 4)

                        Text("itorah.services.title", bundle: .module)
                            .font(.title2.bold())

                        Text("itorah.services.placardBody", bundle: .module)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, 6)
                }

                if let errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }

                if store.providers.isEmpty {
                    Section {
                        HStack(spacing: 12) {
                            ProgressView()
                            Text("itorah.services.loading", bundle: .module)
                                .foregroundStyle(.secondary)
                        }
                    }
                } else {
                    ForEach(sections, id: \.id) { section in
                        Section {
                            if section.id == "google" && shouldShowConnectAllGoogle {
                                connectAllGoogleRow
                            }
                            ForEach(section.items) { provider in
                                providerRow(provider)
                            }
                        } header: {
                            Text(section.titleKey, bundle: .module)
                        }
                    }
                }

                Section {
                    Text("itorah.services.securityFooter", bundle: .module)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle(Text("itorah.services.title", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .refreshable {
                await store.refreshProviders()
            }
            .task {
                await store.refreshProviders()
            }
            .confirmationDialog(
                Text("itorah.services.disconnectConfirmTitle", bundle: .module),
                isPresented: Binding(
                    get: { confirmDisconnect != nil },
                    set: { if !$0 { confirmDisconnect = nil } }
                ),
                titleVisibility: .visible
            ) {
                if let target = confirmDisconnect {
                    Button(role: .destructive) {
                        Task { await disconnect(target) }
                    } label: {
                        Text("itorah.services.disconnectAction", bundle: .module)
                    }
                }
                Button(role: .cancel) {} label: {
                    Text("itorah.common.close", bundle: .module)
                }
            }

            if let title = successProviderTitle {
                ITorahAuthSuccessOverlay(
                    title: "itorah.services.connectedSuccess",
                    subtitle: title
                )
                .transition(.opacity)
            }
        }
        .sensoryFeedback(.success, trigger: successHaptic)
    }

    private var googleProviders: [ITorahExternalProvider] {
        store.providers.filter { $0.id == "google" || $0.id.hasPrefix("google_") }
    }

    private var shouldShowConnectAllGoogle: Bool {
        let configured = googleProviders.filter(\.configured)
        guard !configured.isEmpty else { return false }
        return configured.contains { !$0.connected }
    }

    private var connectAllGoogleRow: some View {
        Button {
            Task { await connectAllGoogle() }
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [.blue, .indigo],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 38, height: 38)
                    Image(systemName: "sparkles")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.white)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text("itorah.services.googleConnectAll", bundle: .module)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text("itorah.services.googleConnectAllSubtitle", bundle: .module)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 8)

                if busyProviderID == "google_all" {
                    ProgressView()
                } else {
                    Text("itorah.services.connectAllAction", bundle: .module)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Color.indigo))
                }
            }
            .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
        .disabled(busyProviderID != nil)
    }

    private func connectAllGoogle() async {
        errorMessage = nil
        busyProviderID = "google_all"
        defer { busyProviderID = nil }
        do {
            let intent = store.isSignedIn ? "link" : "login"
            let authURL = try await store.requestProviderAuthorizeURL(
                provider: "google",
                intent: intent,
                redirectURI: "itorahsettings://oauth/callback",
                bundle: "all"
            )
            let callbackURL = try await ITorahOAuthSessionRunner.shared.run(url: authURL)
            _ = await store.completeExternalOAuthCallback(callbackURL)
            await showSuccess(NSLocalizedString("itorah.services.section.google", bundle: .module, comment: ""))
        } catch {
            let ns = error as NSError
            if ns.domain == ASWebAuthenticationSessionErrorDomain && ns.code == ASWebAuthenticationSessionError.canceledLogin.rawValue {
                return
            }
            errorMessage = error.localizedDescription
        }
    }

    private func providerRow(_ provider: ITorahExternalProvider) -> some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(iconTint(for: provider).opacity(0.14))
                    .frame(width: 38, height: 38)
                Image(systemName: provider.icon)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(iconTint(for: provider))
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(provider.localizedTitle)
                        .font(.body.weight(.semibold))
                    if provider.connected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.green)
                    }
                }
                if let email = provider.connectedEmail, !email.isEmpty, provider.connected {
                    Text(email)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text(provider.localizedSubtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }

            Spacer(minLength: 8)

            if busyProviderID == provider.id {
                ProgressView()
            } else if provider.connected {
                Button(role: .destructive) {
                    confirmDisconnect = provider
                } label: {
                    Text("itorah.services.disconnect", bundle: .module)
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            } else if provider.configured {
                Button {
                    Task { await connect(provider) }
                } label: {
                    Text("itorah.services.connect", bundle: .module)
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
                .tint(.indigo)
                .controlSize(.small)
                .disabled(!store.isSignedIn && !provider.supportsLogin)
            } else {
                Text("itorah.services.setupPending", bundle: .module)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.primary.opacity(0.06)))
            }
        }
        .padding(.vertical, 4)
    }

    private func iconTint(for provider: ITorahExternalProvider) -> Color {
        switch provider.id {
        case "apple": return .primary
        case "google", "google_drive": return .blue
        case "google_gmail": return .red
        case "google_calendar": return .orange
        case "github": return .purple
        case "asana": return .pink
        case "microsoft": return .cyan
        default: return .indigo
        }
    }

    private func connect(_ provider: ITorahExternalProvider) async {
        errorMessage = nil
        busyProviderID = provider.id
        defer { busyProviderID = nil }

        if provider.id == "apple" {
            let coord = AppleSignInCoordinator { result in
                Task { @MainActor in
                    self.appleLinkCoordinator = nil
                    switch result {
                    case .success(let creds):
                        do {
                            _ = try await store.signInWithApple(
                                identityToken: creds.identityToken,
                                fullName: creds.fullName,
                                email: creds.email,
                                linkToActiveAccount: store.isSignedIn
                            )
                            await showSuccess(provider.localizedTitle)
                        } catch {
                            errorMessage = error.localizedDescription
                        }
                    case .failure(let err):
                        let ns = err as NSError
                        if ns.domain == ASAuthorizationError.errorDomain && ns.code == ASAuthorizationError.canceled.rawValue {
                            return
                        }
                        errorMessage = err.localizedDescription
                    }
                }
            }
            appleLinkCoordinator = coord
            coord.start()
            return
        }

        do {
            let intent = store.isSignedIn ? "link" : "login"
            let authURL = try await store.requestProviderAuthorizeURL(
                provider: provider.id,
                intent: intent,
                redirectURI: "itorahsettings://oauth/callback"
            )
            let callbackURL = try await ITorahOAuthSessionRunner.shared.run(url: authURL)
            _ = await store.completeExternalOAuthCallback(callbackURL)
            await showSuccess(provider.localizedTitle)
        } catch {
            let ns = error as NSError
            if ns.domain == ASWebAuthenticationSessionErrorDomain && ns.code == ASWebAuthenticationSessionError.canceledLogin.rawValue {
                return
            }
            errorMessage = error.localizedDescription
        }
    }

    private func disconnect(_ provider: ITorahExternalProvider) async {
        errorMessage = nil
        busyProviderID = provider.id
        defer { busyProviderID = nil }
        do {
            try await store.disconnectProvider(provider.id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func showSuccess(_ title: String) async {
        successHaptic += 1
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
            successProviderTitle = title
        }
        try? await Task.sleep(nanoseconds: 1_050_000_000)
        withAnimation(.easeOut(duration: 0.25)) {
            successProviderTitle = nil
        }
    }
}

struct AppleCredentials: Sendable {
    let identityToken: String
    let fullName: String?
    let email: String?
}

@MainActor
final class AppleSignInCoordinator: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    private let completion: (Result<AppleCredentials, Error>) -> Void

    init(completion: @escaping (Result<AppleCredentials, Error>) -> Void) {
        self.completion = completion
    }

    func start() {
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [.fullName, .email]
        let controller = ASAuthorizationController(authorizationRequests: [request])
        controller.delegate = self
        controller.presentationContextProvider = self
        controller.performRequests()
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        guard let cred = authorization.credential as? ASAuthorizationAppleIDCredential,
              let tokenData = cred.identityToken,
              let tokenString = String(data: tokenData, encoding: .utf8) else {
            completion(.failure(ITorahAuthError.invalidCredentials))
            return
        }
        let formattedName: String? = cred.fullName.flatMap {
            let formatter = PersonNameComponentsFormatter()
            let s = formatter.string(from: $0).trimmingCharacters(in: .whitespacesAndNewlines)
            return s.isEmpty ? nil : s
        }
        completion(.success(AppleCredentials(identityToken: tokenString, fullName: formattedName, email: cred.email)))
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        completion(.failure(error))
    }

    nonisolated func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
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
