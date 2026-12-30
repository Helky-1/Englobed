import Foundation

// MARK: - DTOs

public struct XtreamAuthPayload: Decodable, Sendable {
    public struct UserInfo: Decodable, Sendable {
        public var username: String?
        public var status: String?
        public var exp_date: String?
        public var max_connections: String?
        public var active_cons: String?
    }

    public struct ServerInfo: Decodable, Sendable {
        public var url: String?
        public var port: String?
        public var https_port: String?
        public var server_protocol: String?

        public init(
            url: String? = nil,
            port: String? = nil,
            https_port: String? = nil,
            server_protocol: String? = nil
        ) {
            self.url = url
            self.port = port
            self.https_port = https_port
            self.server_protocol = server_protocol
        }
    }

    public var user_info: UserInfo?
    public var server_info: ServerInfo?

    public init(user_info: UserInfo? = nil, server_info: ServerInfo? = nil) {
        self.user_info = user_info
        self.server_info = server_info
    }
}

struct XtreamCategoryDTO: Decodable {
    var category_id: FlexString
    var category_name: String

    enum CodingKeys: String, CodingKey {
        case category_id, category_name
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        category_id = try c.decode(FlexString.self, forKey: .category_id)
        category_name = try c.decode(String.self, forKey: .category_name)
    }
}

struct XtreamLiveDTO: Decodable {
    var num: Int?
    var name: String
    var stream_type: String?
    var stream_id: FlexInt
    var stream_icon: String?
    var epg_channel_id: String?
    var category_id: FlexString?
}

/// Panels Xtream envoient parfois ids en Int, parfois en String.
struct FlexString: Decodable {
    let value: String
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let s = try? c.decode(String.self) { value = s; return }
        if let i = try? c.decode(Int.self) { value = String(i); return }
        value = ""
    }
}

struct FlexInt: Decodable {
    let value: Int
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let i = try? c.decode(Int.self) { value = i; return }
        if let s = try? c.decode(String.self), let i = Int(s) { value = i; return }
        value = 0
    }
}

struct XtreamEPGDTO: Decodable {
    var title: String?
    var description: String?
    var start: String?
    var end: String?
    var start_timestamp: String?
    var stop_timestamp: String?

    var startDate: Date? {
        if let start_timestamp, let t = TimeInterval(start_timestamp) { return Date(timeIntervalSince1970: t) }
        return parseXtreamDate(start)
    }

    var endDate: Date? {
        if let stop_timestamp, let t = TimeInterval(stop_timestamp) { return Date(timeIntervalSince1970: t) }
        return parseXtreamDate(end)
    }
}

private func parseXtreamDate(_ text: String?) -> Date? {
    guard let text, !text.isEmpty else { return nil }
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
    return formatter.date(from: text)
}
