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
    @State private var newlyConnectedIDs: Set<String> = []
    @State private var appleLinkCoordinator: AppleSignInCoordinator?
    @State private var credentialTarget: CredentialConnectTarget?

    public init(store: ITorahAccountStore = .shared) {
        self.store = store
    }

    private var sections: [(id: String, titleKey: LocalizedStringKey, items: [ITorahExternalProvider])] {
        let grouped = Dictionary(grouping: store.providers, by: \.category)
        let order: [(String, LocalizedStringKey)] = [
            ("identity", "itorah.services.section.identity"),
            ("icloud", "itorah.services.section.icloud"),
            ("google", "itorah.services.section.google"),
            ("productivity", "itorah.services.section.productivity"),
            ("developer", "itorah.services.section.developer"),
            ("communication", "itorah.services.section.communication"),
        ]
        return order.compactMap { key, title in
            guard let items = grouped[key], !items.isEmpty else { return nil }
            return (key, title, items)
        }
    }

    public var body: some View {
        ZStack {
            List {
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
                            if section.id == "icloud" && shouldShowConnectAllICloud {
                                connectAllICloudRow
                            }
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
            .sheet(item: $credentialTarget) { target in
                ITorahCredentialConnectSheet(
                    store: store,
                    target: target
                ) { successTitle in
                    markNewlyConnected(target.bundle == "all" ? icloudProviders.map(\.id) : [target.providerID])
                    Task { await showSuccess(successTitle) }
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

    private var icloudProviders: [ITorahExternalProvider] {
        store.providers.filter { $0.id.hasPrefix("icloud_") }
    }

    private var shouldShowConnectAllICloud: Bool {
        let configured = icloudProviders.filter(\.configured)
        guard !configured.isEmpty, store.isSignedIn else { return false }
        return configured.contains { !$0.connected }
    }

    private var connectAllICloudRow: some View {
        Button {
            credentialTarget = CredentialConnectTarget(
                providerID: "icloud",
                title: NSLocalizedString("itorah.services.section.icloud", bundle: .module, comment: ""),
                credentialKind: "icloud_app_password",
                helpURL: URL(string: "https://account.apple.com/account/manage/section/security"),
                bundle: "all"
            )
        } label: {
            HStack(spacing: 12) {
                ITorahExternalBrandIcon("icloud", size: 36)

                VStack(alignment: .leading, spacing: 3) {
                    Text("itorah.services.icloudConnectAll", bundle: .module)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text("itorah.services.icloudConnectAllSubtitle", bundle: .module)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 8)

                Text("itorah.services.connectAllAction", bundle: .module)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color.blue))
            }
            .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
        .disabled(busyProviderID != nil)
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
                ITorahExternalBrandIcon("google", size: 36)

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
            markNewlyConnected(googleProviders.map(\.id))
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
            ITorahExternalBrandIcon(provider.id, size: 36)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(provider.localizedTitle)
                        .font(.body.weight(.semibold))
                    if provider.connected {
                        ITorahInlineCheckmarkBadge(
                            animateOnAppear: newlyConnectedIDs.contains(provider.id),
                            size: 18
                        )
                        .id("svc-check-\(provider.id)-\(newlyConnectedIDs.contains(provider.id))")
                    }
                }
                if let email = provider.connectedEmail, !email.isEmpty, provider.connected {
                    Text(email)
                        .font(.caption)
                        .foregroundStyle(.secondary)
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

        if provider.isCredentialBased {
            credentialTarget = CredentialConnectTarget(
                providerID: provider.id,
                title: provider.localizedTitle,
                credentialKind: provider.credentialKind ?? "api_token",
                helpURL: provider.credentialHelpURL.flatMap(URL.init(string:)),
                bundle: nil
            )
            return
        }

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
                            markNewlyConnected([provider.id])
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
            markNewlyConnected([provider.id])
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

    private func markNewlyConnected(_ ids: [String]) {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.72)) {
            for id in ids { newlyConnectedIDs.insert(id) }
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


struct CredentialConnectTarget: Identifiable, Sendable {
    let providerID: String
    let title: String
    let credentialKind: String
    let helpURL: URL?
    let bundle: String?
    var id: String { providerID + ":" + (bundle ?? "single") }
}

private struct ITorahCredentialConnectSheet: View {
    @ObservedObject var store: ITorahAccountStore
    let target: CredentialConnectTarget
    let onConnected: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var appleID: String = ""
    @State private var appPassword: String = ""
    @State private var apiToken: String = ""
    @State private var isSubmitting = false
    @State private var errorMessage: String?

    private var isICloud: Bool { target.credentialKind == "icloud_app_password" }

    private var canSubmit: Bool {
        guard !isSubmitting else { return false }
        if isICloud {
            return appleID.contains("@") && appPassword.trimmingCharacters(in: .whitespacesAndNewlines).count >= 12
        }
        return apiToken.trimmingCharacters(in: .whitespacesAndNewlines).count >= 10
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        ITorahExternalBrandIcon(target.providerID, size: 46)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(target.title)
                                .font(.headline)
                            Text(isICloud ? "itorah.credentials.icloudHint" : "itorah.credentials.tokenHint", bundle: .module)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section {
                    if isICloud {
                        TextField(
                            text: $appleID,
                            prompt: Text("itorah.credentials.appleIDPlaceholder", bundle: .module)
                        ) {
                            Text("itorah.credentials.appleIDPlaceholder", bundle: .module)
                        }
                        .keyboardType(.emailAddress)
                        .textContentType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                        SecureField(
                            text: $appPassword,
                            prompt: Text("itorah.credentials.appPasswordPlaceholder", bundle: .module)
                        ) {
                            Text("itorah.credentials.appPasswordPlaceholder", bundle: .module)
                        }
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    } else {
                        SecureField(
                            text: $apiToken,
                            prompt: Text(
                                target.credentialKind == "bot_token"
                                    ? "itorah.credentials.botTokenPlaceholder"
                                    : "itorah.credentials.apiTokenPlaceholder",
                                bundle: .module
                            )
                        ) {
                            Text("itorah.credentials.apiTokenPlaceholder", bundle: .module)
                        }
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    }
                }

                if let helpURL = target.helpURL {
                    Section {
                        Link(destination: helpURL) {
                            Label(
                                isICloud ? "itorah.credentials.openApplePortal" : "itorah.credentials.openTokenPortal",
                                systemImage: "arrow.up.right.square"
                            )
                        }
                    }
                }

                if let errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }

                Section {
                    Button {
                        Task { await submit() }
                    } label: {
                        HStack {
                            Spacer()
                            if isSubmitting {
                                ProgressView()
                            } else {
                                Text("itorah.credentials.verifyAndConnect", bundle: .module)
                                    .font(.headline)
                            }
                            Spacer()
                        }
                    }
                    .disabled(!canSubmit)
                }
            }
            .navigationTitle(target.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Text("itorah.common.close", bundle: .module)
                    }
                }
            }
            .onAppear {
                if isICloud, appleID.isEmpty,
                   let u = store.activeAccount?.username, u.contains("@") {
                    appleID = u
                }
            }
        }
    }

    private func submit() async {
        errorMessage = nil
        isSubmitting = true
        defer { isSubmitting = false }
        do {
            try await store.connectCredentialsProvider(
                target.providerID,
                appleID: isICloud ? appleID.trimmingCharacters(in: .whitespacesAndNewlines) : nil,
                appPassword: isICloud ? appPassword.trimmingCharacters(in: .whitespacesAndNewlines) : nil,
                apiToken: isICloud ? nil : apiToken.trimmingCharacters(in: .whitespacesAndNewlines),
                bundle: target.bundle
            )
            dismiss()
            onConnected(target.title)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
