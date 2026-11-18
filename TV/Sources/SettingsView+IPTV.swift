import IPTVKit
import SwiftUI

extension SettingsView {
    /// Une ligne fournisseur IPTV : activer / réordonner / éditer / supprimer.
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
}
