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
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
            HStack(spacing: EnglobedTheme.Design.space16) {
                VStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
                    Text(addon.manifest.name)
                        .font(EnglobedTheme.Design.font(.body, .medium))
                        .foregroundStyle(EnglobedTheme.Design.primaryText)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(addon.manifest.id)
                        .font(EnglobedTheme.Design.font(.caption1))
                        .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: EnglobedTheme.Design.space8)
                Button(enabled ? L("On") : L("Off"), action: toggleEnabled)
                    .font(EnglobedTheme.Design.font(.caption1, .semibold))
                    .padding(.horizontal, EnglobedTheme.Design.space24)
                    .padding(.vertical, EnglobedTheme.Design.space8)
                    .buttonStyle(
                        RefonteCommandButtonStyle(
                            shape: .capsule,
                            appearance: .surface,
                            isSelected: enabled
                        )
                    )
                    .accessibilityHint(Text(addon.manifest.name))
                CircleGlassButton(
                    label: L("Monter"),
                    systemImage: "chevron.up",
                    appearance: .plain,
                    size: 68,
                    isEnabled: index != 0,
                    action: moveUp
                )
                CircleGlassButton(
                    label: L("Descendre"),
                    systemImage: "chevron.down",
                    appearance: .plain,
                    size: 68,
                    isEnabled: index < total - 1,
                    action: moveDown
                )
                CircleGlassButton(
                    label: L("Supprimer"),
                    systemImage: "trash",
                    appearance: .plain,
                    size: 68,
                    isEnabled: !addon.isProtected && !busy,
                    action: requestDelete
                )
                .accessibilityHint(Text(addon.manifest.name))
            }
            .padding(.horizontal, EnglobedTheme.Design.space24)
            .frame(maxWidth: .infinity, minHeight: 88, alignment: .leading)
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
