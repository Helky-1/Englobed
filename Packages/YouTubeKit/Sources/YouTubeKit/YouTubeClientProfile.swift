import Foundation

/// The client identity used for one InnerTube player request.
/// These are player client profiles, not user OAuth credentials.
public struct YouTubeClientProfile: Sendable {
    public let name: String
    public let id: String
    public let version: String
    public let userAgent: String
    public let apiKey: String?
    public let context: [String: String]
    public let prefersHLS: Bool

    public init(
        name: String,
        id: String,
        version: String,
        userAgent: String,
        apiKey: String? = nil,
        context: [String: String] = [:],
        prefersHLS: Bool
    ) {
        self.name = name
        self.id = id
        self.version = version
        self.userAgent = userAgent
        self.apiKey = apiKey
        self.context = context
        self.prefersHLS = prefersHLS
    }

    public static let visionOS = YouTubeClientProfile(
        name: "VISIONOS",
        id: "101",
        version: "1.02",
        userAgent: "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15",
        context: [
            "deviceMake": "Apple",
            "deviceModel": "RealityDevice17,1",
            "osName": "visionOS",
            "osVersion": "26.5.23O471",
        ],
        prefersHLS: true
    )

    /// The Android profile is kept as a fallback for the existing EnglobeD
    /// trailer resolver. Its public player key is not an OAuth client secret.
    public static let android = YouTubeClientProfile(
        name: "ANDROID",
        id: "3",
        version: "20.10.41",
        userAgent: "com.google.android.youtube/20.10.41 (Linux; U; Android 11) gzip",
        apiKey: "AIzaSyA8eiZmM1FaDVjRy-df2KTyQ_vz_yYM39w",
        context: [
            "deviceMake": "Google",
            "deviceModel": "Pixel 5",
            "osName": "Android",
            "osVersion": "11",
            "androidSdkVersion": "30",
            "platform": "MOBILE",
        ],
        prefersHLS: false
    )

    public static let defaultClients: [YouTubeClientProfile] = [visionOS, android]
}
