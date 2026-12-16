import AuthenticationServices
import iTorahAccountKit
import SwiftUI

public enum ITorahAuthMode: String, CaseIterable, Identifiable, Sendable {
    case signIn
    case signUp

    public var id: String { rawValue }
}

/// Native iOS SwiftUI sign-in and account creation view with Apple-style animations,
/// Keychain AutoFill, haptic feedback, and full Hebrew (RTL) + English localization.
public struct ITorahAuthView: View {
    @ObservedObject private var store: ITorahAccountStore
    @Environment(\.dismiss) private var dismiss

    @State private var mode: ITorahAuthMode
    @State private var username = ""
    @State private var password = ""
    @State private var ownerPassword = ""
    @State private var showPassword = false
    @State private var showOwnerLogin = false
    @State private var errorMessage: String?
    @State private var shakeCount: CGFloat = 0
    @State private var errorHapticTrigger = 0
    @State private var successHapticTrigger = 0
    @State private var succeededAccount: ITorahAccount?
    @State private var orbBreathing = false
    @Environment(\.colorScheme) private var colorScheme
    @Namespace private var tabNamespace

    @FocusState private var focusedField: Field?
    private enum Field { case username, password, ownerPassword }

    private let onAuthenticated: ((ITorahAccountSession) -> Void)?

    public init(
        store: ITorahAccountStore = .shared,
        initialMode: ITorahAuthMode = .signIn,
        onAuthenticated: ((ITorahAccountSession) -> Void)? = nil
    ) {
        self.store = store
        self._mode = State(initialValue: initialMode)
        self.onAuthenticated = onAuthenticated
    }

    private var canSubmit: Bool {
        if showOwnerLogin {
            return !ownerPassword.isEmpty && !store.isBusy
        }
        let u = username.trimmingCharacters(in: .whitespacesAndNewlines)
        return u.count >= 3 && password.count >= 8 && !store.isBusy
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                Color(uiColor: .systemGroupedBackground)
                    .ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 22) {
                        headerEmblem
                            .padding(.top, 10)

                        if !showOwnerLogin {
                            segmentedModePicker
                        }

                        formCard
                            .modifier(ITorahShakeEffect(shakes: shakeCount))

                        if let errorMessage {
                            HStack(spacing: 8) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(.red)
                                Text(errorMessage)
                                    .font(.footnote.weight(.medium))
                                    .foregroundStyle(.red)
                                    .multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(Color.red.opacity(0.10))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .stroke(Color.red.opacity(0.24), lineWidth: 1)
                                    )
                            )
                            .transition(.move(edge: .top).combined(with: .opacity))
                        }

                        submitButton

                        if !showOwnerLogin {
                            socialProvidersSection
                        }

                        ownerToggleButton
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 28)
                    .frame(maxWidth: 460)
                    .frame(maxWidth: .infinity)
                }
                .scrollDismissesKeyboard(.interactively)

                if let account = succeededAccount {
                    ITorahAuthSuccessOverlay(
                        title: mode == .signUp ? "itorah.auth.success.created" : "itorah.auth.success.signedIn",
                        subtitle: account.displayName
                    )
                    .transition(.opacity)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.body.weight(.semibold))
                    }
                    .accessibilityLabel(Text("itorah.common.close", bundle: .module))
                }
            }
            .sensoryFeedback(.error, trigger: errorHapticTrigger)
            .sensoryFeedback(.success, trigger: successHapticTrigger)
            .onAppear {
                withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) {
                    orbBreathing = true
                }
                Task { await store.refreshProviders() }
            }
        }
    }

    private var headerEmblem: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color.indigo.opacity(0.28), Color.blue.opacity(0.0)],
                            center: .center,
                            startRadius: 8,
                            endRadius: 56
                        )
                    )
                    .frame(width: 108, height: 108)
                    .scaleEffect(orbBreathing ? 1.09 : 0.94)

                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.indigo, Color.blue],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 64, height: 64)
                    .shadow(color: Color.indigo.opacity(0.36), radius: 14, y: 8)
                    .overlay {
                        Image(systemName: store.isBusy ? "lock.rotation" : (mode == .signUp ? "person.badge.plus" : "checkmark.shield.fill"))
                            .font(.system(size: 28, weight: .semibold))
                            .foregroundStyle(.white)
                            .contentTransition(.symbolEffect(.replace))
                            .symbolEffect(.pulse, isActive: store.isBusy)
                    }
            }

            VStack(spacing: 5) {
                Text(
                    showOwnerLogin
                        ? "itorah.auth.owner.title"
                        : (mode == .signUp ? "itorah.auth.signup.title" : "itorah.auth.signin.title"),
                    bundle: .module
                )
                .font(.title2.bold())
                .contentTransition(.numericText())

                Text("itorah.auth.subtitle", bundle: .module)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
    }

    private var segmentedModePicker: some View {
        HStack(spacing: 4) {
            ForEach(ITorahAuthMode.allCases) { tab in
                let selected = mode == tab
                Button {
                    withAnimation(.spring(response: 0.36, dampingFraction: 0.82)) {
                        mode = tab
                        errorMessage = nil
                    }
                } label: {
                    Text(tab == .signIn ? "itorah.auth.tab.signIn" : "itorah.auth.tab.signUp", bundle: .module)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(selected ? .primary : .secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background {
                            if selected {
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .fill(Color(uiColor: .secondarySystemGroupedBackground))
                                    .shadow(color: .black.opacity(0.08), radius: 4, y: 1)
                                    .matchedGeometryEffect(id: "authTabIndicator", in: tabNamespace)
                            }
                        }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.primary.opacity(0.06))
        )
    }

    private var formCard: some View {
        VStack(spacing: 14) {
            if showOwnerLogin {
                fieldContainer(focused: focusedField == .ownerPassword) {
                    Image(systemName: "key.fill")
                        .foregroundStyle(.secondary)
                    SecureField(
                        text: $ownerPassword,
                        prompt: Text("itorah.auth.owner.passwordPlaceholder", bundle: .module)
                    ) {
                        Text("itorah.auth.owner.passwordPlaceholder", bundle: .module)
                    }
                    .textContentType(.password)
                    .focused($focusedField, equals: .ownerPassword)
                    .submitLabel(.go)
                    .onSubmit { Task { await submit() } }
                }
            } else {
                fieldContainer(focused: focusedField == .username) {
                    Image(systemName: "envelope.fill")
                        .foregroundStyle(.secondary)
                    TextField(
                        text: $username,
                        prompt: Text("itorah.auth.usernamePlaceholder", bundle: .module)
                    ) {
                        Text("itorah.auth.usernamePlaceholder", bundle: .module)
                    }
                    .keyboardType(.emailAddress)
                    .textContentType(.username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($focusedField, equals: .username)
                    .submitLabel(.next)
                    .onSubmit { focusedField = .password }
                }

                fieldContainer(focused: focusedField == .password) {
                    Image(systemName: "lock.fill")
                        .foregroundStyle(.secondary)
                    Group {
                        if showPassword {
                            TextField(
                                text: $password,
                                prompt: Text(mode == .signUp ? "itorah.auth.newPasswordPlaceholder" : "itorah.auth.passwordPlaceholder", bundle: .module)
                            ) {
                                Text("itorah.auth.passwordPlaceholder", bundle: .module)
                            }
                        } else {
                            SecureField(
                                text: $password,
                                prompt: Text(mode == .signUp ? "itorah.auth.newPasswordPlaceholder" : "itorah.auth.passwordPlaceholder", bundle: .module)
                            ) {
                                Text("itorah.auth.passwordPlaceholder", bundle: .module)
                            }
                        }
                    }
                    .textContentType(mode == .signUp ? .newPassword : .password)
                    .focused($focusedField, equals: .password)
                    .submitLabel(.go)
                    .onSubmit { Task { await submit() } }

                    Button {
                        showPassword.toggle()
                    } label: {
                        Image(systemName: showPassword ? "eye.slash.fill" : "eye.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }

                if mode == .signUp {
                    HStack(spacing: 6) {
                        Image(systemName: password.count >= 8 ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(password.count >= 8 ? .green : .secondary)
                            .contentTransition(.symbolEffect(.replace))
                        Text("itorah.auth.passwordRule", bundle: .module)
                            .font(.caption)
                            .foregroundStyle(password.count >= 8 ? .primary : .secondary)
                        Spacer()
                    }
                    .padding(.horizontal, 4)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color(uiColor: .secondarySystemGroupedBackground))
                .shadow(color: .black.opacity(0.05), radius: 14, y: 6)
        )
    }

    private func fieldContainer<Content: View>(focused: Bool, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 10) {
            content()
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 50)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(uiColor: .tertiarySystemGroupedBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(focused ? Color.indigo : Color.primary.opacity(0.08), lineWidth: focused ? 1.8 : 1)
        )
        .animation(.easeOut(duration: 0.16), value: focused)
    }

    private var submitButton: some View {
        Button {
            Task { await submit() }
        } label: {
            HStack(spacing: 10) {
                if store.isBusy {
                    ProgressView()
                        .tint(.white)
                }
                Text(
                    store.isBusy
                        ? "itorah.auth.authenticating"
                        : (showOwnerLogin
                            ? "itorah.auth.owner.submit"
                            : (mode == .signUp ? "itorah.auth.signup.submit" : "itorah.auth.signin.submit")),
                    bundle: .module
                )
                .font(.headline)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: canSubmit ? [.indigo, .blue] : [.gray.opacity(0.45), .gray.opacity(0.45)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .shadow(color: canSubmit ? Color.indigo.opacity(0.32) : .clear, radius: 12, y: 6)
            )
        }
        .disabled(!canSubmit)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: store.isBusy)
        .animation(.easeOut(duration: 0.2), value: canSubmit)
    }

    private var ownerToggleButton: some View {
        Button {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
                showOwnerLogin.toggle()
                errorMessage = nil
            }
        } label: {
            Text(showOwnerLogin ? "itorah.auth.backToAccount" : "itorah.auth.owner.toggle", bundle: .module)
                .font(.footnote.weight(.medium))
                .foregroundStyle(.secondary)
        }
        .padding(.top, 2)
    }

    private func submit() async {
        focusedField = nil
        withAnimation(.easeOut(duration: 0.2)) {
            errorMessage = nil
        }
        do {
            let session: ITorahAccountSession
            if showOwnerLogin {
                session = try await store.signInAsOwner(password: ownerPassword)
            } else if mode == .signUp {
                session = try await store.signUp(username: username, password: password)
            } else {
                session = try await store.signIn(username: username, password: password)
            }
            successHapticTrigger += 1
            withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) {
                succeededAccount = session.account
            }
            try? await Task.sleep(nanoseconds: 1_050_000_000)
            onAuthenticated?(session)
            dismiss()
        } catch {
            errorHapticTrigger += 1
            withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) {
                errorMessage = error.localizedDescription
            }
            withAnimation(.easeInOut(duration: 0.42)) {
                shakeCount += 3
            }
        }
    }

    private var socialProvidersSection: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Rectangle().fill(Color.primary.opacity(0.12)).frame(height: 1)
                Text("itorah.auth.orContinueWith", bundle: .module)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .fixedSize()
                Rectangle().fill(Color.primary.opacity(0.12)).frame(height: 1)
            }
            .padding(.vertical, 4)

            SignInWithAppleButton(.continue) { request in
                request.requestedScopes = [.fullName, .email]
            } onCompletion: { result in
                Task { await handleAppleSignIn(result) }
            }
            .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
            .frame(height: 50)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

            let oauthLoginProviders = store.providers.filter { $0.supportsLogin && $0.id != "apple" && $0.configured }
            if !oauthLoginProviders.isEmpty {
                HStack(spacing: 10) {
                    ForEach(oauthLoginProviders) { provider in
                        Button {
                            Task { await handleExternalOAuthLogin(provider) }
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: provider.icon)
                                    .font(.subheadline.weight(.semibold))
                                Text(provider.localizedTitle)
                                    .font(.subheadline.weight(.semibold))
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(Color(uiColor: .secondarySystemGroupedBackground))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .stroke(Color.primary.opacity(0.12), lineWidth: 1)
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(store.isBusy)
                    }
                }
            }
        }
    }

    private func handleAppleSignIn(_ result: Result<ASAuthorization, Error>) async {
        switch result {
        case .success(let auth):
            guard let cred = auth.credential as? ASAuthorizationAppleIDCredential,
                  let tokenData = cred.identityToken,
                  let tokenString = String(data: tokenData, encoding: .utf8) else {
                triggerError(ITorahAuthError.invalidCredentials.localizedDescription)
                return
            }
            let fullName: String? = cred.fullName.flatMap {
                let s = PersonNameComponentsFormatter().string(from: $0).trimmingCharacters(in: .whitespacesAndNewlines)
                return s.isEmpty ? nil : s
            }
            do {
                let session = try await store.signInWithApple(
                    identityToken: tokenString,
                    fullName: fullName,
                    email: cred.email
                )
                await finishSuccess(session)
            } catch {
                triggerError(error.localizedDescription)
            }
        case .failure(let error):
            let ns = error as NSError
            if ns.domain == ASAuthorizationError.errorDomain && ns.code == ASAuthorizationError.canceled.rawValue {
                return
            }
            triggerError(error.localizedDescription)
        }
    }

    private func handleExternalOAuthLogin(_ provider: ITorahExternalProvider) async {
        do {
            let authURL = try await store.requestProviderAuthorizeURL(
                provider: provider.id,
                intent: "login",
                redirectURI: "itorahsettings://oauth/callback"
            )
            let callbackURL = try await ITorahOAuthSessionRunner.shared.run(url: authURL)
            if let session = await store.completeExternalOAuthCallback(callbackURL) {
                await finishSuccess(session)
            }
        } catch {
            let ns = error as NSError
            if ns.domain == ASWebAuthenticationSessionErrorDomain && ns.code == ASWebAuthenticationSessionError.canceledLogin.rawValue {
                return
            }
            triggerError(error.localizedDescription)
        }
    }

    private func finishSuccess(_ session: ITorahAccountSession) async {
        successHapticTrigger += 1
        withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) {
            succeededAccount = session.account
        }
        try? await Task.sleep(nanoseconds: 1_050_000_000)
        onAuthenticated?(session)
        dismiss()
    }

    private func triggerError(_ message: String) {
        errorHapticTrigger += 1
        withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) {
            errorMessage = message
        }
        withAnimation(.easeInOut(duration: 0.42)) {
            shakeCount += 3
        }
    }

}
