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
                pairingIPTV = true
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
                pairingIPTV = true
            }
            ForEach(Array(iptvProviders.enumerated()), id: \.element.id) { index, provider in
                iptvProviderRow(provider, index: index, total: iptvProviders.count)
            }
            if !iptvProviders.isEmpty {
                Button(L("Tout effacer (IPTV)")) {
                    IPTVProviderStore.providers = []
                    iptvProviders = []
                    IPTVStore.shared.providersChanged()
                }
                .buttonStyle(SoftPillStyle())
            }
            row(L("Journal de diagnostic"), value: "") { showIPTVJournal = true }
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
        VStack(alignment: .leading, spacing: Theme.px(8)) {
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
                HStack(spacing: Theme.px(16)) {
                    VStack(alignment: .leading, spacing: Theme.px(4)) {
                        Text(provider.name)
                            .font(Theme.font(Theme.base, .medium))
                            .lineLimit(1)
                        Text(provider.credentials.kind == .xtream ? "Xtream" : "M3U")
                            .font(Theme.font(Theme.sm))
                            .foregroundStyle(Theme.gray400)
                            .lineLimit(1)
                        Text(provider.isEnabled ? L("On") : L("Off"))
                            .font(Theme.font(Theme.xs, .semibold))
                            .foregroundStyle(provider.isEnabled ? Theme.ring : Theme.gray400)
                    }
                    Spacer(minLength: Theme.px(8))
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: Theme.px(22), weight: .medium))
                        .foregroundStyle(Theme.gray300)
                }
                .padding(.horizontal, Theme.px(12))
                .frame(maxWidth: .infinity, minHeight: Theme.px(66), alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(RowStyle(radius: Theme.px(12)))
            .accessibilityLabel(
                Text("\(provider.name), \(provider.isEnabled ? L("On") : L("Off"))")
            )

            IPTVProviderAccountFacts(provider: provider)
                .padding(.horizontal, Theme.px(12))
                .padding(.bottom, Theme.px(8))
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

/// Picker simple. Les libellés passent par `L()` sans toucher au catalogue de localisation.
private struct IPTVStreamFormatSetting: View {
    @ObservedObject var helpModel: SettingsHelpModel
    @FocusState private var focused: Bool
    @State private var format = IPTVStreamFormatPreference.current

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(8)) {
            Text(L("Format du flux"))
                .font(Theme.font(Theme.base, .medium))
            Picker(L("Format du flux"), selection: $format) {
                Text(L("Auto")).tag(IPTVStreamFormat.auto)
                Text(L("MPEG-TS")).tag(IPTVStreamFormat.ts)
                Text(L("HLS")).tag(IPTVStreamFormat.hls)
            }
            .pickerStyle(.segmented)
            .focused($focused)
        }
        .padding(.horizontal, Theme.px(12))
        .padding(.vertical, Theme.px(8))
        .onChange(of: format) { _, newValue in
            IPTVStreamFormatPreference.current = newValue
            reportHelp(focused: focused)
        }
        .onChange(of: focused) { _, on in
            reportHelp(focused: on)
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
    @EnvironmentObject private var prefs: Preferences
    @ObservedObject var helpModel: SettingsHelpModel
    @FocusState private var focused: Bool
    @State private var agent = ""

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(8)) {
            Text(L("User-Agent IPTV"))
                .font(Theme.font(Theme.base, .medium))
            TextField(L("User-Agent (optionnel)"), text: $agent)
                .font(Theme.font(Theme.sm))
                .focused($focused)
        }
        .padding(.horizontal, Theme.px(12))
        .padding(.vertical, Theme.px(8))
        .onAppear { agent = prefs.text("iptv.userAgent", "") }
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
    @ObservedObject private var iptv = IPTVStore.shared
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

        VStack(alignment: .leading, spacing: Theme.px(2)) {
            Text(L("%ld chaînes", channels))
                .font(Theme.font(Theme.sm))
                .foregroundStyle(Theme.gray400)
            Text(breakerOpen ? L("Coupe-circuit : bloqué") : L("Coupe-circuit : prêt"))
                .font(Theme.font(Theme.sm))
                .foregroundStyle(breakerOpen ? Theme.brand500 : Theme.gray400)
            if provider.credentials.kind == .xtream {
                if let maxConn {
                    Text(L("Max connections: %ld", maxConn))
                        .font(Theme.font(Theme.sm))
                        .foregroundStyle(Theme.gray400)
                }
                if let expires = status?.expiresAt {
                    Text(L("Expires: %@", Self.expiryFormatter.string(from: expires)))
                        .font(Theme.font(Theme.sm))
                        .foregroundStyle(expires < Date() ? Theme.brand500 : Theme.gray400)
                } else if status != nil || maxConn != nil {
                    Text(L("Expires: —"))
                        .font(Theme.font(Theme.sm))
                        .foregroundStyle(Theme.gray400)
                }
                if let accountStatus = status?.status, !accountStatus.isEmpty {
                    Text(L("Status: %@", accountStatus))
                        .font(Theme.font(Theme.sm))
                        .foregroundStyle(Theme.gray400)
                }
                if let active = status?.activeConnections {
                    Text(L("Active connections: %ld", active))
                        .font(Theme.font(Theme.sm))
                        .foregroundStyle(Theme.gray400)
                }
            }
            if let error, !error.isEmpty {
                Text(error)
                    .font(Theme.font(Theme.sm))
                    .foregroundStyle(Theme.brand500)
                    .lineLimit(2)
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
        ZStack {
            Color.black.opacity(0.7).ignoresSafeArea()
            VStack(alignment: .leading, spacing: Theme.px(16)) {
                HStack {
                    Text(L("Journal de diagnostic"))
                        .font(Theme.font(Theme.xl, .semibold))
                    Spacer(minLength: 0)
                    Button(L("Fermer"), action: done)
                        .buttonStyle(SoftPillStyle())
                }
                ScrollView {
                    Text(text.isEmpty ? L("Aucun journal IPTV pour le moment.") : text)
                        .font(.system(size: Theme.px(16), weight: .regular, design: .monospaced))
                        .foregroundStyle(Theme.gray300)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(Theme.px(28))
            .frame(maxWidth: Theme.px(900), maxHeight: Theme.px(520))
            .background(
                RoundedRectangle(cornerRadius: Theme.px(16), style: .continuous)
                    .fill(Color(white: 17 / 255))
            )
        }
        .onExitCommand(perform: done)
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
    .background(Theme.background)
}
#endif
