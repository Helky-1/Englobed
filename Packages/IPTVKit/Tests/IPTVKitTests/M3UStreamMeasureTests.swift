import Foundation
import XCTest
@testable import IPTVKit

/// Mesure le parse flux ~50 000 chaînes (durée + mémoire du bloc, outillage XCTest).
final class M3UStreamMeasureTests: XCTestCase {
    func testMeasureStreamParse50k() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("m3u-measure-\(UUID().uuidString).m3u")
        defer { try? FileManager.default.removeItem(at: url) }
        try writeMeasurePlaylist(count: 50_000, to: url)
        let fileSize = (try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.intValue ?? 0
        XCTAssertGreaterThan(fileSize, M3UParser.readBufferBytes * 2)

        var parsedCount = 0
        var peakInput = 0
        measure {
            let parsed = try? M3UParser.parseFile(at: url)
            parsedCount = parsed?.channels.count ?? 0
            peakInput = parsed?.peakInputBytes ?? 0
        }
        XCTAssertEqual(parsedCount, 50_000)
        XCTAssertGreaterThan(peakInput, 0)
        XCTAssertLessThan(peakInput * 2, fileSize)
    }
}

private func writeMeasurePlaylist(count: Int, to url: URL) throws {
    FileManager.default.createFile(atPath: url.path, contents: nil)
    let handle = try FileHandle(forWritingTo: url)
    defer { try? handle.close() }
    try handle.write(contentsOf: Data("#EXTM3U url-tvg=\"http://epg.example/guide.xml\"\n".utf8))
    for index in 0..<count {
        let entry = "#EXTINF:-1 tvg-id=\"id-\(index)\" group-title=\"G\(index % 8)\",N\(index)\nhttp://cdn.example/\(index).m3u8\n"
        try handle.write(contentsOf: Data(entry.utf8))
    }
}
