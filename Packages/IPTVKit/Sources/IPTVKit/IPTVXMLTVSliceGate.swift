import Foundation

/// Jointure XMLTV lancée en parallèle du repli : ids déjà remplis = pas un second `get_short_epg`.
actor IPTVXMLTVSliceGate {
    private var covered: Set<String>?

    func publish(_ slice: [String: [IPTVEPGEntry]]) {
        var ids: Set<String> = []
        ids.reserveCapacity(slice.count)
        for (id, list) in slice where !list.isEmpty {
            ids.insert(id)
        }
        covered = ids
    }

    func coverage() -> (ready: Bool, ids: Set<String>) {
        (covered != nil, covered ?? [])
    }
}

extension String {
    func strippingDuplicateSuffixForEPG() -> String {
        guard let hash = lastIndex(of: "#") else { return self }
        let after = self[index(after: hash)...]
        guard !after.isEmpty, after.allSatisfy(\.isNumber) else { return self }
        return String(self[..<hash])
    }
}
