import Foundation

enum YouTubeLoadPhase: Equatable {
    case idle
    case loading
    case loaded
    case failed(String)
}
