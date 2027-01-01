import EnglobeDCore
import IPTVKit
import SwiftUI

extension SettingsView {
    /// Une rangée fournisseur IPTV ≥ 66 pt : menu d’actions (activer, monter, descendre, modifier, supprimer).
    @ViewBuilder
    func iptvProviderRow(_ provider: IPTVProvider, index: Int, total: Int) -> some View {
        IPTVProviderSettingsRow(
            provider: provider,
            index: index,
            total: total,
            onChanged: {
                iptvProviders = IPTVProviderStore.providers
                IPTVStore.shared.providersChanged()
            },
            onEdit: {
                editingIPTVProviderId = provider.id
                presentation = .pairingIPTV
            }
        )
    }

    /// Réglage global `iptv.streamFormat` (défaut auto = MPEG-TS, repli HLS une fois).
    @ViewBuilder
    func iptvStreamFormatRow() -> some View {
        IPTVStreamFormatSetting(helpModel: helpModel)
    }

    /// User-Agent HTTP optionnel pour les chaînes IPTV (vide = défaut moteur).
    @ViewBuilder
    func iptvUserAgentRow() -> some View {
        IPTVUserAgentSetting(helpModel: helpModel)
    }

    @ViewBuilder var iptvSettings: some View {
        section(L("Providers"), note: L("Multiple Xtream / M3U providers: channels and live playback from Live TV. One failure does not affect the others.")) {
            fact(
                L("IPTV"),
                iptvProviders.isEmpty
                    ? L("Not configured")
                    : L("%ld providers", iptvProviders.count)
            )
            row(L("Add an IPTV provider (QR)"), value: "") {
                editingIPTVProviderId = nil
                presentation = .pairingIPTV
            }
            ForEach(Array(iptvProviders.enumerated()), id: \.element.id) { index, provider in
                iptvProviderRow(provider, index: index, total: iptvProviders.count)
            }
            if !iptvProviders.isEmpty {
                ListRow(title: L("Clear all (IPTV)")) {
                    IPTVProviderStore.providers = []
                    iptvProviders = []
                    IPTVStore.shared.providersChanged()
                }
            }
            row(L("Diagnostic log"), value: "") { presentation = .iptvJournal }
        }
        section(L("Play"), note: nil) {
            iptvStreamFormatRow()
            iptvUserAgentRow()
            iptvStabilityRow()
        }
    }

    @ViewBuilder
    func iptvStabilityRow() -> some View {
        let raw = prefs.text("iptv.liveStability", LiveStabilityProfile.balanced.rawValue)
        let profile = LiveStabilityProfile(rawValue: raw) ?? .balanced
        row(
            L("Live stability"),
            value: iptvStabilityLabel(profile),
            help: SettingsHelpModel.copy("iptv.liveStability")
        ) {
            chooser = Chooser(
                title: L("Live stability"),
                options: [
                    (L("Fast"), LiveStabilityProfile.fast.rawValue),
                    (L("Balanced"), LiveStabilityProfile.balanced.rawValue),
                    (L("Stable"), LiveStabilityProfile.stable.rawValue),
                ],
                current: profile.rawValue
            ) { picked in
                prefs.set("iptv.liveStability", picked, fallback: LiveStabilityProfile.balanced.rawValue)
            }
        }
    }

    private func iptvStabilityLabel(_ profile: LiveStabilityProfile) -> String {
        switch profile {
        case .fast: return L("Fast")
        case .balanced: return L("Balanced")
        case .stable: return L("Stable")
        }
    }
}

/// Rangée unique focalisable ≥ 66 pt + menu d’actions.
private struct IPTVProviderSettingsRow: View {
    let provider: IPTVProvider
    let index: Int
    let total: Int
    let onChanged: () -> Void
    let onEdit: () -> Void

    @State private var confirmDelete = false

    var body: some View {
        VStack(alignment: .leading, spacing: EnglobedDesign.space8) {
            Menu {
                Button(provider.isEnabled ? L("Disable") : L("Enable")) {
                    IPTVProviderStore.setEnabled(id: provider.id, enabled: !provider.isEnabled)
                    onChanged()
                }
                Button(L("Move up")) {
                    IPTVProviderStore.move(id: provider.id, by: -1)
                    onChanged()
                }
                .disabled(index == 0)
                Button(L("Move down")) {
                    IPTVProviderStore.move(id: provider.id, by: 1)
                    onChanged()
                }
                .disabled(index >= total - 1)
                Button(L("Edit")) { onEdit() }
                Button(L("Delete"), role: .destructive) { confirmDelete = true }
            } label: {
                Focused(content: { focused in
                    HStack(spacing: EnglobedDesign.space16) {
                        VStack(alignment: .leading, spacing: EnglobedDesign.space8) {
                            Text(provider.name)
                                .font(EnglobedDesign.font(.body, .medium))
                                .foregroundStyle(focused ? EnglobedDesign.ink : EnglobedDesign.primaryText)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(provider.credentials.kind == .xtream ? "Xtream" : "M3U")
                                .font(EnglobedDesign.font(.caption1))
                                .foregroundStyle(focused ? EnglobedDesign.ink : EnglobedDesign.tertiaryText)
                                .lineLimit(1)
                            Text(provider.isEnabled ? L("On") : L("Off"))
                                .font(EnglobedDesign.font(.caption1, .semibold))
                                .foregroundStyle(
                                    focused
                                        ? EnglobedDesign.ink
                                        : (provider.isEnabled ? EnglobedDesign.accent : EnglobedDesign.tertiaryText)
                                )
                        }
                        Spacer(minLength: EnglobedDesign.space8)
                        Image(systemName: "ellipsis.circle")
                            .font(EnglobedDesign.icon(32, .medium))
                            .foregroundStyle(focused ? EnglobedDesign.ink : EnglobedDesign.secondaryText)
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal, EnglobedDesign.space24)
                    .frame(maxWidth: .infinity, minHeight: 88, alignment: .leading)
                    .contentShape(Rectangle())
                })
            }
            .buttonStyle(
                RefonteCommandButtonStyle(
                    shape: .rounded(EnglobedDesign.thumbnailRadius),
                    appearance: .plain
                )
            )
            .accessibilityLabel(
                Text("\(provider.name), \(provider.isEnabled ? L("On") : L("Off"))")
            )

            IPTVProviderAccountFacts(provider: provider)
                .padding(.horizontal, EnglobedDesign.space24)
                .padding(.bottom, EnglobedDesign.space8)
        }
        .alert(L("Delete this provider?"), isPresented: $confirmDelete) {
            Button(L("Cancel"), role: .cancel) {}
            Button(L("Delete"), role: .destructive) {
                IPTVProviderStore.remove(id: provider.id)
                onChanged()
            }
        } message: {
            Text(L("This provider's channels will disappear from the catalog."))
        }
    }
}

private struct IPTVStreamFormatSetting: View {
    var helpModel: SettingsHelpModel
    @State private var focused = false
    @State private var format = IPTVStreamFormatPreference.current

    var body: some View {
        VStack(alignment: .leading, spacing: EnglobedDesign.space16) {
            Text(L("Stream format"))
                .font(EnglobedDesign.font(.body, .medium))
                .foregroundStyle(EnglobedDesign.primaryText)
            SectionPills(
                items: [
                    SectionPills.Item(id: IPTVStreamFormat.auto.rawValue, title: L("Auto")),
                    SectionPills.Item(id: IPTVStreamFormat.ts.rawValue, title: L("MPEG-TS")),
                    SectionPills.Item(id: IPTVStreamFormat.hls.rawValue, title: L("HLS")),
                ],
                selectedID: format.rawValue,
                onFocusChange: { _, isFocused in
                    focused = isFocused
                    reportHelp(focused: isFocused)
                },
                onSelect: { rawValue in
                    guard let picked = IPTVStreamFormat(rawValue: rawValue) else { return }
                    format = picked
                }
            )
            .accessibilityLabel(Text(L("Stream format")))
        }
        .padding(.horizontal, EnglobedDesign.space24)
        .padding(.vertical, EnglobedDesign.space16)
        .onChange(of: format) { _, newValue in
            IPTVStreamFormatPreference.current = newValue
            reportHelp(focused: focused)
        }
    }

    private func reportHelp(focused: Bool) {
        guard let help = SettingsHelpModel.copy("iptv.streamFormat") else { return }
        helpModel.report(focused: focused, help: help, value: formatLabel)
    }

    private var formatLabel: String {
        switch format {
        case .auto: return L("Auto")
        case .ts: return L("MPEG-TS")
        case .hls: return L("HLS")
        }
    }
}

/// Champ texte optionnel. Vide = aucun en-tête User-Agent ajouté.
private struct IPTVUserAgentSetting: View {
    @Environment(Preferences.self) private var prefs
    var helpModel: SettingsHelpModel
    @FocusState private var focused: Bool
    @State private var agent = ""

    var body: some View {
        VStack(alignment: .leading, spacing: EnglobedDesign.space16) {
            Text(L("User-Agent IPTV"))
                .font(EnglobedDesign.font(.body, .medium))
                .foregroundStyle(EnglobedDesign.primaryText)
            TextField(L("User-Agent (optional)"), text: $agent)
                .font(EnglobedDesign.font(.body))
                .foregroundStyle(EnglobedDesign.primaryText)
                .focused($focused)
        }
        .padding(.horizontal, EnglobedDesign.space24)
        .padding(.vertical, EnglobedDesign.space16)
        .task(id: "iptv-user-agent") {
            agent = prefs.text("iptv.userAgent", "")
        }
        .onChange(of: agent) { _, newValue in
            prefs.set("iptv.userAgent", newValue.isEmpty ? nil : newValue, fallback: "")
            reportHelp(focused: focused)
        }
        .onChange(of: focused) { _, on in
            reportHelp(focused: on)
        }
    }

    private func reportHelp(focused: Bool) {
        guard let help = SettingsHelpModel.copy("iptv.userAgent") else { return }
        let shown = agent.trimmingCharacters(in: .whitespacesAndNewlines)
        helpModel.report(focused: focused, help: help, value: shown.isEmpty ? L("Player default") : shown)
    }
}

/// Expiry / max conn / status — se rafraîchit avec `catalogRevision` du store.
private struct IPTVProviderAccountFacts: View {
    @Bindable private var iptv = IPTVStore.shared
    let provider: IPTVProvider
    @State private var breakerOpen = false

    private static let expiryFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = .autoupdatingCurrent
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter
    }()

    var body: some View {
        let _ = iptv.catalogRevision
        let status = iptv.accountStatus(for: provider.id)
        let maxConn = iptv.maxConnections(for: provider.id)
        let error = iptv.providerErrors[provider.id]
        let channels = iptv.channelCount(for: provider.id)

        VStack(alignment: .leading, spacing: EnglobedDesign.space8) {
            Text(L("%ld channels", channels))
                .font(EnglobedDesign.font(.caption1))
                .foregroundStyle(EnglobedDesign.tertiaryText)
            Text(breakerOpen ? L("Circuit breaker: open") : L("Circuit breaker: ready"))
                .font(EnglobedDesign.font(.caption1))
                .foregroundStyle(breakerOpen ? EnglobedDesign.accent : EnglobedDesign.tertiaryText)
            if provider.credentials.kind == .xtream {
                if let maxConn {
                    Text(L("Max connections: %ld", maxConn))
                        .font(EnglobedDesign.font(.caption1))
                        .foregroundStyle(EnglobedDesign.tertiaryText)
                }
                if let expires = status?.expiresAt {
                    Text(L("Expires: %@", Self.expiryFormatter.string(from: expires)))
                        .font(EnglobedDesign.font(.caption1))
                        .foregroundStyle(expires < Date() ? EnglobedDesign.error : EnglobedDesign.tertiaryText)
                } else if status != nil || maxConn != nil {
                    Text(L("Expires: —"))
                        .font(EnglobedDesign.font(.caption1))
                        .foregroundStyle(EnglobedDesign.tertiaryText)
                }
                if let accountStatus = status?.status, !accountStatus.isEmpty {
                    Text(L("Status: %@", accountStatus))
                        .font(EnglobedDesign.font(.caption1))
                        .foregroundStyle(EnglobedDesign.tertiaryText)
                }
                if let active = status?.activeConnections {
                    Text(L("Active connections: %ld", active))
                        .font(EnglobedDesign.font(.caption1))
                        .foregroundStyle(EnglobedDesign.tertiaryText)
                }
            }
            if let error, !error.isEmpty {
                Text(error)
                    .font(EnglobedDesign.font(.caption1))
                    .foregroundStyle(EnglobedDesign.error)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .task(id: iptv.catalogRevision) {
            breakerOpen = await iptv.playbackBreakerIsOpen(providerId: provider.id)
        }
    }
}

/// Journal IPTV déjà écrit par `AppLog` (tag `iptv`). Pas de page Diagnostic séparée dans ce checkout.
struct IPTVJournalPanel: View {
    let done: () -> Void

    private var text: String {
        AppLog.recent
            .split(separator: "\n", omittingEmptySubsequences: false)
            .filter { $0.contains(" iptv:") }
            .joined(separator: "\n")
    }

    var body: some View {
        SettingsPanel(done: done, usesGlass: false, maxWidth: 1200) {
            VStack(alignment: .leading, spacing: EnglobedDesign.space24) {
                HStack {
                    Text(L("Diagnostic log"))
                        .font(EnglobedDesign.font(.headline, .bold))
                        .foregroundStyle(EnglobedDesign.primaryText)
                    Spacer(minLength: 0)
                    Button(L("Close"), action: done)
                        .font(EnglobedDesign.font(.body, .semibold))
                        .padding(.horizontal, EnglobedDesign.space24)
                        .padding(.vertical, EnglobedDesign.space8)
                        .buttonStyle(RefonteCommandButtonStyle(shape: .capsule, appearance: .plain))
                }
                DiagnosticLogScroll(
                    text: text.isEmpty ? L("No IPTV log yet.") : text
                )
            }
            .frame(maxWidth: 1120, maxHeight: 760)
        }
    }
}

#if DEBUG
#Preview("Réglage fournisseur") {
    IPTVProviderSettingsRow(
        provider: IPTVProvider(
            id: "p1",
            name: "Demo Xtream",
            credentials: IPTVCredentials(
                kind: .xtream,
                baseURL: "http://example.invalid",
                username: "u",
                password: "p"
            ),
            isEnabled: true
        ),
        index: 0,
        total: 2,
        onChanged: {},
        onEdit: {}
    )
    .padding()
    .background(EnglobedDesign.background)
}
#endif
