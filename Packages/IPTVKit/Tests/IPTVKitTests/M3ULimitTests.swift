import Foundation
import Testing
@testable import IPTVKit

@Suite("M3U limits")
struct M3ULimitTests {
    @Test("Budgets publics alignés Plozz")
    func publicBudgets() {
        #expect(M3UParser.maximumBytes == 128 * 1_024 * 1_024)
        #expect(M3UParser.maximumEntries == 100_000)
        #expect(M3UParser.reservedChannelCapacity(byteCount: 12_000) <= M3UParser.maximumEntries)
    }

    @Test("Refuse trop d’entrées M3U")
    func rejectsEntryLimit() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("m3u-limit-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("many.m3u")
        var text = "#EXTM3U\n"
        // Dépassement minimal du plafond (coûteux mais déterministe).
        let count = M3UParser.maximumEntries + 1
        text.reserveCapacity(count * 40)
        for i in 0..<count {
            text += "#EXTINF:-1,Ch\(i)\nhttp://e/\(i)\n"
        }
        try text.write(to: url, atomically: true, encoding: .utf8)
        #expect(throws: IPTVError.playlistEntryLimit) {
            _ = try M3UParser.parse(contentsOf: url)
        }
    }

    @Test("boundedXMLTVIndex plafonne clés et programmes")
    func boundsXMLTVIndex() {
        var index: [String: [IPTVEPGEntry]] = [:]
        for i in 0..<50 {
            let id = "ch-\(i)"
            index[id] = (0..<30).map { n in
                IPTVEPGEntry(
                    id: "\(id)-\(n)",
                    channelId: id,
                    title: "P\(n)",
                    start: Date(timeIntervalSince1970: Double(n) * 3600),
                    end: Date(timeIntervalSince1970: Double(n + 1) * 3600)
                )
            }
        }
        let bounded = IPTVCatalogService.boundedXMLTVIndex(
            index,
            maxChannels: 10,
            maxProgrammesPerChannel: 4
        )
        #expect(bounded.count == 10)
        #expect(bounded.values.allSatisfy { $0.count == 4 })
    }
}
