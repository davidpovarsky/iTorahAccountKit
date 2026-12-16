import iTorahAccountKit
import SwiftUI

/// Drop-in circular iTorah profile button (like Google's universal profile disc across Gmail/Drive/Docs).
/// Place in any app's navigation bar toolbar in one line of code.
public struct ITorahAccountButton: View {
    @ObservedObject private var store: ITorahAccountStore
    @State private var showingSheet = false

    private let size: CGFloat
    private let onManageAccount: (() -> Void)?

    public init(
        store: ITorahAccountStore = .shared,
        size: CGFloat = 34,
        onManageAccount: (() -> Void)? = nil
    ) {
        self.store = store
        self.size = size
        self.onManageAccount = onManageAccount
    }

    public var body: some View {
        Button {
            showingSheet = true
        } label: {
            ITorahAccountAvatar(account: store.activeAccount, size: size, showStatusRing: store.isSignedIn)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("itorah.account.title", bundle: .module))
        .sheet(isPresented: $showingSheet) {
            if store.isSignedIn {
                ITorahAccountSheet(store: store, onManageAccount: onManageAccount)
            } else {
                ITorahAuthView(store: store)
            }
        }
    }
}

/// Google-style universal Account Switcher & Profile Sheet for every iTorah app.
public struct ITorahAccountSheet: View {
    @ObservedObject private var store: ITorahAccountStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var showingAddAccount = false
    @State private var switchHaptic = 0

    private let onManageAccount: (() -> Void)?

    public init(
        store: ITorahAccountStore = .shared,
        onManageAccount: (() -> Void)? = nil
    ) {
        self.store = store
        self.onManageAccount = onManageAccount
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    if let session = store.activeSession {
                        activeProfileCard(session)
                        connectedServicesQuickCard
                        accountsSwitcherCard(activeSubject: session.account.subject)
                        signOutCard(subject: session.account.subject)
                    } else {
                        Button {
                            showingAddAccount = true
                        } label: {
                            Label {
                                Text("itorah.auth.signin.title", bundle: .module)
                            } icon: {
                                Image(systemName: "person.crop.circle.badge.plus")
                            }
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.indigo)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle(Text("itorah.account.title", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Text("itorah.common.done", bundle: .module)
                            .fontWeight(.semibold)
                    }
                }
            }
            .sheet(isPresented: $showingAddAccount) {
                ITorahAuthView(store: store, initialMode: .signIn)
            }
            .sensoryFeedback(.selection, trigger: switchHaptic)
            .task {
                await store.refreshActiveProfile()
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
    }

    private func activeProfileCard(_ session: ITorahAccountSession) -> some View {
        VStack(spacing: 12) {
            ITorahAccountAvatar(account: session.account, size: 74, showStatusRing: true)

            VStack(spacing: 3) {
                Text(session.account.displayName)
                    .font(.title3.bold())
                if session.account.username != session.account.displayName {
                    Text(session.account.username)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 8) {
                statusPill(
                    icon: "checkmark.seal.fill",
                    text: "itorah.sheet.signedIn",
                    color: .indigo
                )
                if session.pushLinked {
                    statusPill(
                        icon: "bell.badge.fill",
                        text: "itorah.sheet.pushActive",
                        color: .green
                    )
                }
            }

            Button {
                if let onManageAccount {
                    dismiss()
                    onManageAccount()
                } else if let url = store.configuration.manageAccountURL {
                    dismiss()
                    openURL(url)
                }
            } label: {
                Text("itorah.sheet.manageAccount", bundle: .module)
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(
                        Capsule()
                            .stroke(Color.primary.opacity(0.22), lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22)
        .padding(.horizontal, 16)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color(uiColor: .secondarySystemGroupedBackground))
        )
    }

    private func statusPill(icon: String, text: LocalizedStringKey, color: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.caption.weight(.semibold))
            Text(text, bundle: .module)
                .font(.caption.weight(.semibold))
        }
        .foregroundStyle(color)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Capsule().fill(color.opacity(0.12)))
    }

    private func accountsSwitcherCard(activeSubject: String) -> some View {
        let others = store.savedSessions.filter { $0.account.subject != activeSubject }
        return VStack(spacing: 0) {
            ForEach(others) { other in
                Button {
                    switchHaptic += 1
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
                        store.switchAccount(to: other.account.subject)
                    }
                } label: {
                    HStack(spacing: 12) {
                        ITorahAccountAvatar(account: other.account, size: 38, showStatusRing: false)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(other.account.displayName)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                            Text(other.account.username)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "arrow.left.arrow.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
                .buttonStyle(.plain)
                Divider().padding(.leading, 64)
            }

            Button {
                showingAddAccount = true
            } label: {
                HStack(spacing: 12) {
                    Circle()
                        .fill(Color.indigo.opacity(0.12))
                        .frame(width: 38, height: 38)
                        .overlay {
                            Image(systemName: "person.badge.plus")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.indigo)
                        }
                    Text("itorah.sheet.addAccount", bundle: .module)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .buttonStyle(.plain)
        }
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(uiColor: .secondarySystemGroupedBackground))
        )
    }


    private var connectedServicesQuickCard: some View {
        NavigationLink {
            ITorahConnectedServicesView(store: store)
        } label: {
            HStack(spacing: 12) {
                Circle()
                    .fill(Color.blue.opacity(0.12))
                    .frame(width: 38, height: 38)
                    .overlay {
                        Image(systemName: "link.circle.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.blue)
                    }
                VStack(alignment: .leading, spacing: 2) {
                    Text("itorah.services.title", bundle: .module)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text("itorah.services.sheetSubtitle", bundle: .module)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.forward")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemGroupedBackground))
            )
        }
        .buttonStyle(.plain)
    }

    private func signOutCard(subject: String) -> some View {
        Button(role: .destructive) {
            Task {
                await store.signOut(subject: subject)
                if !store.isSignedIn {
                    dismiss()
                }
            }
        } label: {
            Text("itorah.sheet.signOut", bundle: .module)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
        }
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(uiColor: .secondarySystemGroupedBackground))
        )
    }
}
