import Foundation
import Testing
@testable import YouTubeKit

private func videoID(_ rawValue: String) -> YouTubeVideoID {
    YouTubeVideoID(rawValue)!
}

private func item(_ rawValue: String) -> YouTubeUpNextItem {
    YouTubeUpNextItem(videoID: videoID(rawValue), title: rawValue)
}

@Test func relatedHistoryUsesMostRecentVideoAsSource() {
    let newest = videoID("aaaaaaaaaaa")
    let older = videoID("bbbbbbbbbbb")

    #expect(YouTubeRelatedHistoryPolicy.sourceID(in: [newest, older]) == newest)
    #expect(YouTubeRelatedHistoryPolicy.sourceID(in: []) == nil)
}

@Test func relatedHistoryDeduplicatesAndExcludesSourceWithoutReordering() {
    let source = videoID("aaaaaaaaaaa")
    let first = item("bbbbbbbbbbb")
    let second = item("ccccccccccc")

    let result = YouTubeRelatedHistoryPolicy.items(
        from: [item("aaaaaaaaaaa"), first, second, first],
        excluding: source
    )

    #expect(result == [first, second])
}

@Test func relatedHistoryHonorsLimit() {
    let items = (0..<20).map { item(String(format: "%011d", $0)) }

    #expect(YouTubeRelatedHistoryPolicy.items(from: items, excluding: nil, limit: 12).count == 12)
    #expect(YouTubeRelatedHistoryPolicy.items(from: items, excluding: nil, limit: 0).isEmpty)
    #expect(YouTubeRelatedHistoryPolicy.items(from: items, excluding: nil, limit: -1).isEmpty)
}
