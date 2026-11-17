import Foundation
import StremioKit

/// Ordre et activation des addons, locaux à cette Apple TV (indépendants du compte Stremio web).
enum AddonLocalPrefs {
    private static let disabledKey = "stremio.addons.disabled"
    private static let orderKey = "stremio.addons.order"

    static var disabledIDs: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: disabledKey) ?? []) }
        set { UserDefaults.standard.set(Array(newValue).sorted(), forKey: disabledKey) }
    }

    static var orderIDs: [String] {
        get { UserDefaults.standard.stringArray(forKey: orderKey) ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: orderKey) }
    }

    /// Met à jour ordre / désactivés après un refresh compte (nouveaux en bas, disparus retirés).
    static func sync(with addons: [InstalledAddon]) {
        let ids = Set(addons.map(\.id))
        disabledIDs = disabledIDs.intersection(ids)
        var order = orderIDs.filter { ids.contains($0) }
        let known = Set(order)
        for addon in addons where !known.contains(addon.id) {
            order.append(addon.id)
        }
        orderIDs = order
    }

    /// Tous les addons dans l’ordre local (y compris désactivés).
    static func ordered(_ addons: [InstalledAddon]) -> [InstalledAddon] {
        let byID = Dictionary(addons.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var result: [InstalledAddon] = []
        var seen = Set<String>()
        for id in orderIDs {
            guard let addon = byID[id], seen.insert(id).inserted else { continue }
            result.append(addon)
        }
        for addon in addons where seen.insert(addon.id).inserted {
            result.append(addon)
        }
        return result
    }

    /// Addons actifs, dans l’ordre local.
    static func active(from addons: [InstalledAddon]) -> [InstalledAddon] {
        let disabled = disabledIDs
        return ordered(addons).filter { !disabled.contains($0.id) }
    }

    static func isEnabled(_ id: String) -> Bool {
        !disabledIDs.contains(id)
    }

    static func setEnabled(_ id: String, enabled: Bool) {
        var disabled = disabledIDs
        if enabled { disabled.remove(id) } else { disabled.insert(id) }
        disabledIDs = disabled
    }

    static func move(_ id: String, by delta: Int, among addons: [InstalledAddon]) {
        var order = ordered(addons).map(\.id)
        guard let index = order.firstIndex(of: id) else { return }
        let target = index + delta
        guard order.indices.contains(target) else { return }
        order.swapAt(index, target)
        orderIDs = order
    }
}
