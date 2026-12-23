import Foundation
import Testing
@testable import YouTubeKit

@Test func defaultPlaybackChainContainsFourDistinctClients() {
    #expect(YouTubeClientProfile.defaultClients.map(\.name) == ["VISIONOS", "ANDROID", "ANDROID_VR", "IOS"])
    #expect(YouTubePlaybackConfiguration.bundled.isValid)
}

@Test func playbackConfigurationSurvivesCodableRoundTrip() throws {
    let data = try JSONEncoder().encode(YouTubePlaybackConfiguration.bundled)
    let decoded = try JSONDecoder().decode(YouTubePlaybackConfiguration.self, from: data)
    #expect(decoded == YouTubePlaybackConfiguration.bundled)
}

@Test func playbackConfigurationRejectsDuplicateClients() {
    let configuration = YouTubePlaybackConfiguration(
        version: 1,
        clients: [YouTubeClientProfile.android, YouTubeClientProfile.android]
    )
    #expect(!configuration.isValid)
}
