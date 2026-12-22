import Foundation
import Testing
@testable import YouTubeKit

private func progress(
    _ positionMs: Double,
    _ durationMs: Double = 120_000,
    updatedAt: TimeInterval = 1
) -> YouTubeProgress {
    YouTubeProgress(positionMs: positionMs, durationMs: durationMs, updatedAt: updatedAt)
}

@Test func progressResumesUnfinishedVideoAfterMinimumPosition() {
    #expect(YouTubeProgressPolicy.resumeMs(for: progress(30_000)) == 30_000)
    #expect(YouTubeProgressPolicy.resumeMs(for: progress(4_999)) == nil)
    #expect(YouTubeProgressPolicy.resumeMs(for: progress(0)) == nil)
}

@Test func progressDoesNotResumeCompletedOrInvalidVideo() {
    #expect(YouTubeProgressPolicy.resumeMs(for: progress(114_000)) == nil)
    #expect(YouTubeProgressPolicy.resumeMs(for: progress(120_000)) == nil)
    #expect(YouTubeProgressPolicy.resumeMs(for: progress(30_000, 0)) == nil)
    #expect(YouTubeProgressPolicy.shouldStore(positionMs: -1, durationMs: 120_000) == false)
    #expect(YouTubeProgressPolicy.shouldStore(positionMs: .infinity, durationMs: 120_000) == false)
}

@Test func progressEvictsOldestEntriesAboveLimit() {
    let entries = [
        "a": progress(10_000, updatedAt: 1),
        "b": progress(20_000, updatedAt: 3),
        "c": progress(30_000, updatedAt: 2),
    ]

    let result = YouTubeProgressPolicy.evictingOldest(entries, limit: 2)

    #expect(result.count == 2)
    #expect(result["a"] == nil)
    #expect(result["b"] != nil)
    #expect(result["c"] != nil)
    #expect(YouTubeProgressPolicy.evictingOldest(entries, limit: 0).isEmpty)
}

@Test func progressCodableRoundTrip() throws {
    let original = progress(30_000, updatedAt: 123)
    let data = try JSONEncoder().encode(original)
    let decoded = try JSONDecoder().decode(YouTubeProgress.self, from: data)

    #expect(decoded == original)
}
