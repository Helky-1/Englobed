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
        section(L("Fournisseurs"), note: L("Plusieurs fournisseurs Xtream / M3U : chaînes et lecture live depuis Live TV. Un échec n’empêche pas les autres.")) {
            fact(
                L("IPTV"),
                iptvProviders.isEmpty
                    ? L("Non configuré")
                    : L("%ld fournisseur(s)", iptvProviders.count)
            )
            row(L("Ajouter un fournisseur IPTV (QR)"), value: "") {
                editingIPTVProviderId = nil
                presentation = .pairingIPTV
            }
            ForEach(Array(iptvProviders.enumerated()), id: \.element.id) { index, provider in
                iptvProviderRow(provider, index: index, total: iptvProviders.count)
            }
            if !iptvProviders.isEmpty {
                ListRow(title: L("Tout effacer (IPTV)")) {
                    IPTVProviderStore.providers = []
                    iptvProviders = []
                    IPTVStore.shared.providersChanged()
                }
            }
            row(L("Journal de diagnostic"), value: "") { presentation = .iptvJournal }
        }
        section(L("Lecture"), note: nil) {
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
            L("Stabilité du direct"),
            value: iptvStabilityLabel(profile),
            help: SettingsHelpModel.copy("iptv.liveStability")
        ) {
            chooser = Chooser(
                title: L("Stabilité du direct"),
                options: [
                    (L("Rapide"), LiveStabilityProfile.fast.rawValue),
                    (L("Équilibré"), LiveStabilityProfile.balanced.rawValue),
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
        case .fast: return L("Rapide")
        case .balanced: return L("Équilibré")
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
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
            Menu {
                Button(provider.isEnabled ? L("Désactiver") : L("Activer")) {
                    IPTVProviderStore.setEnabled(id: provider.id, enabled: !provider.isEnabled)
                    onChanged()
                }
                Button(L("Monter")) {
                    IPTVProviderStore.move(id: provider.id, by: -1)
                    onChanged()
                }
                .disabled(index == 0)
                Button(L("Descendre")) {
                    IPTVProviderStore.move(id: provider.id, by: 1)
                    onChanged()
                }
                .disabled(index >= total - 1)
                Button(L("Modifier")) { onEdit() }
                Button(L("Supprimer"), role: .destructive) { confirmDelete = true }
            } label: {
                Focused(content: { focused in
                    HStack(spacing: EnglobedTheme.Design.space16) {
                        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
                            Text(provider.name)
                                .font(EnglobedTheme.Design.font(.body, .medium))
                                .foregroundStyle(focused ? EnglobedTheme.Design.ink : EnglobedTheme.Design.primaryText)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(provider.credentials.kind == .xtream ? "Xtream" : "M3U")
                                .font(EnglobedTheme.Design.font(.caption1))
                                .foregroundStyle(focused ? EnglobedTheme.Design.ink : EnglobedTheme.Design.tertiaryText)
                                .lineLimit(1)
                            Text(provider.isEnabled ? L("On") : L("Off"))
                                .font(EnglobedTheme.Design.font(.caption1, .semibold))
                                .foregroundStyle(
                                    focused
                                        ? EnglobedTheme.Design.ink
                                        : (provider.isEnabled ? EnglobedTheme.Design.accent : EnglobedTheme.Design.tertiaryText)
                                )
                        }
                        Spacer(minLength: EnglobedTheme.Design.space8)
                        Image(systemName: "ellipsis.circle")
                            .font(EnglobedTheme.Design.icon(32, .medium))
                            .foregroundStyle(focused ? EnglobedTheme.Design.ink : EnglobedTheme.Design.secondaryText)
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal, EnglobedTheme.Design.space24)
                    .frame(maxWidth: .infinity, minHeight: 88, alignment: .leading)
                    .contentShape(Rectangle())
                })
            }
            .buttonStyle(
                RefonteCommandButtonStyle(
                    shape: .rounded(EnglobedTheme.Design.thumbnailRadius),
                    appearance: .plain
                )
            )
            .accessibilityLabel(
                Text("\(provider.name), \(provider.isEnabled ? L("On") : L("Off"))")
            )

            IPTVProviderAccountFacts(provider: provider)
                .padding(.horizontal, EnglobedTheme.Design.space24)
                .padding(.bottom, EnglobedTheme.Design.space8)
        }
        .alert(L("Supprimer ce fournisseur ?"), isPresented: $confirmDelete) {
            Button(L("Annuler"), role: .cancel) {}
            Button(L("Supprimer"), role: .destructive) {
                IPTVProviderStore.remove(id: provider.id)
                onChanged()
            }
        } message: {
            Text(L("Les chaînes de ce fournisseur disparaîtront du catalogue."))
        }
    }
}

private struct IPTVStreamFormatSetting: View {
    var helpModel: SettingsHelpModel
    @State private var focused = false
    @State private var format = IPTVStreamFormatPreference.current

    var body: some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space16) {
            Text(L("Format du flux"))
                .font(EnglobedTheme.Design.font(.body, .medium))
                .foregroundStyle(EnglobedTheme.Design.primaryText)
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
            .accessibilityLabel(Text(L("Format du flux")))
        }
        .padding(.horizontal, EnglobedTheme.Design.space24)
        .padding(.vertical, EnglobedTheme.Design.space16)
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
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space16) {
            Text(L("User-Agent IPTV"))
                .font(EnglobedTheme.Design.font(.body, .medium))
                .foregroundStyle(EnglobedTheme.Design.primaryText)
            TextField(L("User-Agent (optionnel)"), text: $agent)
                .font(EnglobedTheme.Design.font(.body))
                .foregroundStyle(EnglobedTheme.Design.primaryText)
                .focused($focused)
        }
        .padding(.horizontal, EnglobedTheme.Design.space24)
        .padding(.vertical, EnglobedTheme.Design.space16)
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
        helpModel.report(focused: focused, help: help, value: shown.isEmpty ? L("Défaut du lecteur") : shown)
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

        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
            Text(L("%ld chaînes", channels))
                .font(EnglobedTheme.Design.font(.caption1))
                .foregroundStyle(EnglobedTheme.Design.tertiaryText)
            Text(breakerOpen ? L("Coupe-circuit : bloqué") : L("Coupe-circuit : prêt"))
                .font(EnglobedTheme.Design.font(.caption1))
                .foregroundStyle(breakerOpen ? EnglobedTheme.Design.accent : EnglobedTheme.Design.tertiaryText)
            if provider.credentials.kind == .xtream {
                if let maxConn {
                    Text(L("Max connections: %ld", maxConn))
                        .font(EnglobedTheme.Design.font(.caption1))
                        .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                }
                if let expires = status?.expiresAt {
                    Text(L("Expires: %@", Self.expiryFormatter.string(from: expires)))
                        .font(EnglobedTheme.Design.font(.caption1))
                        .foregroundStyle(expires < Date() ? EnglobedTheme.Design.error : EnglobedTheme.Design.tertiaryText)
                } else if status != nil || maxConn != nil {
                    Text(L("Expires: —"))
                        .font(EnglobedTheme.Design.font(.caption1))
                        .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                }
                if let accountStatus = status?.status, !accountStatus.isEmpty {
                    Text(L("Status: %@", accountStatus))
                        .font(EnglobedTheme.Design.font(.caption1))
                        .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                }
                if let active = status?.activeConnections {
                    Text(L("Active connections: %ld", active))
                        .font(EnglobedTheme.Design.font(.caption1))
                        .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                }
            }
            if let error, !error.isEmpty {
                Text(error)
                    .font(EnglobedTheme.Design.font(.caption1))
                    .foregroundStyle(EnglobedTheme.Design.error)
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
            VStack(alignment: .leading, spacing: EnglobedTheme.Design.space24) {
                HStack {
                    Text(L("Journal de diagnostic"))
                        .font(EnglobedTheme.Design.font(.headline, .bold))
                        .foregroundStyle(EnglobedTheme.Design.primaryText)
                    Spacer(minLength: 0)
                    Button(L("Fermer"), action: done)
                        .font(EnglobedTheme.Design.font(.body, .semibold))
                        .padding(.horizontal, EnglobedTheme.Design.space24)
                        .padding(.vertical, EnglobedTheme.Design.space8)
                        .buttonStyle(RefonteCommandButtonStyle(shape: .capsule, appearance: .plain))
                }
                DiagnosticLogScroll(
                    text: text.isEmpty ? L("Aucun journal IPTV pour le moment.") : text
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
    .background(EnglobedTheme.Design.background)
}
#endif
