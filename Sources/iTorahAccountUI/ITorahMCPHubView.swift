import iTorahAccountKit
import SwiftUI
import UIKit

private struct ITorahSMCPShortcutItem: Identifiable, Decodable, Equatable, Sendable {
    let id: String
    let name: String
    let filename: String
    let version: String?
    let downloadURL: String
    let icloudURL: String?
    let importURL: String
    let sizeBytes: Int?

    enum CodingKeys: String, CodingKey {
        case id, name, filename, version
        case downloadURL = "download_url"
        case icloudURL = "icloud_url"
        case importURL = "import_url"
        case sizeBytes = "size_bytes"
    }

    static let fallback = ITorahSMCPShortcutItem(
        id: "unified",
        name: "iTorah SMCP",
        filename: "iTorah-SMCP.shortcut",
        version: "2.1",
        downloadURL: "https://mcp.itorah.pp.ua/smcp-api/shortcuts/iTorah-SMCP.shortcut",
        icloudURL: nil,
        importURL: "https://mcp.itorah.pp.ua/smcp-api/shortcuts/iTorah-SMCP.shortcut",
        sizeBytes: nil
    )
}

private struct ITorahSMCPShortcutsEnvelope: Decodable {
    let ok: Bool?
    let shortcuts: [ITorahSMCPShortcutItem]?
}

private struct ITorahSMCPCatalogCounts: Decodable {
    let serverCount: Int?
    let toolCount: Int?

    enum CodingKeys: String, CodingKey {
        case serverCount = "server_count"
        case toolCount = "tool_count"
    }

    static func load(token: String) async throws -> Self {
        let url = URL(string: "https://mcp.itorah.pp.ua/smcp-api/shortcut-status")!
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(Self.self, from: data)
    }
}

@MainActor
private func smcpRegisteredSubject(for store: ITorahAccountStore) -> String? {
    guard let subject = store.activeSession?.id,
          let defaults = UserDefaults(suiteName: store.configuration.appGroupID),
          ITorahSMCPDeviceRegistration.load(subject: subject, from: defaults) != nil else {
        return nil
    }
    return subject
}

/// Native Apple-Settings-style AI Agents & MCP Connection screen:
/// - 1-tap copy MCP server URLs (`https://mcp.itorah.pp.ua/<slug>`).
/// - Tapping "Shortcuts MCP" opens the embedded SMCP detail screen with unified shortcut install & real AppIntent-verified status.
/// - Live list of authorized AI agents/apps with 1-tap revoke.
@MainActor
public struct ITorahMCPHubView: View {
    @ObservedObject private var store: ITorahAccountStore
    @State private var copiedSlug: String?
    @State private var showMoreServers = false
    @State private var registeredSubject: String?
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
                    if ep.slug == "smcp" {
                        NavigationLink {
                            ITorahSMCPDetailView(store: store, endpoint: ep)
                        } label: {
                            smcpEndpointRow(ep)
                        }
                        .accessibilityIdentifier("itorah.mcp.smcpRow")
                    } else {
                        endpointRow(ep)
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
            refreshDeviceRegistration()
        }
        .task(id: store.activeSession?.id) {
            refreshDeviceRegistration()
            await store.refreshConnections()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            refreshDeviceRegistration()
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

    private func smcpEndpointRow(_ ep: ITorahMCPEndpoint) -> some View {
        let isInstalled = registeredSubject != nil && registeredSubject == store.activeSession?.id
        return HStack(spacing: 12) {
            ITorahShortcutsAppIcon(size: 34)

            VStack(alignment: .leading, spacing: 2) {
                Text(localizedName(for: ep), bundle: .module)
                    .font(.body.weight(.medium))
                Text(ep.url)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .environment(\.layoutDirection, .leftToRight)
            }

            Spacer(minLength: 8)

            if isInstalled {
                HStack(spacing: 4) {
                    ITorahInlineCheckmarkBadge(animateOnAppear: false, size: 15)
                    Text("itorah.mcp.smcpDetail.registered", bundle: .module)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.green)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Capsule().fill(Color.green.opacity(0.14)))
            }
        }
        .padding(.vertical, 3)
    }

    private func endpointRow(_ ep: ITorahMCPEndpoint) -> some View {
        let isCopied = copiedSlug == ep.slug
        return HStack(spacing: 12) {
            ITorahMCPServiceIcon(ep.slug, size: 34)

            VStack(alignment: .leading, spacing: 2) {
                Text(localizedName(for: ep), bundle: .module)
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
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                    copiedSlug = ep.slug
                }
                Task {
                    try? await Task.sleep(nanoseconds: 1_800_000_000)
                    if copiedSlug == ep.slug {
                        withAnimation(.easeOut(duration: 0.2)) {
                            copiedSlug = nil
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                        .font(.caption.weight(.semibold))
                    Text(isCopied ? "itorah.mcp.copied" : "itorah.mcp.copy", bundle: .module)
                        .font(.caption.weight(.semibold))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    Capsule()
                        .fill(isCopied ? Color.green.opacity(0.16) : Color.indigo.opacity(0.12))
                )
                .foregroundStyle(isCopied ? Color.green : Color.indigo)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 3)
    }

    private func agentRow(_ client: ITorahAuthorizedClient) -> some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color.indigo.opacity(0.12))
                    .frame(width: 34, height: 34)
                Image(systemName: "sparkles")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.indigo)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(client.name)
                    .font(.body.weight(.semibold))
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
        .padding(.vertical, 3)
    }

    private func localizedName(for ep: ITorahMCPEndpoint) -> LocalizedStringKey {
        switch ep.slug {
        case "smcp": return "itorah.mcp.srv.smcp"
        case "conduit": return "itorah.mcp.srv.conduit"
        case "push": return "itorah.mcp.srv.push"
        case "transit": return "itorah.mcp.srv.transit"
        case "lykta": return "itorah.mcp.srv.lykta"
        case "lumen": return "itorah.mcp.srv.lumen"
        case "gsd": return "itorah.mcp.srv.gsd"
        case "lorvex": return "itorah.mcp.srv.lorvex"
        default: return LocalizedStringKey(ep.title)
        }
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

    private func refreshDeviceRegistration() {
        registeredSubject = smcpRegisteredSubject(for: store)
    }
}

/// Embedded Shortcuts MCP detail screen reached directly from the "Shortcuts MCP" row:
/// - Copy MCP URL (`https://mcp.itorah.pp.ua/smcp`).
/// - Install the single unified `iTorah SMCP` shortcut via native iOS Share/Open-in-Shortcuts (or iCloud link if configured).
/// - Shows registration from the current device separately from the account's server catalog.
@MainActor
private struct ITorahSMCPDetailView: View {
    @ObservedObject var store: ITorahAccountStore
    let endpoint: ITorahMCPEndpoint

    @State private var shortcutItem: ITorahSMCPShortcutItem = .fallback
    @State private var registeredSubject: String?
    @State private var catalogSnapshot: (token: String, counts: ITorahSMCPCatalogCounts)?
    @State private var catalogRequestID: UUID?
    @State private var triggerRequestID: UUID?
    @State private var isDownloading = false
    @State private var triggerNotice: String?
    @State private var copiedURL = false
    @State private var shareFileURL: URL?
    @State private var errorMessage: String?
    @State private var hapticTrigger = 0

    private var isInstalled: Bool {
        registeredSubject != nil && registeredSubject == store.activeSession?.id
    }

    private var catalogCounts: ITorahSMCPCatalogCounts? {
        guard let catalogSnapshot, catalogSnapshot.token == store.activeSession?.sessionToken else {
            return nil
        }
        return catalogSnapshot.counts
    }

    private var isTriggering: Bool { triggerRequestID != nil }

    var body: some View {
        List {
            if let errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }

            Section {
                HStack(spacing: 12) {
                    ITorahShortcutsAppIcon(size: 36)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("itorah.mcp.srv.smcp", bundle: .module)
                            .font(.body.weight(.semibold))
                        Text(endpoint.url)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .environment(\.layoutDirection, .leftToRight)
                    }
                    Spacer(minLength: 8)
                    Button {
                        UIPasteboard.general.string = endpoint.url
                        hapticTrigger += 1
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                            copiedURL = true
                        }
                        Task {
                            try? await Task.sleep(nanoseconds: 1_800_000_000)
                            withAnimation(.easeOut(duration: 0.2)) {
                                copiedURL = false
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: copiedURL ? "checkmark" : "doc.on.doc")
                                .font(.caption.weight(.semibold))
                            Text(copiedURL ? "itorah.mcp.copied" : "itorah.mcp.copy", bundle: .module)
                                .font(.caption.weight(.semibold))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(copiedURL ? Color.green.opacity(0.16) : Color.indigo.opacity(0.12)))
                        .foregroundStyle(copiedURL ? Color.green : Color.indigo)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.vertical, 3)
            } header: {
                Text("itorah.mcp.smcpDetail.endpointHeader", bundle: .module)
            }

            Section {
                HStack(spacing: 12) {
                    ITorahShortcutsAppIcon(size: 38)

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(shortcutItem.name)
                                .font(.body.weight(.semibold))
                            if isInstalled {
                                ITorahInlineCheckmarkBadge(animateOnAppear: true, size: 17)
                                    .id("smcp-verified-check")
                            }
                        }
                        Text(
                            isInstalled
                                ? "itorah.mcp.smcpDetail.installedSubtitle"
                                : "itorah.mcp.smcpDetail.notInstalledSubtitle",
                            bundle: .module
                        )
                        .font(.caption)
                        .foregroundStyle(isInstalled ? Color.green : Color.secondary)
                    }

                    Spacer(minLength: 8)

                    Button {
                        Task { await installUnifiedShortcut() }
                    } label: {
                        HStack(spacing: 5) {
                            if isDownloading {
                                ProgressView()
                                    .controlSize(.mini)
                                    .tint(isInstalled ? .indigo : .white)
                            } else {
                                Image(systemName: isInstalled ? "arrow.clockwise" : "square.and.arrow.down")
                                    .font(.caption.weight(.bold))
                                Text(
                                    isInstalled
                                        ? "itorah.mcp.smcpDetail.reinstall"
                                        : "itorah.mcp.smcpShortcuts.install",
                                    bundle: .module
                                )
                                .font(.caption.weight(.semibold))
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(
                            Group {
                                if isInstalled {
                                    Capsule().fill(Color.indigo.opacity(0.12))
                                } else {
                                    Capsule().fill(
                                        LinearGradient(
                                            colors: [Color(red: 0.98, green: 0.31, blue: 0.54), Color(red: 0.36, green: 0.42, blue: 0.96)],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                                }
                            }
                        )
                        .foregroundStyle(isInstalled ? Color.indigo : Color.white)
                    }
                    .buttonStyle(.plain)
                    .disabled(isDownloading)
                    .accessibilityIdentifier("itorah.mcp.smcpShortcut.unified")
                }
                .padding(.vertical, 4)

                if let servers = catalogCounts?.serverCount {
                    LabeledContent {
                        Text(servers, format: .number)
                    } label: {
                        Text("itorah.mcp.smcpDetail.catalogServers", bundle: .module)
                    }
                }
                if let tools = catalogCounts?.toolCount {
                    LabeledContent {
                        Text(tools, format: .number)
                    } label: {
                        Text("itorah.mcp.smcpDetail.catalogTools", bundle: .module)
                    }
                }

                Button {
                    Task { await triggerViaSilentPush() }
                } label: {
                    HStack(spacing: 10) {
                        if isTriggering {
                            ProgressView()
                                .controlSize(.small)
                                .tint(.indigo)
                        } else {
                            Image(systemName: "bell.badge.waveform.fill")
                                .foregroundStyle(.indigo)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(
                                isTriggering
                                    ? "itorah.mcp.smcpDetail.triggering"
                                    : "itorah.mcp.smcpDetail.requestSync",
                                bundle: .module
                            )
                            if let triggerNotice {
                                Text(triggerNotice)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .disabled(isTriggering || !store.isSignedIn)
                .accessibilityIdentifier("itorah.mcp.smcpShortcut.runNow")

                Button {
                    Task { await openShortcut() }
                } label: {
                    Label {
                        Text("itorah.mcp.smcpDetail.runInShortcuts", bundle: .module)
                    } icon: {
                        Image(systemName: "arrow.up.forward.app")
                    }
                }
                .disabled(!store.isSignedIn)
            } header: {
                Text("itorah.mcp.smcpDetail.shortcutHeader", bundle: .module)
            } footer: {
                Text("itorah.mcp.smcpDetail.footer", bundle: .module)
            }
        }
        .navigationTitle(Text("itorah.mcp.srv.smcp", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.success, trigger: hapticTrigger)
        .refreshable {
            await refreshAll()
        }
        .task {
            await loadCatalog()
        }
        .task(id: store.activeSession?.sessionToken) {
            catalogSnapshot = nil
            triggerRequestID = nil
            triggerNotice = nil
            errorMessage = nil
            await refreshStatus()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            Task { await refreshStatus() }
        }
        .sheet(isPresented: Binding(
            get: { shareFileURL != nil },
            set: { if !$0 { shareFileURL = nil } }
        )) {
            if let fileURL = shareFileURL {
                ITorahShortcutShareSheet(fileURL: fileURL)
                    .presentationDetents([.medium, .large])
            }
        }
    }

    private func installUnifiedShortcut() async {
        errorMessage = nil
        isDownloading = true
        defer { isDownloading = false }

        // 1. If an official iCloud share link is configured on the server, open it directly (1-tap Add Shortcut).
        if let icloudRaw = shortcutItem.icloudURL,
           let icloudURL = URL(string: icloudRaw),
           icloudURL.host?.hasSuffix("icloud.com") == true {
            hapticTrigger += 1
            await UIApplication.shared.open(icloudURL)
            return
        }

        // 2. Native iOS 15–27 signed .shortcut import: download locally and hand to system Share / Open-in-Shortcuts sheet.
        guard let url = URL(string: shortcutItem.downloadURL) else {
            errorMessage = NSLocalizedString("itorah.mcp.smcpDetail.downloadFailed", bundle: .module, comment: "")
            return
        }
        do {
            var req = URLRequest(url: url)
            req.timeoutInterval = 20
            req.cachePolicy = .reloadIgnoringLocalCacheData
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse,
                  http.statusCode == 200,
                  data.count > 256 else {
                errorMessage = NSLocalizedString("itorah.mcp.smcpDetail.downloadFailed", bundle: .module, comment: "")
                return
            }
            let dest = FileManager.default.temporaryDirectory.appendingPathComponent(shortcutItem.filename)
            try? FileManager.default.removeItem(at: dest)
            try data.write(to: dest, options: .atomic)
            hapticTrigger += 1
            shareFileURL = dest
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func triggerViaSilentPush() async {
        guard let token = store.activeSession?.sessionToken, triggerRequestID == nil else { return }
        let requestID = UUID()
        errorMessage = nil
        triggerNotice = nil
        triggerRequestID = requestID
        defer {
            if triggerRequestID == requestID { triggerRequestID = nil }
        }

        do {
            try await store.triggerSMCPShortcutViaNotification()
            guard triggerRequestID == requestID, store.activeSession?.sessionToken == token else { return }
            triggerNotice = NSLocalizedString("itorah.mcp.smcpDetail.triggerSent", bundle: .module, comment: "")
        } catch {
            guard triggerRequestID == requestID, store.activeSession?.sessionToken == token else { return }
            errorMessage = error.localizedDescription
        }
    }

    private func openShortcut() async {
        errorMessage = nil
        var components = URLComponents()
        components.scheme = "shortcuts"
        components.host = "run-shortcut"
        components.queryItems = [URLQueryItem(name: "name", value: shortcutItem.name)]
        guard let url = components.url, await UIApplication.shared.open(url) else {
            errorMessage = NSLocalizedString("itorah.mcp.smcpDetail.openFailed", bundle: .module, comment: "")
            return
        }
    }

    private func refreshAll() async {
        await loadCatalog()
        await refreshStatus()
    }

    private func loadCatalog() async {
        guard let url = URL(string: "https://mcp.itorah.pp.ua/smcp-api/shortcuts") else { return }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse,
              http.statusCode == 200,
              let decoded = try? JSONDecoder().decode(ITorahSMCPShortcutsEnvelope.self, from: data),
              let first = decoded.shortcuts?.first else {
            return
        }
        shortcutItem = first
    }

    private func refreshStatus() async {
        registeredSubject = smcpRegisteredSubject(for: store)
        let requestID = UUID()
        catalogRequestID = requestID
        guard let token = store.activeSession?.sessionToken else {
            catalogSnapshot = nil
            return
        }
        let counts = try? await ITorahSMCPCatalogCounts.load(token: token)
        guard !Task.isCancelled,
              catalogRequestID == requestID,
              store.activeSession?.sessionToken == token else {
            return
        }
        catalogSnapshot = counts.map { (token, $0) }
    }
}

private struct ITorahShortcutShareSheet: UIViewControllerRepresentable {
    let fileURL: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [fileURL], applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
