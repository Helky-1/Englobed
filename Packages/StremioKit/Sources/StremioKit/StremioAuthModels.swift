import Foundation

public struct LinkCreateResult: Codable, Hashable, Sendable {
    public var code: String
    public var link: String
    public var qrcode: String?

    public init(code: String, link: String, qrcode: String? = nil) {
        self.code = code
        self.link = link
        self.qrcode = qrcode
    }

    public var isValid: Bool {
        !code.isEmpty && URL(string: link) != nil
    }
}

public struct LinkAuthResult: Codable, Hashable, Sendable {
    public var authKey: String
}

public struct StremioUser: Codable, Hashable, Sendable {
    public var id: String
    public var email: String

    public init(id: String, email: String) {
        self.id = id
        self.email = email
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let v = try c.decodeIfPresent(String.self, forKey: ._id) {
            id = v
        } else {
            id = try c.decode(String.self, forKey: .id)
        }
        email = try c.decode(String.self, forKey: .email)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: ._id)
        try c.encode(email, forKey: .email)
    }

    private enum CodingKeys: String, CodingKey {
        case _id, id, email
    }
}
