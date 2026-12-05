import IPTVKit
import SwiftUI

extension SettingsView {
    /// Une ligne fournisseur IPTV : activer / réordonner / éditer / supprimer + infos compte.
    @ViewBuilder
    func iptvProviderRow(_ provider: IPTVProvider, index: Int, total: Int) -> some View {
        VStack(alignment: .leading, spacing: Theme.px(4)) {
            HStack(spacing: Theme.px(12)) {
                VStack(alignment: .leading, spacing: Theme.px(2)) {
                    Text(provider.name)
                        .font(Theme.font(Theme.base, .medium))
                        .lineLimit(1)
                    Text(provider.credentials.kind == .xtream ? "Xtream" : "M3U")
                        .font(Theme.font(Theme.sm))
                        .foregroundStyle(Theme.gray500)
                        .lineLimit(1)
                }
                Spacer(minLength: Theme.px(8))
                Button {
                    IPTVProviderStore.setEnabled(id: provider.id, enabled: !provider.isEnabled)
                    iptvProviders = IPTVProviderStore.providers
                    IPTVStore.shared.providersChanged()
                } label: {
                    Text(provider.isEnabled ? L("On") : L("Off"))
                        .font(Theme.font(Theme.sm, .semibold))
                        .foregroundStyle(provider.isEnabled ? Theme.ring : Theme.gray400)
                        .padding(.horizontal, Theme.px(12))
                        .padding(.vertical, Theme.px(8))
                        .background(
                            Capsule().fill(provider.isEnabled ? Theme.brand500.opacity(0.2) : Color(white: 40 / 255))
                        )
                }
                .buttonStyle(.plain)
                Button {
                    IPTVProviderStore.move(id: provider.id, by: -1)
                    iptvProviders = IPTVProviderStore.providers
                    IPTVStore.shared.providersChanged()
                } label: {
                    Image(systemName: "chevron.up")
                        .font(.system(size: Theme.px(14), weight: .semibold))
                        .frame(width: Theme.px(36), height: Theme.px(36))
                }
                .buttonStyle(.plain)
                .disabled(index == 0)
                .opacity(index == 0 ? 0.35 : 1)
                Button {
                    IPTVProviderStore.move(id: provider.id, by: 1)
                    iptvProviders = IPTVProviderStore.providers
                    IPTVStore.shared.providersChanged()
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: Theme.px(14), weight: .semibold))
                        .frame(width: Theme.px(36), height: Theme.px(36))
                }
                .buttonStyle(.plain)
                .disabled(index >= total - 1)
                .opacity(index >= total - 1 ? 0.35 : 1)
            }
            .padding(.horizontal, Theme.px(12))
            .frame(minHeight: Theme.px(56))

            IPTVProviderAccountFacts(provider: provider)
                .padding(.horizontal, Theme.px(12))

            HStack(spacing: Theme.px(12)) {
                Button(L("Modifier (QR)")) {
                    editingIPTVProviderId = provider.id
                    pairingIPTV = true
                }
                .buttonStyle(SoftPillStyle())
                Button(L("Supprimer")) {
                    IPTVProviderStore.remove(id: provider.id)
                    iptvProviders = IPTVProviderStore.providers
                    IPTVStore.shared.providersChanged()
                }
                .buttonStyle(SoftPillStyle())
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Theme.px(12))
            .padding(.bottom, Theme.px(8))
        }
    }

    /// Réglage global `iptv.streamFormat` (défaut auto = MPEG-TS, repli HLS une fois).
    @ViewBuilder
    func iptvStreamFormatRow() -> some View {
        IPTVStreamFormatSetting()
    }

    /// User-Agent HTTP optionnel pour les chaînes IPTV (vide = défaut moteur).
    @ViewBuilder
    func iptvUserAgentRow() -> some View {
        IPTVUserAgentSetting()
    }
}

/// Picker simple. Les libellés passent par `L()` sans toucher au catalogue de localisation.
private struct IPTVStreamFormatSetting: View {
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
            Text(L("Auto tente le MPEG-TS puis le HLS si la chaîne ne démarre pas."))
                .font(Theme.font(Theme.sm))
                .foregroundStyle(Theme.gray400)
        }
        .padding(.horizontal, Theme.px(12))
        .padding(.vertical, Theme.px(8))
        .onChange(of: format) { _, newValue in
            IPTVStreamFormatPreference.current = newValue
        }
    }
}

/// Champ texte optionnel. Vide = aucun en-tête User-Agent ajouté.
private struct IPTVUserAgentSetting: View {
    @EnvironmentObject private var prefs: Preferences
    @State private var agent = ""

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(8)) {
            Text(L("User-Agent IPTV"))
                .font(Theme.font(Theme.base, .medium))
            TextField(L("User-Agent (optionnel)"), text: $agent)
                .font(Theme.font(Theme.sm))
            Text(L("Laissé vide, le lecteur garde l’agent par défaut. Appliqué aux chaînes IPTV uniquement."))
                .font(Theme.font(Theme.sm))
                .foregroundStyle(Theme.gray400)
        }
        .padding(.horizontal, Theme.px(12))
        .padding(.vertical, Theme.px(8))
        .onAppear { agent = prefs.text("iptv.userAgent", "") }
        .onChange(of: agent) { _, newValue in
            prefs.set("iptv.userAgent", newValue.isEmpty ? nil : newValue, fallback: "")
        }
    }
}

/// Expiry / max conn / status — se rafraîchit avec `catalogRevision` du store.
private struct IPTVProviderAccountFacts: View {
    @ObservedObject private var iptv = IPTVStore.shared
    let provider: IPTVProvider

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

        VStack(alignment: .leading, spacing: Theme.px(2)) {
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
                        .foregroundStyle(Theme.gray500)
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
    }
}
