import StremioKit
import SwiftUI

extension SettingsView {
    /// Une ligne addon : activer / désactiver + monter / descendre (ordre local).
    @ViewBuilder
    func addonManageRow(_ addon: InstalledAddon, index: Int, total: Int) -> some View {
        let enabled = AddonLocalPrefs.isEnabled(addon.id)
        VStack(alignment: .leading, spacing: Theme.px(4)) {
            HStack(spacing: Theme.px(12)) {
                VStack(alignment: .leading, spacing: Theme.px(2)) {
                    Text(addon.manifest.name)
                        .font(Theme.font(Theme.base, .medium))
                        .lineLimit(1)
                    Text(addon.manifest.id)
                        .font(Theme.font(Theme.sm))
                        .foregroundStyle(Theme.gray400)
                        .lineLimit(1)
                }
                Spacer(minLength: Theme.px(8))
                Button {
                    services.setAddonEnabled(id: addon.id, enabled: !enabled)
                } label: {
                    Text(enabled ? L("On") : L("Off"))
                        .font(Theme.font(Theme.sm, .semibold))
                        .foregroundStyle(enabled ? Theme.ring : Theme.gray400)
                        .padding(.horizontal, Theme.px(12))
                        .padding(.vertical, Theme.px(8))
                        .background(
                            Capsule().fill(enabled ? Theme.brand500.opacity(0.2) : Color(white: 40 / 255))
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(enabled ? L("On") : L("Off")))
                .accessibilityHint(Text(addon.manifest.name))
                Button {
                    services.moveAddon(id: addon.id, by: -1)
                } label: {
                    Image(systemName: "chevron.up")
                        .font(Theme.symbol(14, weight: .semibold))
                        .frame(width: Theme.px(36), height: Theme.px(36))
                }
                .buttonStyle(.plain)
                .disabled(index == 0)
                .opacity(index == 0 ? 0.35 : 1)
                .accessibilityLabel(Text(L("Monter")))
                Button {
                    services.moveAddon(id: addon.id, by: 1)
                } label: {
                    Image(systemName: "chevron.down")
                        .font(Theme.symbol(14, weight: .semibold))
                        .frame(width: Theme.px(36), height: Theme.px(36))
                }
                .buttonStyle(.plain)
                .disabled(index >= total - 1)
                .opacity(index >= total - 1 ? 0.35 : 1)
                .accessibilityLabel(Text(L("Descendre")))
            }
            .padding(.horizontal, Theme.px(12))
            .frame(minHeight: Theme.px(56))
        }
    }
}
