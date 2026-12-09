import Foundation

/// Pont ids UI namespacés (`providerId:local`) ↔ index SQLite local (snapshot non namespacé).
public enum IPTVNamespacedID: Sendable {
    /// Retire `providerId:` si présent ; sinon renvoie `id` tel quel.
    public static func local(_ id: String, providerId: String) -> String {
        guard !providerId.isEmpty else { return id }
        let prefix = "\(providerId):"
        guard id.hasPrefix(prefix) else { return id }
        return String(id.dropFirst(prefix.count))
    }

    /// Préfixe `providerId:` sauf si déjà namespacé ou `providerId` vide.
    public static func global(_ id: String, providerId: String) -> String {
        guard !providerId.isEmpty else { return id }
        let prefix = "\(providerId):"
        if id.hasPrefix(prefix) { return id }
        return prefix + id
    }

    /// Catégorie pour requête SQL : `nil` = All ; sinon id local sans préfixe provider.
    public static func localCategory(_ categoryId: String?, providerId: String) -> String? {
        guard let categoryId, categoryId != IPTVCatalogService.allCategoryId else { return nil }
        let local = local(categoryId, providerId: providerId)
        return local.isEmpty ? nil : local
    }
}
