import Foundation
import XCTest
@testable import IPTVKit

/// Mesure JSONEncoder vs PropertyListEncoder(.binary) sur ~50 000 chaînes.
/// Le codec retenu en prod est `IPTVCatalogDiskCache.preferredCodec` (.propertyListBinary).
final class CatalogEncoderMeasureTests: XCTestCase {
    private func makeSnapshot(channelCount: Int) -> IPTVCatalogSnapshot {
        let channels: [IPTVChannel] = (0..<channelCount).map { i in
            IPTVChannel(
                id: "c\(i)",
                name: "Channel \(i)",
                categoryId: "cat\(i % 20)",
                streamId: "c\(i)"
            )
        }
        let categories = (0..<20).map { IPTVCategory(id: "cat\($0)", name: "Cat \($0)") }
        return IPTVCatalogSnapshot(
            categories: categories,
            channels: channels,
            kind: .xtream,
            maxConnections: 1
        )
    }

    func testMeasureJSONEncoder50k() {
        let snap = makeSnapshot(channelCount: 50_000)
        var encoded: Data?
        measure {
            encoded = IPTVCatalogDiskCache.encode(snap, codec: .json)
        }
        XCTAssertNotNil(encoded)
        XCTAssertGreaterThan(encoded?.count ?? 0, 1_000)
        let decoded = IPTVCatalogDiskCache.decodeSnapshot(from: encoded!, codec: .json)
        XCTAssertEqual(decoded?.channels.count, 50_000)
    }

    func testMeasurePropertyListBinaryEncoder50k() {
        let snap = makeSnapshot(channelCount: 50_000)
        var encoded: Data?
        measure {
            encoded = IPTVCatalogDiskCache.encode(snap, codec: .propertyListBinary)
        }
        XCTAssertNotNil(encoded)
        XCTAssertGreaterThan(encoded?.count ?? 0, 1_000)
        let decoded = IPTVCatalogDiskCache.decodeSnapshot(from: encoded!, codec: .propertyListBinary)
        XCTAssertEqual(decoded?.channels.count, 50_000)
    }

    func testMeasureIndexBuild20k() {
        let snap = makeSnapshot(channelCount: 20_000)
        var index: IPTVIndex?
        measure {
            index = IPTVIndex.build(snapshot: snap)
        }
        XCTAssertEqual(index?.orderedIds.count, 20_000)
        XCTAssertEqual(index?.contentFingerprint.channelCount, 20_000)
    }
}
