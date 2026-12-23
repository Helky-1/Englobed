import Foundation
import YouTubeKit

extension PlayRequest {
    mutating func apply(youtube stream: YouTubeStream) {
        var updatedSource = source
        updatedSource.path = stream.url.absoluteString
        updatedSource.requiredHttpHeaders = stream.httpHeaders.isEmpty ? nil : stream.httpHeaders
        updatedSource.isInfiniteStream = stream.isLive ? true : nil
        source = updatedSource
        if let originalLanguage = stream.originalLanguage {
            audioLanguages = [originalLanguage]
        }
        youtubeCaptionTracks = stream.captionTracks
        youtubeChannelID = stream.channelID
        youtubeChannelName = stream.channelName
        youtubeQualityOptions = stream.qualityOptions
        youtubeSelectedQualityID = stream.selectedQualityID
        youtubeMaximumHeight = stream.requestedMaximumHeight
        youtubeClientName = stream.clientName
        youtubeResolutionID = stream.resolutionID
        youtubeStreamKind = stream.kind
        youtubeUsesLocalManifest = stream.isLocalManifest
    }

    var selectedYouTubeQuality: YouTubeQualityOption? {
        youtubeQualityOptions.first { $0.id == youtubeSelectedQualityID }
    }
}
