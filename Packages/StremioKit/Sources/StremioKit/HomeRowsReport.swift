import Foundation

/// Statut diagnostic d’une rangée Accueil.
public enum HomeRowReportStatus: String, Sendable, Equatable {
    case pending
    case loaded
    case empty
    case failed
}

/// Une ligne du rapport « Rangées de la home ».
public struct HomeRowReportLine: Sendable, Equatable, Identifiable {
    public var id: String
    public var title: String
    public var addonName: String
    public var status: HomeRowReportStatus
    public var itemCount: Int
    public var sourceRaw: String?
    public var reason: String?

    public init(
        id: String,
        title: String,
        addonName: String,
        status: HomeRowReportStatus = .pending,
        itemCount: Int = 0,
        sourceRaw: String? = nil,
        reason: String? = nil
    ) {
        self.id = id
        self.title = title
        self.addonName = addonName
        self.status = status
        self.itemCount = itemCount
        self.sourceRaw = sourceRaw
        self.reason = reason
    }

    /// Libellé une ligne (journal / Settings).
    public var displayLine: String {
        let head = addonName.isEmpty ? title : "\(title) · \(addonName)"
        switch status {
        case .pending:
            let why = reason.map { " — \($0)" } ?? ""
            return "\(head) — en attente\(why)"
        case .loaded:
            let src = sourceRaw.map { " [\($0)]" } ?? ""
            return "\(head) — chargée (\(itemCount))\(src)"
        case .empty:
            let why = reason.map { " — \($0)" } ?? ""
            return "\(head) — vide\(why)"
        case .failed:
            let why = reason.map { " — \($0)" } ?? ""
            return "\(head) — échec\(why)"
        }
    }
}

/// Construction pure du rapport Accueil (seed → émissions → finalize).
public enum HomeRowsReport: Sendable {
    /// Placeholders : catalogues Home éligibles, ordre stable addon/catalogue.
    public static func seed(addons: [InstalledAddon]) -> [HomeRowReportLine] {
        var lines: [HomeRowReportLine] = []
        for addon in addons {
            for catalog in addon.manifest.catalogs ?? [] where catalog.isHomeEligible {
                lines.append(
                    HomeRowReportLine(
                        id: "\(addon.id):\(catalog.catalogKey)",
                        title: catalog.name ?? catalog.id,
                        addonName: addon.manifest.name,
                        status: .pending
                    )
                )
            }
        }
        return lines
    }

    /// Applique une émission (remplace le statut pending / stale du même id).
    public static func updating(
        _ lines: [HomeRowReportLine],
        with emission: HomeCatalogEmission
    ) -> [HomeRowReportLine] {
        let row = emission.row
        let next = line(from: emission)
        if let idx = lines.firstIndex(where: { $0.id == row.id }) {
            var copy = lines
            copy[idx] = next
            return copy
        }
        return lines + [next]
    }

    /// Les slots encore `pending` en fin de flux → échec explicite.
    public static func finalizePending(
        _ lines: [HomeRowReportLine],
        reason: String = "non reçu en fin de flux"
    ) -> [HomeRowReportLine] {
        lines.map { line in
            guard line.status == .pending else { return line }
            var copy = line
            copy.status = .failed
            copy.reason = reason
            return copy
        }
    }

    public static func text(from lines: [HomeRowReportLine]) -> String {
        guard !lines.isEmpty else {
            return "Aucun catalogue Home éligible."
        }
        let loaded = lines.filter { $0.status == .loaded }.count
        let empty = lines.filter { $0.status == .empty }.count
        let failed = lines.filter { $0.status == .failed }.count
        let pending = lines.filter { $0.status == .pending }.count
        var parts = [
            "Rangées de la home — \(lines.count) catalogue(s)",
            "chargées=\(loaded) vides=\(empty) échecs=\(failed) en attente=\(pending)",
            "",
        ]
        parts.append(contentsOf: lines.map(\.displayLine))
        return parts.joined(separator: "\n")
    }

    public static func line(from emission: HomeCatalogEmission) -> HomeRowReportLine {
        let row = emission.row
        switch emission.source {
        case .cacheFresh, .cacheStale, .network:
            if row.metas.isEmpty {
                return HomeRowReportLine(
                    id: row.id,
                    title: row.title,
                    addonName: row.addonName,
                    status: .empty,
                    itemCount: 0,
                    sourceRaw: emission.source.rawValue,
                    reason: emission.detail ?? "catalogue vide (0 metas)"
                )
            }
            return HomeRowReportLine(
                id: row.id,
                title: row.title,
                addonName: row.addonName,
                status: .loaded,
                itemCount: row.metas.count,
                sourceRaw: emission.source.rawValue,
                reason: emission.detail
            )
        case .empty:
            return HomeRowReportLine(
                id: row.id,
                title: row.title,
                addonName: row.addonName,
                status: .empty,
                itemCount: 0,
                sourceRaw: emission.source.rawValue,
                reason: emission.detail ?? "catalogue vide (0 metas)"
            )
        case .failed:
            return HomeRowReportLine(
                id: row.id,
                title: row.title,
                addonName: row.addonName,
                status: .failed,
                itemCount: 0,
                sourceRaw: emission.source.rawValue,
                reason: emission.detail ?? "échec inconnu"
            )
        }
    }
}
