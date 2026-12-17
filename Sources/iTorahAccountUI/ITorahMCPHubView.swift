import iTorahAccountKit
import SwiftUI
import UIKit

private struct ITorahSMCPShortcutItem: Identifiable, Decodable, Equatable, Sendable {
    let id: String
    let name: String
    let filename: String
    let downloadURL: String
    let importURL: String
    let sizeBytes: Int?

    enum CodingKeys: String, CodingKey {
        case id, name, filename
        case downloadURL = "download_url"
        case importURL = "import_url"
        case sizeBytes = "size_bytes"
    }

    var titleKey: LocalizedStringKey {
        switch id {
        case "bridge": return "itorah.mcp.smcpShortcut.bridgeTitle"
        case "sync": return "itorah.mcp.smcpShortcut.syncTitle"
        default: return LocalizedStringKey(name)
        }
    }

    var accentColors: [Color] {
        switch id {
        case "bridge":
            return [Color(red: 0.98, green: 0.31, blue: 0.54), Color(red: 0.48, green: 0.30, blue: 0.96)]
        case "sync":
            return [Color(red: 0.14, green: 0.76, blue: 0.94), Color(red: 0.14, green: 0.46, blue: 0.96)]
        default:
            return [.indigo, .purple]
        }
    }

    var badgeSymbol: String {
        switch id {
        case "bridge": return "bolt.fill"
        case "sync": return "arrow.triangle.2.circlepath"
        default: return "square.stack.3d.up.fill"
        }
    }

    static let fallback: [ITorahSMCPShortcutItem] = [
        ITorahSMCPShortcutItem(
            id: "bridge",
            name: "iTorah SMCP Bridge",
            filename: "iTorah-SMCP-Bridge.shortcut",
            downloadURL: "https://mcp.itorah.pp.ua/smcp-api/shortcuts/iTorah-SMCP-Bridge.shortcut",
            importURL: "shortcuts://import-shortcut?url=https%3A%2F%2Fmcp.itorah.pp.ua%2Fsmcp-api%2Fshortcuts%2FiTorah-SMCP-Bridge.shortcut&name=iTorah%20SMCP%20Bridge",
            sizeBytes: nil
        ),
        ITorahSMCPShortcutItem(
            id: "sync",
            name: "iTorah SMCP Sync",
            filename: "iTorah-SMCP-Sync.shortcut",
            downloadURL: "https://mcp.itorah.pp.ua/smcp-api/shortcuts/iTorah-SMCP-Sync.shortcut",
            importURL: "shortcuts://import-shortcut?url=https%3A%2F%2Fmcp.itorah.pp.ua%2Fsmcp-api%2Fshortcuts%2FiTorah-SMCP-Sync.shortcut&name=iTorah%20SMCP%20Sync",
            sizeBytes: nil
        ),
    ]
}

private struct ITorahSMCPShortcutsEnvelope: Decodable {
    let ok: Bool?
    let shortcuts: [ITorahSMCPShortcutItem]?
}

/// Native Apple-Settings-style AI Agents & MCP Connection screen:
/// - 1-tap copy MCP server URLs (`https://mcp.itorah.pp.ua/<slug>`).
/// - Animated SMCP Shortcuts installer right next to the SMCP server row (Bridge & Sync).
/// - Live list of authorized AI agents/apps with 1-tap revoke.
@MainActor
public struct ITorahMCPHubView: View {
    @ObservedObject private var store: ITorahAccountStore
    @Environment(\.openURL) private var openURL
    @State private var copiedSlug: String?
    @State private var showMoreServers = false
    @State private var showSMCPShortcuts = false
    @State private var smcpShortcuts: [ITorahSMCPShortcutItem] = ITorahSMCPShortcutItem.fallback
    @State private var installingShortcutID: String?
    @State private var installedShortcutIDs: Set<String> = []
    @State private var shortcutBounceTrigger = 0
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
                    if ep.slug == "smcp" {
                        smcpShortcutsDrawerRow
                        if showSMCPShortcuts {
                            ForEach(smcpShortcuts) { item in
                                smcpShortcutInstallRow(item)
                                    .transition(.asymmetric(
                                        insertion: .opacity.combined(with: .move(edge: .top)).combined(with: .scale(scale: 0.96, anchor: .top)),
                                        removal: .opacity
                                    ))
                            }
                        }
                    }
                }
            } header: {
                Text("itorah.mcp.section.primary", bundle: .module)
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
            }
        }
        .navigationTitle(Text("itorah.mcp.title", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.success, trigger: copyHaptic)
        .refreshable {
            await store.refreshConnections()
            await loadSMCPShortcutsCatalog()
        }
        .task {
            await store.refreshConnections()
            await loadSMCPShortcutsCatalog()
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

    private var smcpShortcutsDrawerRow: some View {
        Button {
            shortcutBounceTrigger += 1
            withAnimation(.spring(response: 0.36, dampingFraction: 0.78)) {
                showSMCPShortcuts.toggle()
            }
        } label: {
            HStack(spacing: 12) {
                ITorahShortcutsAppIcon(size: 34)
                    .scaleEffect(showSMCPShortcuts ? 1.04 : 1.0)
                    .animation(.spring(response: 0.32, dampingFraction: 0.65), value: showSMCPShortcuts)

                VStack(alignment: .leading, spacing: 2) {
                    Text("itorah.mcp.smcpShortcuts.title", bundle: .module)
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                    Text("itorah.mcp.smcpShortcuts.subtitle", bundle: .module)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 8)

                HStack(spacing: 6) {
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [Color(red: 1.00, green: 0.34, blue: 0.55), Color(red: 0.24, green: 0.56, blue: 0.98)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .symbolEffect(.bounce, value: shortcutBounceTrigger)

                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(showSMCPShortcuts ? 180 : 0))
                        .animation(.spring(response: 0.32, dampingFraction: 0.76), value: showSMCPShortcuts)
                }
            }
            .padding(.vertical, 3)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("itorah.mcp.smcpShortcutsDrawer")
    }

    private func smcpShortcutInstallRow(_ item: ITorahSMCPShortcutItem) -> some View {
        let isInstalling = installingShortcutID == item.id
        let isInstalled = installedShortcutIDs.contains(item.id)

        return HStack(spacing: 12) {
            ZStack(alignment: .bottomTrailing) {
                ITorahShortcutsAppIcon(size: 32)
                Image(systemName: item.badgeSymbol)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 15, height: 15)
                    .background(
                        Circle().fill(
                            LinearGradient(
                                colors: item.accentColors,
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    )
                    .overlay(Circle().stroke(Color(uiColor: .secondarySystemGroupedBackground), lineWidth: 1.5))
                    .offset(x: 3, y: 3)
            }
            .padding(.leading, 8)
            .environment(\.layoutDirection, .leftToRight)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.titleKey, bundle: .module)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(item.name)
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .environment(\.layoutDirection, .leftToRight)
            }

            Spacer(minLength: 8)

            Button {
                Task { await installShortcut(item) }
            } label: {
                HStack(spacing: 5) {
                    if isInstalling {
                        ProgressView()
                            .controlSize(.mini)
                            .tint(.white)
                    } else if isInstalled {
                        ITorahInlineCheckmarkBadge(animateOnAppear: true, size: 16)
                            .id("smcp-dl-check-\(item.id)")
                        Text("itorah.mcp.smcpShortcuts.installed", bundle: .module)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.green)
                    } else {
                        Image(systemName: "square.and.arrow.down")
                            .font(.caption.weight(.bold))
                        Text("itorah.mcp.smcpShortcuts.install", bundle: .module)
                            .font(.caption.weight(.semibold))
                    }
                }
                .padding(.horizontal, isInstalled ? 10 : 12)
                .padding(.vertical, 6)
                .background(
                    Group {
                        if isInstalled {
                            Capsule()
                                .fill(Color.green.opacity(0.14))
                        } else {
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: item.accentColors,
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                        }
                    }
                )
                .foregroundStyle(isInstalled ? Color.green : Color.white)
                .animation(.spring(response: 0.34, dampingFraction: 0.72), value: isInstalling)
                .animation(.spring(response: 0.34, dampingFraction: 0.72), value: isInstalled)
            }
            .buttonStyle(.plain)
            .disabled(isInstalling)
            .accessibilityIdentifier("itorah.mcp.smcpShortcut.\(item.id)")
        }
        .padding(.vertical, 3)
    }

    private func installShortcut(_ item: ITorahSMCPShortcutItem) async {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
            installingShortcutID = item.id
        }
        try? await Task.sleep(nanoseconds: 220_000_000)

        let openedViaShortcuts: Bool = await withCheckedContinuation { cont in
            if let importURL = URL(string: item.importURL),
               UIApplication.shared.canOpenURL(importURL) {
                UIApplication.shared.open(importURL, options: [:]) { ok in
                    cont.resume(returning: ok)
                }
            } else {
                cont.resume(returning: false)
            }
        }

        if !openedViaShortcuts, let fallbackURL = URL(string: item.downloadURL) {
            openURL(fallbackURL)
        }

        copyHaptic += 1
        withAnimation(.spring(response: 0.36, dampingFraction: 0.72)) {
            installingShortcutID = nil
            installedShortcutIDs.insert(item.id)
        }
    }

    private func loadSMCPShortcutsCatalog() async {
        guard let url = URL(string: "https://mcp.itorah.pp.ua/smcp-api/shortcuts") else { return }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse,
              http.statusCode == 200,
              let decoded = try? JSONDecoder().decode(ITorahSMCPShortcutsEnvelope.self, from: data),
              let list = decoded.shortcuts,
              !list.isEmpty else {
            return
        }
        smcpShortcuts = list
    }

    private func endpointRow(_ ep: ITorahMCPEndpoint) -> some View {
        let isCopied = copiedSlug == ep.slug
        return HStack(spacing: 12) {
            if ep.slug == "smcp" {
                ITorahShortcutsAppIcon(size: 34)
            } else {
                ITorahMCPServiceIcon(ep.slug, size: 34)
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
}
