import Foundation

/// Regroupement pur d'éléments par jour calendaire (activité, historique).
public enum ActivityDayGrouping {
    /// Un jour et ses éléments, dans l'ordre de première apparition du jour.
    public struct Group<Element> {
        public let day: Date?
        public let elements: [Element]

        public init(day: Date?, elements: [Element]) {
            self.day = day
            self.elements = elements
        }
    }

    /// Groupe par début de journée calendaire, jours dans l'ordre de première apparition ;
    /// dans un jour, une seule occurrence par clé (la première), ordre conservé.
    /// Une date nil forme le groupe « plus ancien ».
    public static func grouped<Element>(
        _ elements: [Element],
        day: (Element) -> Date?,
        key: (Element) -> String,
        calendar: Calendar
    ) -> [Group<Element>] {
        var order: [Date?] = []
        var byDay: [Date?: [Element]] = [:]
        var seen: [Date?: Set<String>] = [:]
        for element in elements {
            let elementDay = day(element).map { calendar.startOfDay(for: $0) }
            if byDay[elementDay] == nil {
                order.append(elementDay)
                byDay[elementDay] = []
            }
            if seen[elementDay, default: []].insert(key(element)).inserted {
                byDay[elementDay]?.append(element)
            }
        }
        return order.map { Group(day: $0, elements: byDay[$0] ?? []) }
    }
}
