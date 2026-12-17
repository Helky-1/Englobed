import StremioKit
import SwiftUI

extension SettingsView {
    /// Une ligne addon : activer / désactiver + monter / descendre + supprimer (compte Stremio).
    @ViewBuilder
    func addonManageRow(_ addon: InstalledAddon, index: Int, total: Int) -> some View {
        AddonManageRow(
            addon: addon,
            index: index,
            total: total,
            busy: services.addonsLoading,
            onToggle: { enabled in
                services.setAddonEnabled(id: addon.id, enabled: enabled)
                home.invalidateCatalogLayout(matchingActiveAddons: services.installed)
            },
            onMove: { delta in
                services.moveAddon(id: addon.id, by: delta)
                home.invalidateCatalogLayout(matchingActiveAddons: services.installed)
            },
            onRemove: {
                await session.removeAddon(id: addon.id)
                home.invalidateCatalogLayout(matchingActiveAddons: services.installed)
            }
        )
    }
}

/// Ligne autonome : l’alert de confirmation reste sur cette vue (évite le conflit tvOS
/// avec l’unique `.alert` de `SettingsView`).
private struct AddonManageRow: View {
    let addon: InstalledAddon
    let index: Int
    let total: Int
    var busy: Bool
    var onToggle: (Bool) -> Void
    var onMove: (Int) -> Void
    var onRemove: () async -> Void

    @State private var confirmDelete = false

    private var enabled: Bool { AddonLocalPrefs.isEnabled(addon.id) }

    var body: some View {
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
                Button(enabled ? L("On") : L("Off"), action: toggleEnabled)
                    .font(Theme.font(Theme.sm, .semibold))
                    .foregroundStyle(enabled ? Theme.ring : Theme.gray400)
                    .padding(.horizontal, Theme.px(12))
                    .padding(.vertical, Theme.px(8))
                    .background(
                        Capsule().fill(enabled ? Theme.brand500.opacity(0.2) : Color(white: 40 / 255))
                    )
                    .buttonStyle(.plain)
                    .accessibilityHint(Text(addon.manifest.name))
                Button(L("Monter"), systemImage: "chevron.up", action: moveUp)
                    .labelStyle(.iconOnly)
                    .font(Theme.symbol(14, weight: .semibold))
                    .frame(width: Theme.px(36), height: Theme.px(36))
                    .buttonStyle(.plain)
                    .disabled(index == 0)
                    .opacity(index == 0 ? 0.35 : 1)
                Button(L("Descendre"), systemImage: "chevron.down", action: moveDown)
                    .labelStyle(.iconOnly)
                    .font(Theme.symbol(14, weight: .semibold))
                    .frame(width: Theme.px(36), height: Theme.px(36))
                    .buttonStyle(.plain)
                    .disabled(index >= total - 1)
                    .opacity(index >= total - 1 ? 0.35 : 1)
                Button(L("Supprimer"), systemImage: "trash", action: requestDelete)
                    .labelStyle(.iconOnly)
                    .font(Theme.symbol(14, weight: .semibold))
                    .foregroundStyle(Color(red: 248 / 255, green: 113 / 255, blue: 113 / 255))
                    .frame(width: Theme.px(36), height: Theme.px(36))
                    .buttonStyle(.plain)
                    .disabled(addon.isProtected || busy)
                    .opacity(addon.isProtected || busy ? 0.35 : 1)
                    .accessibilityHint(Text(addon.manifest.name))
            }
            .padding(.horizontal, Theme.px(12))
            .frame(minHeight: Theme.px(56))
        }
        .alert(L("Supprimer cet addon ?"), isPresented: $confirmDelete) {
            Button(L("Annuler"), role: .cancel) {}
            Button(L("Supprimer"), role: .destructive, action: confirmRemove)
        } message: {
            Text(
                L(
                    "“%@” sera retiré de votre compte Stremio. Les autres appareils synchronisés le perdront aussi.",
                    addon.manifest.name
                )
            )
        }
    }

    private func toggleEnabled() {
        onToggle(!enabled)
    }

    private func moveUp() {
        onMove(-1)
    }

    private func moveDown() {
        onMove(1)
    }

    private func requestDelete() {
        confirmDelete = true
    }

    private func confirmRemove() {
        Task { await onRemove() }
    }
}
