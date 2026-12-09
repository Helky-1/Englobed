import Foundation
import Testing
import zlib
@testable import IPTVKit

@Test func channelNameNormalizerCoversExpectedCases() {
    let cases: [(String, String)] = [
        ("FR: TF1 FHD", "tf1"),
        ("Canal+ Séries (HD)", "canal+ series"),
        ("BEIN SPORTS 1 4K", "bein sports 1"),
        ("FR | France 2 UHD", "france 2"),
        ("|BE| RTL", "rtl"),
        ("[UK] BBC One SD", "bbc one"),
        ("DE - Das Erste RAW", "das erste"),
        ("M6 & W9", "m6 et w9"),
        ("TF1 +1", "tf1 +1"),
        ("  TF1   FHD  ", "tf1"),
        ("France 3 H265", "france 3"),
        ("Arte HEVC 50FPS", "arte"),
        ("Éric & fils", "eric et fils"),
        ("", ""),
        ("   ", ""),
        ("FR: Canal+ FHD", "canal+"),
        ("Sport 4K UHD", "sport"),
    ]
    #expect(cases.count >= 15)
    for (input, expected) in cases {
        #expect(IPTVChannelNameNormalizer.normalize(input) == expected, "input=\(input)")
    }
}

@Test func separatorChannelNameTable() {
    let cases: [(String, Bool)] = [
        ("", true),
        ("   ", true),
        ("▬▬▬▬▬▬", true),
        ("══════", true),
        ("───", true),
        ("▬▬ FRANCE ▬▬", true),
        ("══ SPORT ══", true),
        ("*** NEWS ***", true),
        ("— Cinéma —", true),
        ("Canal+ - Sport", false),
        ("TF1 - Series", false),
        ("24/7", false),
        ("Été Films", false),
        ("M6", false),
        ("FR: TF1 FHD", false),
        ("BeIN Sports 1", false),
    ]
    for (input, expected) in cases {
        #expect(
            IPTVChannelNameNormalizer.isSeparatorChannelName(input) == expected,
            "input=\(input)"
        )
    }
}

@Test func xmltvParsesChannelDisplayNamesIntoDirectory() throws {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let start = xmltvStamp(now)
    let end = xmltvStamp(now.addingTimeInterval(3_600))
    let xml = """
    <tv>
      <channel id="TF1.fr">
        <display-name>TF1</display-name>
        <display-name lang="fr">TF1 HD</display-name>
      </channel>
      <channel id="noise.fr">
        <display-name>Noise</display-name>
      </channel>
      <programme start="\(start)" stop="\(end)" channel="TF1.fr">
        <title>JT</title>
      </programme>
    </tv>
    """
    let url = try writeXML(xml)
    defer { try? FileManager.default.removeItem(at: url) }
    let options = XMLTVParseOptions(
        wantedChannelIds: ["tf1.fr"],
        wantedNames: ["tf1"],
        now: now,
        horizon: 36 * 3_600
    )
    let parsed = XMLTVParser.parseIndexed(contentsOf: url, options: options)
    #expect(parsed.directory.ids.contains("tf1.fr"))
    #expect(parsed.directory.idByNormalizedName["tf1"] == "TF1.fr")
    #expect(parsed.directory.idByNormalizedName["noise"] == nil)
    #expect(parsed.index["tf1.fr"]?.first?.title == "JT")
}

@Test func epgJoinCascadeTvgIdEmptyNameAndLocalSuffix() {
    let now = Date()
    let entry = IPTVEPGEntry(
        id: "e1",
        channelId: "TF1.fr",
        title: "News",
        start: now,
        end: now.addingTimeInterval(3_600)
    )
    let byXMLTV = ["tf1.fr": [entry]]
    let directory = XMLTVChannelDirectory(
        idByNormalizedName: ["tf1": "TF1.fr"],
        ids: ["tf1.fr"]
    )

    let byTvg = IPTVChannel(id: "1", name: "Other", epgChannelId: "tf1.fr", streamId: "1")
    let byEmptyTvg = IPTVChannel(id: "2", name: "TF1 FHD", epgChannelId: "", streamId: "2")
    let byNilTvg = IPTVChannel(id: "3", name: "TF1 FHD", epgChannelId: nil, streamId: "3")
    let byLocal = IPTVChannel(id: "tf1.fr#2", name: "Dup", epgChannelId: nil, streamId: "tf1.fr")
    let unmatched = IPTVChannel(id: "9", name: "Zzz Unknown", epgChannelId: nil, streamId: "9")

    var cache: [String: String?] = [:]
    let mapped = XMLTVParser.mapIndex(
        byXMLTV,
        to: [byTvg, byEmptyTvg, byNilTvg, byLocal, unmatched],
        directory: directory,
        matchKeyByChannelId: &cache
    )
    #expect(mapped["1"]?.first?.title == "News")
    #expect(mapped["2"]?.first?.title == "News")
    #expect(mapped["3"]?.first?.title == "News")
    #expect(mapped["tf1.fr#2"]?.first?.title == "News")
    #expect(mapped["9"] == nil)

    #expect(cache["1"] == "tf1.fr")
    #expect(cache["2"] == "tf1.fr")
    // [String: String?] : clé présente et valeur nil. `== nil` testerait l’absence de clé.
    #expect(cache["9"] == .some(nil))
    #expect(cache.keys.contains("9"))

    // Unmatched mémorisé : second passage ne scanne / ne réessaie pas.
    let again = XMLTVParser.mapIndex(
        byXMLTV,
        to: [unmatched],
        directory: directory,
        matchKeyByChannelId: &cache
    )
    #expect(again.isEmpty)
}

@Test func epgJoinMatchesApiStreamIdWhenDistinctFromChannelId() {
    let now = Date()
    let entry = IPTVEPGEntry(
        id: "e1",
        channelId: "42",
        title: "Live",
        start: now,
        end: now.addingTimeInterval(1_800)
    )
    let byXMLTV = ["42": [entry]]
    // Id local unique ≠ stream_id API (doublon namespacé côté catalogue brut rare, mais streamId utile).
    let channel = IPTVChannel(id: "dup-row", name: "Canal", epgChannelId: nil, streamId: "42")
    let mapped = XMLTVParser.mapIndex(byXMLTV, to: [channel], directory: .empty)
    #expect(mapped["dup-row"]?.first?.title == "Live")
}

@Test func epgJoinIsNotQuadratic() {
    let now = Date()
    var byXMLTV: [String: [IPTVEPGEntry]] = [:]
    byXMLTV.reserveCapacity(20_000)
    var channels: [IPTVChannel] = []
    channels.reserveCapacity(20_000)
    var directoryNames: [String: String] = [:]
    for i in 0..<20_000 {
        let key = "ch\(i).fr"
        byXMLTV[key] = [
            IPTVEPGEntry(
                id: "\(i)",
                channelId: key,
                title: "T",
                start: now,
                end: now.addingTimeInterval(60)
            ),
        ]
        let name = "Channel \(i) FHD"
        channels.append(IPTVChannel(id: "\(i)", name: name, epgChannelId: "", streamId: "\(i)"))
        directoryNames[IPTVChannelNameNormalizer.normalize(name)] = key
    }
    let directory = XMLTVChannelDirectory(idByNormalizedName: directoryNames, ids: Set(byXMLTV.keys))
    var cache: [String: String?] = [:]
    let started = Date()
    let mapped = XMLTVParser.mapIndex(
        byXMLTV,
        to: channels,
        directory: directory,
        matchKeyByChannelId: &cache
    )
    let elapsed = Date().timeIntervalSince(started)
    #expect(mapped.count == 20_000)
    // O(n) join : ~0.1–0.5 s local, parfois >1 s sur CI partagé. O(n²) serait des dizaines de s.
    #expect(elapsed < 3.0)
}

@Test func epgMatchReportCountsAreConsistent() {
    let now = Date()
    let byXMLTV: [String: [IPTVEPGEntry]] = [
        "tf1.fr": [
            IPTVEPGEntry(
                id: "1",
                channelId: "tf1.fr",
                title: "A",
                start: now,
                end: now.addingTimeInterval(60)
            ),
        ],
        "10": [
            IPTVEPGEntry(
                id: "2",
                channelId: "10",
                title: "B",
                start: now,
                end: now.addingTimeInterval(60)
            ),
        ],
    ]
    let directory = XMLTVChannelDirectory(
        idByNormalizedName: ["m6": "tf1.fr"],
        ids: ["tf1.fr", "10"]
    )
    let channels = [
        IPTVChannel(id: "a", name: "TF1", epgChannelId: "tf1.fr", streamId: "a"),
        IPTVChannel(id: "10#2", name: "Local", epgChannelId: nil, streamId: "10"),
        IPTVChannel(id: "c", name: "M6 FHD", epgChannelId: "", streamId: "c"),
        IPTVChannel(id: "d", name: "Orpheline", epgChannelId: nil, streamId: "d"),
    ]
    var cache: [String: String?] = [:]
    let report = XMLTVParser.matchReport(
        channels: channels,
        byXMLTV: byXMLTV,
        directory: directory,
        matchKeyByChannelId: &cache
    )
    #expect(report.total == 4)
    #expect(report.matchedByEPGId == 1)
    #expect(report.matchedByLocalId == 1)
    #expect(report.matchedByName == 1)
    #expect(report.unmatched == 1)
    #expect(report.sampleUnmatchedNames == ["Orpheline"])
    #expect(
        report.matchedByEPGId + report.matchedByLocalId + report.matchedByName + report.unmatched
            == report.total
    )
}

@Test func gunzipIfNeededHandlesGzipPlainEmptyAndFName() throws {
    let payload = Data("hello xmltv".utf8)

    let plainURL = FileManager.default.temporaryDirectory
        .appendingPathComponent("plain-\(UUID().uuidString).xml")
    try payload.write(to: plainURL)
    defer { try? FileManager.default.removeItem(at: plainURL) }
    let plainOut = try IPTVDecompress.gunzipIfNeeded(fileURL: plainURL)
    #expect(plainOut == plainURL)

    let emptyURL = FileManager.default.temporaryDirectory
        .appendingPathComponent("empty-\(UUID().uuidString).xml")
    FileManager.default.createFile(atPath: emptyURL.path, contents: Data())
    defer { try? FileManager.default.removeItem(at: emptyURL) }
    let emptyOut = try IPTVDecompress.gunzipIfNeeded(fileURL: emptyURL)
    #expect(emptyOut == emptyURL)

    let gzURL = try writeGzipFixture(payload: payload, fileName: nil)
    defer {
        try? FileManager.default.removeItem(at: gzURL)
    }
    let gzOut = try IPTVDecompress.gunzipIfNeeded(fileURL: gzURL)
    defer {
        if gzOut != gzURL { try? FileManager.default.removeItem(at: gzOut) }
    }
    #expect(gzOut != gzURL)
    #expect(try Data(contentsOf: gzOut) == payload)

    let namedURL = try writeGzipFixture(payload: payload, fileName: "guide.xml")
    defer { try? FileManager.default.removeItem(at: namedURL) }
    let namedOut = try IPTVDecompress.gunzipIfNeeded(fileURL: namedURL)
    defer {
        if namedOut != namedURL { try? FileManager.default.removeItem(at: namedOut) }
    }
    #expect(try Data(contentsOf: namedOut) == payload)
}

/// Gzip réel : DEFLATE brut (pas un wrapper zlib) + CRC32 + taille, avec FNAME optionnel.
private func writeGzipFixture(payload: Data, fileName: String?) throws -> URL {
    let deflated = try deflateRaw(payload)
    var data = Data()
    data.append(contentsOf: [0x1f, 0x8b]) // magic
    data.append(8) // CM deflate
    let flg: UInt8 = fileName == nil ? 0 : 0x08
    data.append(flg)
    data.append(contentsOf: [0, 0, 0, 0]) // MTIME
    data.append(0) // XFL
    data.append(0xff) // OS unknown
    if let fileName {
        data.append(contentsOf: fileName.utf8)
        data.append(0)
    }
    data.append(deflated)
    data.append(contentsOf: littleEndian(gzipCRC(payload)))
    data.append(contentsOf: littleEndian(UInt32(truncatingIfNeeded: payload.count)))
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("gz-\(UUID().uuidString).xml.gz")
    try data.write(to: url)
    return url
}

/// `compress2` produit un flux zlib. On retire l’en-tête (2 o) et l’Adler32 (4 o).
private func deflateRaw(_ source: Data) throws -> Data {
    let bound = compressBound(uLong(source.count))
    var dest = [UInt8](repeating: 0, count: Int(bound))
    var destLen = uLongf(bound)
    let status: Int32 = source.withUnsafeBytes { raw in
        dest.withUnsafeMutableBytes { out in
            compress2(
                out.bindMemory(to: Bytef.self).baseAddress,
                &destLen,
                raw.bindMemory(to: Bytef.self).baseAddress,
                uLong(source.count),
                Z_DEFAULT_COMPRESSION
            )
        }
    }
    guard status == Z_OK, destLen >= 6 else { throw IPTVDecompress.Error.inflateFailed }
    let start = 2
    let end = Int(destLen) - 4
    guard end >= start else { throw IPTVDecompress.Error.inflateFailed }
    return Data(dest[start..<end])
}

private func gzipCRC(_ source: Data) -> UInt32 {
    let value = source.withUnsafeBytes { raw in
        crc32(0, raw.bindMemory(to: Bytef.self).baseAddress, uInt(source.count))
    }
    return UInt32(truncatingIfNeeded: value)
}

private func littleEndian(_ value: UInt32) -> [UInt8] {
    [
        UInt8(value & 0xff),
        UInt8((value >> 8) & 0xff),
        UInt8((value >> 16) & 0xff),
        UInt8((value >> 24) & 0xff),
    ]
}

private func xmltvStamp(_ date: Date) -> String {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
    return String(
        format: "%04d%02d%02d%02d%02d%02d Z",
        parts.year ?? 0,
        parts.month ?? 0,
        parts.day ?? 0,
        parts.hour ?? 0,
        parts.minute ?? 0,
        parts.second ?? 0
    )
}

private func writeXML(_ xml: String) throws -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("xmltv-\(UUID().uuidString).xml")
    try Data(xml.utf8).write(to: url)
    return url
}
