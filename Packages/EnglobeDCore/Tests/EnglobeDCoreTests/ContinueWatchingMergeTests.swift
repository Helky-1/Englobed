import Foundation
import Testing
@testable import EnglobeDCore

private struct Entry {
    let id: String
    let seriesID: String?
    let date: Date?
}

private func entry(_ id: String, _ seriesID: String? = nil, _ date: Date?) -> Entry {
    Entry(id: id, seriesID: seriesID, date: date)
}

private func merge(_ lists: [[Entry]]) -> [Entry] {
    ContinueWatchingMerge.merged(
        lists,
        keys: { item in [item.id, item.seriesID].compactMap { $0 } },
        date: { $0.date }
    )
}

@Test func mergesMixedDatesFromNewestToOldest() {
    let a = entry("a", nil, Date(timeIntervalSince1970: 300))
    let b = entry("b", nil, Date(timeIntervalSince1970: 900))
    let c = entry("c", nil, Date(timeIntervalSince1970: 600))
    let d = entry("d", nil, Date(timeIntervalSince1970: 100))
    #expect(merge([[a, b], [c, d]]).map(\.id) == ["b", "c", "a", "d"])
    #expect(merge([[a], [b, c], [d]]).map(\.id) == ["b", "c", "a", "d"])
}

@Test func keepsUndatedEntriesLastInArrivalOrder() {
    let dated = entry("dated", nil, Date(timeIntervalSince1970: 500))
    let undatedA = entry("undatedA", nil, nil)
    let undatedB = entry("undatedB", nil, nil)
    #expect(merge([[undatedA, dated], [undatedB]]).map(\.id) == ["dated", "undatedA", "undatedB"])
    #expect(merge([[undatedA], [undatedB]]).map(\.id) == ["undatedA", "undatedB"])
}

@Test func dropsDuplicatesKeepingFirstOccurrence() {
    let older = Date(timeIntervalSince1970: 100)
    let newer = Date(timeIntervalSince1970: 900)
    let first = entry("same", nil, older)
    let duplicate = entry("same", nil, newer)
    // La première occurrence gagne, même plus ancienne : pas de doublon.
    #expect(merge([[first], [duplicate]]).map(\.id) == ["same"])
    #expect(merge([[first], [duplicate]]).map(\.date) == [older])

    // Clé secondaire (série) : un épisode d'une série déjà vue est écarté aussi.
    let episode = entry("ep1", "series1", newer)
    let otherEpisode = entry("ep2", "series1", older)
    #expect(merge([[episode], [otherEpisode]]).map(\.id) == ["ep1"])

    // Deux éléments distincts sans collision de clés restent tous les deux.
    let movie = entry("m1", nil, older)
    let show = entry("s1", "series2", newer)
    #expect(merge([[movie], [show]]).map(\.id) == ["s1", "m1"])
}

@Test func handlesEmptyLists() {
    #expect(merge([]).isEmpty)
    #expect(merge([[]]).isEmpty)
    #expect(merge([[], []]).isEmpty)
    let only = entry("only", nil, Date(timeIntervalSince1970: 42))
    #expect(merge([[], [only], []]).map(\.id) == ["only"])
}
