import Foundation
import Testing
import YouTubeKit
@testable import YouTubeMusicKit

@Test func contentFiltersHideAndRestoreVideosChannelsAndKnownShorts() {
    let first = makeFilterVideo(1)
    let second = makeFilterVideo(2)
    let short = makeFilterVideo(3, isShort: true)
    var filters = YouTubeLocalContentFilters(hidesShorts: true)

    #expect(YouTubeLocalContentFilterPolicy.visible(
        [first, second, short],
        filters: filters
    ).map(\.videoID) == [first.videoID, second.videoID])

    let hiddenVideo = YouTubeLocalContentFilterPolicy.hiding(
        video: makeLocalMetadata(1),
        at: 10,
        in: filters
    )
    #expect(hiddenVideo.added)
    filters = hiddenVideo.filters
    #expect(!YouTubeLocalContentFilterPolicy.hiding(
        video: makeLocalMetadata(1),
        at: 11,
        in: filters
    ).added)
    #expect(!filters.allows(videoID: first.videoID, channelID: nil, isShort: false))

    let channel = YouTubeLocalSubscription(
        channelID: makeLocalChannelID(2),
        title: "Channel 2",
        addedAt: 12
    )
    let hiddenChannel = YouTubeLocalContentFilterPolicy.hiding(channel: channel, in: filters)
    #expect(hiddenChannel.added)
    filters = hiddenChannel.filters
    #expect(!filters.allows(videoID: second.videoID, channelID: channel.channelID, isShort: false))
    #expect(!filters.allows(channelID: channel.channelID))

    filters = YouTubeLocalContentFilterPolicy.removing(video: first.videoID, from: filters)
    filters = YouTubeLocalContentFilterPolicy.removing(channel: channel.channelID, from: filters)
    #expect(filters.allows(videoID: first.videoID, channelID: nil, isShort: false))
    #expect(filters.allows(videoID: second.videoID, channelID: channel.channelID, isShort: false))
    #expect(filters.allows(channelID: channel.channelID))
    #expect(filters.allows(videoID: makeLocalID(4), channelID: nil, isShort: nil))
}

@Test func contentFilterValidationDeduplicatesDropsInvalidEntriesAndAppliesLimits() {
    let valid = YouTubeLocalHiddenVideo(metadata: makeLocalMetadata(1), addedAt: 1)
    let duplicate = YouTubeLocalHiddenVideo(metadata: makeLocalMetadata(1, title: "Duplicate"), addedAt: 2)
    let invalid = YouTubeLocalHiddenVideo(metadata: makeLocalMetadata(2), addedAt: .infinity)
    let channel = YouTubeLocalSubscription(
        channelID: makeLocalChannelID(1),
        title: "Channel",
        addedAt: 1
    )
    let filters = YouTubeLocalContentFilters(
        hiddenVideos: [valid, duplicate, invalid],
        hiddenChannels: [channel, channel],
        hidesShorts: true
    )

    let validated = YouTubeLocalContentFilterPolicy.validated(filters)
    #expect(validated.hiddenVideos == [valid])
    #expect(validated.hiddenChannels == [channel])
    #expect(validated.hidesShorts)

    let many = YouTubeLocalContentFilters(
        hiddenVideos: (0..<505).map {
            YouTubeLocalHiddenVideo(metadata: makeLocalMetadata($0), addedAt: TimeInterval($0))
        }
    )
    #expect(YouTubeLocalContentFilterPolicy.validated(many).hiddenVideos.count == 500)

    let capacity = YouTubeLocalContentFilterPolicy.validated(many)
    #expect(!YouTubeLocalContentFilterPolicy.hiding(
        video: makeLocalMetadata(505),
        at: 505,
        in: capacity
    ).added)

    let manyChannels = YouTubeLocalContentFilters(
        hiddenChannels: (0..<505).map {
            YouTubeLocalSubscription(
                channelID: makeLocalChannelID($0),
                title: "Channel \($0)",
                addedAt: TimeInterval($0)
            )
        }
    )
    let channelCapacity = YouTubeLocalContentFilterPolicy.validated(manyChannels)
    #expect(channelCapacity.hiddenChannels.count == 500)
    #expect(!YouTubeLocalContentFilterPolicy.hiding(
        channel: YouTubeLocalSubscription(
            channelID: makeLocalChannelID(505),
            title: "Channel 505",
            addedAt: 505
        ),
        in: channelCapacity
    ).added)
}

@Test func contentFilterPagesPreserveStructureAndPagination() {
    let normal = YouTubeDiscoveryItem.video(makeFilterVideo(1))
    let short = YouTubeDiscoveryItem.video(makeFilterVideo(2, isShort: true))
    let channel = YouTubeDiscoveryItem.channel(YouTubeDiscoveryCollection(
        id: makeLocalChannelID(3).rawValue,
        browseID: makeLocalChannelID(3).rawValue,
        title: "Channel 3"
    ))
    let playlist = YouTubeDiscoveryItem.playlist(YouTubeDiscoveryCollection(
        id: "PL1",
        browseID: "VLPL1",
        title: "Playlist"
    ))
    let page = YouTubeDiscoveryPage(
        shelves: [YouTubeDiscoveryShelf(id: "shelf", title: "Shelf", items: [normal, short, channel, playlist])],
        nextContinuation: "next",
        source: .search,
        isPersonalizationLimited: true
    )
    var filters = YouTubeLocalContentFilters(hidesShorts: true)
    filters = YouTubeLocalContentFilterPolicy.hiding(
        channel: YouTubeLocalSubscription(
            channelID: makeLocalChannelID(3),
            title: "Channel 3",
            addedAt: 1
        ),
        in: filters
    ).filters

    let visible = YouTubeLocalContentFilterPolicy.visible(page, filters: filters)
    #expect(visible.items == [normal, playlist])
    #expect(visible.nextContinuation == "next")
    #expect(visible.source == .search)
    #expect(visible.isPersonalizationLimited)

    let videosOnlyPage = YouTubeDiscoveryPage(
        shelves: [YouTubeDiscoveryShelf(id: "videos", title: nil, items: [normal, short])],
        nextContinuation: "next",
        source: .search
    )
    filters = YouTubeLocalContentFilterPolicy.hiding(
        video: makeLocalMetadata(1),
        at: 2,
        in: filters
    ).filters
    let empty = YouTubeLocalContentFilterPolicy.visible(videosOnlyPage, filters: filters)
    #expect(empty.isEmpty)
    #expect(empty.nextContinuation == "next")
}

@Test func contentFilterLocalEntriesUseOptionalShortMetadata() {
    let entries = [
        YouTubeLocalHistoryEntry(metadata: makeLocalMetadata(1, isShort: true), firstPlayedAt: 1, lastPlayedAt: 1),
        YouTubeLocalHistoryEntry(metadata: makeLocalMetadata(2), firstPlayedAt: 1, lastPlayedAt: 1),
        YouTubeLocalHistoryEntry(metadata: makeLocalMetadata(3), firstPlayedAt: 1, lastPlayedAt: 1),
    ]
    var filters = YouTubeLocalContentFilters(hidesShorts: true)
    let visible = YouTubeLocalContentFilterPolicy.visible(entries, filters: filters) { $0.metadata }
    #expect(visible.map(\.videoID) == [makeLocalID(2), makeLocalID(3)])

    filters = YouTubeLocalContentFilterPolicy.hiding(
        video: makeLocalMetadata(2),
        at: 2,
        in: filters
    ).filters
    #expect(YouTubeLocalContentFilterPolicy.visible(entries, filters: filters) { $0.metadata }
        .map(\.videoID) == [makeLocalID(3)])

    filters = YouTubeLocalContentFilterPolicy.removing(video: makeLocalID(2), from: filters)
    #expect(YouTubeLocalContentFilterPolicy.visible(entries, filters: filters) { $0.metadata }
        .map(\.videoID) == [makeLocalID(2), makeLocalID(3)])
}

@Test func schemaEightRoundTripPreservesFiltersAndShortMetadata() throws {
    var snapshot = makeLocalSnapshot()
    snapshot.contentFilters = YouTubeLocalContentFilterPolicy.hiding(
        video: makeLocalMetadata(1, isShort: true),
        at: 1,
        in: snapshot.contentFilters
    ).filters
    snapshot.contentFilters.hidesShorts = true
    snapshot.history = [
        YouTubeLocalHistoryEntry(
            metadata: makeLocalMetadata(1, isShort: true),
            firstPlayedAt: 1,
            lastPlayedAt: 1
        ),
    ]

    let validated = try snapshot.validated()
    #expect(validated.schemaVersion == 8)
    let data = try JSONEncoder().encode(validated)
    let decoded = try JSONDecoder().decode(YouTubeLocalSnapshot.self, from: data)
    #expect(decoded == validated)
    #expect(decoded.contentFilters.hidesShorts)
    #expect(decoded.contentFilters.hiddenVideos.first?.metadata.isShort == true)
    #expect(decoded.history.first?.metadata.isShort == true)

    let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    #expect(object["contentFilters"] != nil)
    let history = try #require(object["history"] as? [[String: Any]])
    let metadata = try #require(history[0]["metadata"] as? [String: Any])
    #expect(metadata["isShort"] as? Bool == true)
}

@Test func schemaSevenMigrationAddsEmptyFiltersAndPreservesExistingSections() throws {
    var original = makeLocalSnapshot()
    original.schemaVersion = 7
    original.subscriptions = [
        YouTubeLocalSubscription(channelID: makeLocalChannelID(1), title: "Channel", addedAt: 1),
    ]
    original.history = [
        YouTubeLocalHistoryEntry(metadata: makeLocalMetadata(1), firstPlayedAt: 1, lastPlayedAt: 2),
    ]
    let data = try JSONEncoder().encode(original)
    var object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    #expect(object["contentFilters"] == nil)
    object["contentFilters"] = ["hidesShorts": true]

    let migrated = try JSONDecoder().decode(
        YouTubeLocalSnapshot.self,
        from: JSONSerialization.data(withJSONObject: object)
    ).validated()
    #expect(migrated.schemaVersion == 8)
    #expect(migrated.contentFilters == .empty)
    #expect(migrated.subscriptions == original.subscriptions)
    #expect(migrated.history == original.history)
    #expect(migrated.settings == original.settings)
    #expect(migrated.musicQueue == original.musicQueue)
}

private func makeFilterVideo(
    _ value: Int,
    channel: Int? = nil,
    isShort: Bool = false
) -> YouTubeUpNextItem {
    YouTubeUpNextItem(
        videoID: makeLocalID(value),
        title: "Video \(value)",
        channelName: channel.map { "Channel \($0)" },
        channelID: channel.map { makeLocalChannelID($0).rawValue },
        isShort: isShort
    )
}
