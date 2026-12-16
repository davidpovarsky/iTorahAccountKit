import iTorahAccountKit
import SwiftUI
import UIKit

/// Native Apple-Settings-style AI Agents & MCP Connection screen:
/// - Clean Placard explaining automatic OAuth 2.1 connection (zero manual tokens).
/// - 1-tap copy MCP server URLs (`https://mcp.itorah.pp.ua/<slug>`).
/// - Live list of authorized AI agents/apps with 1-tap revoke (modeled on Apple's "Apps & Websites").
@MainActor
public struct ITorahMCPHubView: View {
    @ObservedObject private var store: ITorahAccountStore
    @State private var copiedSlug: String?
    @State private var showMoreServers = false
    @State private var confirmRevoke: ITorahAuthorizedClient?
    @State private var revokingID: String?
    @State private var copyHaptic = 0
    @State private var errorMessage: String?

    public init(store: ITorahAccountStore = .shared) {
        self.store = store
    }

    private static let fallbackEndpoints: [ITorahMCPEndpoint] = [
        ITorahMCPEndpoint(id: "smcp", slug: "smcp", url: "https://mcp.itorah.pp.ua/smcp", title: "Shortcuts MCP", description: "", primary: true),
        ITorahMCPEndpoint(id: "conduit", slug: "conduit", url: "https://mcp.itorah.pp.ua/conduit", title: "iTorah Conduit", description: "", primary: true),
        ITorahMCPEndpoint(id: "push", slug: "push", url: "https://mcp.itorah.pp.ua/push", title: "iTorah Push", description: "", primary: true),
        ITorahMCPEndpoint(id: "transit", slug: "transit", url: "https://mcp.itorah.pp.ua/transit", title: "Israel Transit", description: "", primary: true),
        ITorahMCPEndpoint(id: "hub-lykta", slug: "lykta", url: "https://mcp.itorah.pp.ua/lykta", title: "Lykta", description: "", primary: false),
        ITorahMCPEndpoint(id: "lumen", slug: "lumen", url: "https://mcp.itorah.pp.ua/lumen", title: "Lumen", description: "", primary: false),
        ITorahMCPEndpoint(id: "gsd", slug: "gsd", url: "https://mcp.itorah.pp.ua/gsd", title: "GSD", description: "", primary: false),
        ITorahMCPEndpoint(id: "lorvex", slug: "lorvex", url: "https://mcp.itorah.pp.ua/lorvex", title: "Lorvex", description: "", primary: false),
    ]

    private var endpoints: [ITorahMCPEndpoint] {
        store.mcpEndpoints.isEmpty ? Self.fallbackEndpoints : store.mcpEndpoints
    }

    private var primaryEndpoints: [ITorahMCPEndpoint] {
        let preferred = ["smcp", "conduit", "push", "transit"]
        let list = endpoints.filter { preferred.contains($0.slug) }
        return list.sorted { (preferred.firstIndex(of: $0.slug) ?? 99) < (preferred.firstIndex(of: $1.slug) ?? 99) }
    }

    private var secondaryEndpoints: [ITorahMCPEndpoint] {
        let preferred = Set(["smcp", "conduit", "push", "transit"])
        return endpoints.filter { !preferred.contains($0.slug) }
    }

    public var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [.purple, .indigo],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 56, height: 56)
                        Image(systemName: "sparkles")
                            .font(.system(size: 27, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    .padding(.top, 4)

                    Text("itorah.mcp.title", bundle: .module)
                        .font(.title2.bold())

                    Text("itorah.mcp.placardBody", bundle: .module)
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

            Section {
                ForEach(primaryEndpoints) { ep in
                    endpointRow(ep)
                }
            } header: {
                Text("itorah.mcp.section.primary", bundle: .module)
            } footer: {
                Text("itorah.mcp.section.primaryFooter", bundle: .module)
            }

            if !secondaryEndpoints.isEmpty {
                Section {
                    DisclosureGroup(isExpanded: $showMoreServers) {
                        ForEach(secondaryEndpoints) { ep in
                            endpointRow(ep)
                        }
                    } label: {
                        Text("itorah.mcp.section.moreServers", bundle: .module)
                            .font(.body)
                    }
                }
            }

            Section {
                if !store.isSignedIn {
                    Text("itorah.mcp.agents.signInPrompt", bundle: .module)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else if store.authorizedClients.isEmpty {
                    Text("itorah.mcp.agents.empty", bundle: .module)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(store.authorizedClients) { client in
                        agentRow(client)
                    }
                }
            } header: {
                Text("itorah.mcp.section.agents", bundle: .module)
            } footer: {
                Text("itorah.mcp.section.agentsFooter", bundle: .module)
            }
        }
        .navigationTitle(Text("itorah.mcp.title", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.success, trigger: copyHaptic)
        .refreshable {
            await store.refreshConnections()
        }
        .task {
            await store.refreshConnections()
        }
        .confirmationDialog(
            Text("itorah.mcp.revokeConfirmTitle", bundle: .module),
            isPresented: Binding(
                get: { confirmRevoke != nil },
                set: { if !$0 { confirmRevoke = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let target = confirmRevoke {
                Button(role: .destructive) {
                    Task { await revoke(target) }
                } label: {
                    Text("itorah.mcp.revokeAction", bundle: .module)
                }
            }
            Button(role: .cancel) {} label: {
                Text("itorah.common.close", bundle: .module)
            }
        }
    }

    private func endpointRow(_ ep: ITorahMCPEndpoint) -> some View {
        let isCopied = copiedSlug == ep.slug
        return HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(tintForSlug(ep.slug))
                    .frame(width: 32, height: 32)
                Image(systemName: iconForSlug(ep.slug))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(localizedName(for: ep))
                    .font(.body.weight(.medium))
                Text(ep.url)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .environment(\.layoutDirection, .leftToRight)
            }

            Spacer(minLength: 8)

            Button {
                UIPasteboard.general.string = ep.url
                copyHaptic += 1
                withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                    copiedSlug = ep.slug
                }
                Task {
                    try? await Task.sleep(nanoseconds: 1_800_000_000)
                    if copiedSlug == ep.slug {
                        withAnimation { copiedSlug = nil }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                        .font(.caption.weight(.semibold))
                    Text(isCopied ? "itorah.mcp.copied" : "itorah.mcp.copy", bundle: .module)
                        .font(.caption.weight(.semibold))
                }
            }
            .buttonStyle(.bordered)
            .tint(isCopied ? .green : .indigo)
            .controlSize(.small)
        }
        .padding(.vertical, 3)
    }

    private func agentRow(_ client: ITorahAuthorizedClient) -> some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.indigo.opacity(0.14))
                    .frame(width: 32, height: 32)
                Image(systemName: "cpu")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.indigo)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(client.name)
                    .font(.body.weight(.medium))
                Text(client.service.uppercased())
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            if revokingID == client.id {
                ProgressView()
            } else {
                Button(role: .destructive) {
                    confirmRevoke = client
                } label: {
                    Text("itorah.mcp.revoke", bundle: .module)
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .padding(.vertical, 2)
    }

    private func revoke(_ client: ITorahAuthorizedClient) async {
        errorMessage = nil
        revokingID = client.id
        defer { revokingID = nil }
        do {
            try await store.revokeAuthorizedClient(client.id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func localizedName(for ep: ITorahMCPEndpoint) -> String {
        let key = "itorah.mcp.srv.\(ep.slug)"
        let val = NSLocalizedString(key, bundle: .module, comment: "")
        return val == key ? ep.title : val
    }

    private func iconForSlug(_ slug: String) -> String {
        switch slug {
        case "smcp": return "square.stack.3d.up.fill"
        case "conduit": return "iphone.gen3.radiowaves.left.and.right"
        case "push", "notify": return "bell.badge.fill"
        case "transit", "lykta": return "tram.fill"
        case "lumen": return "sun.max.fill"
        case "gsd": return "checklist"
        default: return "network"
        }
    }

    private func tintForSlug(_ slug: String) -> Color {
        switch slug {
        case "smcp": return .indigo
        case "conduit": return .blue
        case "push", "notify": return .red
        case "transit", "lykta": return .green
        case "lumen": return .orange
        case "gsd": return .teal
        default: return .purple
        }
    }
}
