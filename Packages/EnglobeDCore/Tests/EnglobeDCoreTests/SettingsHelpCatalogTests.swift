import Foundation
import Testing
@testable import EnglobeDCore

@Test func settingsHelpEntriesHaveTitleAndExplanation() throws {
    let keys = [
        "iptv.streamFormat",
        "iptv.userAgent",
        "interface.lightMode",
        "iptv.liveStability",
        "app.cache",
    ]
    #expect(SettingsHelpCatalog.entries.count == keys.count)
    for key in keys {
        let entry = try #require(SettingsHelpCatalog.entry(for: key))
        #expect(!entry.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!entry.explanation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(entry.key == key)
    }
}
