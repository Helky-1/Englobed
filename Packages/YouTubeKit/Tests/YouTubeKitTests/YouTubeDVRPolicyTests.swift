import Foundation
import Testing
@testable import YouTubeKit

@Test func dvrSeekIsClampedToTheActualPublishableRange() {
    let range = 100.0...400.0

    #expect(YouTubeDVRPolicy.seekTarget(position: 150, offset: -100, range: range) == 100)
    #expect(YouTubeDVRPolicy.seekTarget(position: 350, offset: 100, range: range) == 400)
    #expect(YouTubeDVRPolicy.seekTarget(position: 200, offset: 25, range: range) == 225)
    #expect(YouTubeDVRPolicy.seekTarget(position: 200, range: range) == 200)
}

@Test func dvrSeekRejectsMissingInvalidAndNonFiniteRanges() {
    #expect(YouTubeDVRPolicy.seekTarget(position: 10, range: nil) == nil)
    #expect(YouTubeDVRPolicy.seekTarget(position: 10, range: 20...20) == nil)
    let reversed = ClosedRange<Double>(uncheckedBounds: (20, 10))
    #expect(YouTubeDVRPolicy.seekTarget(position: 10, range: reversed) == nil)
    #expect(YouTubeDVRPolicy.seekTarget(position: .nan, range: 0...100) == nil)
    #expect(YouTubeDVRPolicy.seekTarget(position: 10, offset: .infinity, range: 0...100) == nil)
    #expect(YouTubeDVRPolicy.seekTarget(position: 10, range: 0...Double.infinity) == nil)
}

@Test func returnToLiveIsShownOnlyBehindARealEditableWindow() {
    let range = 100.0...400.0

    #expect(YouTubeDVRPolicy.shouldShowReturnToLive(
        behindLiveSeconds: 5,
        isAtLiveEdge: false,
        range: range
    ))
    #expect(!YouTubeDVRPolicy.shouldShowReturnToLive(
        behindLiveSeconds: 5,
        isAtLiveEdge: true,
        range: range
    ))
    #expect(!YouTubeDVRPolicy.shouldShowReturnToLive(
        behindLiveSeconds: 0.5,
        isAtLiveEdge: false,
        range: range
    ))
    #expect(!YouTubeDVRPolicy.shouldShowReturnToLive(
        behindLiveSeconds: 5,
        isAtLiveEdge: false,
        range: nil
    ))
    #expect(!YouTubeDVRPolicy.shouldShowReturnToLive(
        behindLiveSeconds: .nan,
        isAtLiveEdge: false,
        range: range
    ))
}
