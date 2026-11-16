import Foundation

public enum AddonURLBuilder {
    public static func manifest(base: String) -> URL? {
        URL(string: StremioPathEncoding.normalizeTransportURL(base) + "/manifest.json")
    }

    public static func catalog(base: String, type: String, catalogID: String, search: String? = nil, skip: Int? = nil) -> URL? {
        let root = StremioPathEncoding.normalizeTransportURL(base)
        let t = StremioPathEncoding.pathSegment(type)
        let c = StremioPathEncoding.pathSegment(catalogID)
        if let extras = StremioPathEncoding.extrasSegment(search: search, skip: skip) {
            return URL(string: "\(root)/catalog/\(t)/\(c)/\(extras).json")
        }
        return URL(string: "\(root)/catalog/\(t)/\(c).json")
    }

    public static func meta(base: String, type: String, id: String) -> URL? {
        resource(base: base, name: "meta", type: type, id: id)
    }

    public static func stream(base: String, type: String, id: String) -> URL? {
        resource(base: base, name: "stream", type: type, id: id)
    }

    public static func subtitles(base: String, type: String, id: String) -> URL? {
        resource(base: base, name: "subtitles", type: type, id: id)
    }

    private static func resource(base: String, name: String, type: String, id: String) -> URL? {
        let root = StremioPathEncoding.normalizeTransportURL(base)
        let t = StremioPathEncoding.pathSegment(type)
        let i = StremioPathEncoding.pathSegment(id)
        return URL(string: "\(root)/\(name)/\(t)/\(i).json")
    }
}
