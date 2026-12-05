import Foundation
import Testing
@testable import IPTVKit

private let fixture = """
#EXTM3U
#EXTINF:-1 tvg-id="tf1.fr" tvg-logo="http://logo/tf1.png" group-title="FR",TF1
http://cdn.example/tf1.m3u8
#EXTINF:-1 tvg-logo="http://logo/space logo.png" group-title="FR",France 2
http://cdn.example/f2.ts
#EXTINF:-1 group-title="Sport",beIN
http://cdn.example/bein.m3u8
"""

@Test func streamedFileMatchesStringParseOnFixture() throws {
    let url = try writePlaylist(Data(fixture.utf8))
    defer { try? FileManager.default.removeItem(at: url) }
    let fromFile = try M3UParser.parse(contentsOf: url).channels
    #expect(fromFile == M3UParser.parse(fixture))
}

@Test func m3uStreamParsesCRLFAndLoneCR() {
    let crlf = "#EXTM3U url-tvg=\"http://epg.example/guide.xml\"\r\n#EXTINF:-1 tvg-id=\"tf1.fr\",TF1\r\nhttp://cdn.example/tf1.m3u8\r\n"
    let channels = M3UParser.parse(crlf)
    #expect(channels.count == 1)
    #expect(channels[0].name == "TF1")
    #expect(channels[0].id == "tf1.fr")
    #expect(M3UParser.tvgURL(from: crlf)?.absoluteString == "http://epg.example/guide.xml")

    let cr = "#EXTINF:-1,Alpha\rhttp://cdn.example/a.m3u8\r#EXTINF:-1,Beta\rhttp://cdn.example/b.m3u8"
    #expect(M3UParser.parse(cr).map(\.name) == ["Alpha", "Beta"])
}

@Test func m3uStreamDecodesLatin1WhenUTF8IsInvalid() throws {
    var bytes = Data("#EXTINF:-1,".utf8)
    bytes.append(contentsOf: [0x43, 0x61, 0x66, 0xE9])
    bytes.append(contentsOf: "\nhttp://cdn.example/cafe.m3u8\n".utf8)
    let url = try writePlaylist(bytes)
    defer { try? FileManager.default.removeItem(at: url) }
    let channels = try M3UParser.parse(contentsOf: url).channels
    #expect(channels.count == 1)
    #expect(channels[0].name == "Café")

    let utf8 = "#EXTINF:-1,Café\nhttp://cdn.example/cafe.m3u8\n"
    #expect(M3UParser.parse(utf8)[0].name == "Café")
}

@Test func m3uStreamKeepsURLWithoutExtinfAndDropsTruncatedTail() throws {
    let bare = "http://cdn.example/bare.m3u8\n"
    let channels = M3UParser.parse(bare)
    #expect(channels.count == 1)
    #expect(channels[0].name == "Channel")
    #expect(channels[0].logoURL == nil)
    #expect(channels[0].groupTitle == nil)

    let truncated = Data("#EXTM3U\n#EXTINF:-1,Keep\nhttp://cdn.example/keep.m3u8\n#EXTINF:-1,Cu".utf8)
    let url = try writePlaylist(truncated)
    defer { try? FileManager.default.removeItem(at: url) }
    let kept = try M3UParser.parse(contentsOf: url).channels
    #expect(kept.map(\.name) == ["Keep"])
    #expect(kept[0].streamURL?.absoluteString == "http://cdn.example/keep.m3u8")
}

@Test func m3uStreamTrimsASCIISpacesAndReadsSingleQuotes() {
    let text = "#EXTM3U x-tvg-url='http://epg.example/x.xml'\n#EXTINF:-1 tvg-id='same.fr' tvg-logo='http://logo/a.png', Nom \n  http://cdn.example/a.m3u8  \n"
    let channels = M3UParser.parse(text)
    #expect(channels.count == 1)
    #expect(channels[0].name == "Nom")
    #expect(channels[0].id == "same.fr")
    #expect(channels[0].logoURL?.absoluteString == "http://logo/a.png")
    #expect(M3UParser.tvgURL(from: text)?.absoluteString == "http://epg.example/x.xml")
}

@Test func m3uStreamMatchesStringParseAcrossReadBuffer() throws {
    let count = 4_000
    let url = try writeGeneratedPlaylist(count: count, padding: 0)
    defer { try? FileManager.default.removeItem(at: url) }
    let fileSize = byteCount(url)
    #expect(fileSize > M3UParser.readBufferBytes)
    let fromFile = try M3UParser.parseFile(at: url)
    let text = try String(contentsOf: url, encoding: .utf8)
    #expect(fromFile.channels == M3UParser.parse(text))
    #expect(fromFile.peakInputBytes * 2 < fileSize)
}

@Test func m3uStream50kStaysWithinReadBufferAndTime() throws {
    let url = try writeGeneratedPlaylist(count: 50_000, padding: 128)
    defer { try? FileManager.default.removeItem(at: url) }
    let fileSize = byteCount(url)
    let started = Date()
    let parsed = try M3UParser.parseFile(at: url)
    let elapsed = Date().timeIntervalSince(started)
    #expect(parsed.channels.count == 50_000)
    #expect(parsed.channels[0].id == "id-0")
    #expect(parsed.channels[0].name == "N0")
    #expect(parsed.channels[0].groupTitle == "G0")
    #expect(parsed.channels[12_345].id == "id-12345")
    #expect(parsed.channels[49_999].name == "N49999")
    #expect(parsed.tvgURL?.absoluteString == "http://epg.example/guide.xml")
    #expect(elapsed < 15)
    // L’ancien chemin retenait au moins une String du fichier entier (souvent 2 à 3 copies).
    // Le flux ne garde qu’un tampon de lecture : pic < moitié du fichier.
    #expect(parsed.peakInputBytes > 0)
    #expect(parsed.peakInputBytes <= M3UParser.readBufferBytes + 4_096)
    #expect(parsed.peakInputBytes * 2 < fileSize)
    #expect(M3UParser.reservedChannelCapacity(byteCount: fileSize) >= 50_000)
}

private func writePlaylist(_ data: Data) throws -> URL {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("m3u-\(UUID().uuidString).m3u")
    try data.write(to: url)
    return url
}

private func writeGeneratedPlaylist(count: Int, padding: Int) throws -> URL {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("m3u-gen-\(UUID().uuidString).m3u")
    FileManager.default.createFile(atPath: url.path, contents: nil)
    let handle = try FileHandle(forWritingTo: url)
    defer { try? handle.close() }
    try handle.write(contentsOf: Data("#EXTM3U url-tvg=\"http://epg.example/guide.xml\"\n".utf8))
    let pad = padding > 0 ? Data(("#" + String(repeating: "x", count: padding) + "\n").utf8) : Data()
    for index in 0..<count {
        let entry = "#EXTINF:-1 tvg-id=\"id-\(index)\" tvg-logo=\"http://logo/\(index).png\" group-title=\"G\(index % 10)\",N\(index)\nhttp://cdn.example/stream/\(index).m3u8\n"
        try handle.write(contentsOf: Data(entry.utf8))
        if !pad.isEmpty {
            try handle.write(contentsOf: pad)
        }
    }
    return url
}

private func byteCount(_ url: URL) -> Int {
    let values = try? url.resourceValues(forKeys: [.fileSizeKey])
    if let size = values?.fileSize { return size }
    let raw = try? FileManager.default.attributesOfItem(atPath: url.path)[.size]
    if let number = raw as? NSNumber { return number.intValue }
    return (raw as? Int) ?? 0
}
