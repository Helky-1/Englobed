import Foundation

public struct YouTubeClientProfile: Codable, Equatable, Sendable {
    public let name: String
    public let id: String
    public let version: String
    public let userAgent: String
    public let context: [String: String]
    public let prefersHLS: Bool

    public init(
        name: String,
        id: String,
        version: String,
        userAgent: String,
        context: [String: String] = [:],
        prefersHLS: Bool
    ) {
        self.name = name
        self.id = id
        self.version = version
        self.userAgent = userAgent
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

    public static let android = YouTubeClientProfile(
        name: "ANDROID",
        id: "3",
        version: "20.10.41",
        userAgent: "com.google.android.youtube/20.10.41 (Linux; U; Android 11) gzip",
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

    public static let androidVR = YouTubeClientProfile(
        name: "ANDROID_VR",
        id: "28",
        version: "1.60.19",
        userAgent: "com.google.android.apps.youtube.vr.oculus/1.60.19 (Linux; U; Android 12L; Quest 3) gzip",
        context: [
            "deviceMake": "Oculus",
            "deviceModel": "Quest 3",
            "osName": "Android",
            "osVersion": "12L",
            "androidSdkVersion": "32",
        ],
        prefersHLS: false
    )

    public static let ios = YouTubeClientProfile(
        name: "IOS",
        id: "5",
        version: "20.10.4",
        userAgent: "com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18.3 like Mac OS X;)",
        context: [
            "deviceMake": "Apple",
            "deviceModel": "iPhone16,2",
            "osName": "iOS",
            "osVersion": "18.3",
        ],
        prefersHLS: true
    )

    public static let defaultClients: [YouTubeClientProfile] = [visionOS, android, androidVR, ios]
}
