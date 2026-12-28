import Foundation

public struct AddonExtra: Codable, Hashable, Sendable {
    public var name: String
    public var isRequired: Bool?
    public var options: [String]?
    public var optionsLimit: Int?

    public init(name: String, isRequired: Bool? = nil, options: [String]? = nil, optionsLimit: Int? = nil) {
        self.name = name
        self.isRequired = isRequired
        self.options = options
        self.optionsLimit = optionsLimit
    }
}

public struct AddonCatalog: Codable, Hashable, Sendable {
    public var type: String
    public var id: String
    public var name: String?
    public var extra: [AddonExtra]?
    public var extraSupported: [String]?
    public var extraRequired: [String]?

    public init(type: String, id: String, name: String? = nil, extra: [AddonExtra]? = nil,
                extraSupported: [String]? = nil, extraRequired: [String]? = nil) {
        self.type = type
        self.id = id
        self.name = name
        self.extra = extra
        self.extraSupported = extraSupported
        self.extraRequired = extraRequired
    }

    /// Key unique addon+catalogue (type:id).
    public var catalogKey: String { "\(type):\(id)" }

    public var supportsSearch: Bool {
        if extra?.contains(where: { $0.name.caseInsensitiveCompare("search") == .orderedSame }) == true { return true }
        return extraSupported?.contains(where: { $0.caseInsensitiveCompare("search") == .orderedSame }) == true
    }

    public var supportsSkip: Bool {
        if extra?.contains(where: { $0.name.caseInsensitiveCompare("skip") == .orderedSame }) == true { return true }
        return extraSupported?.contains(where: { $0.caseInsensitiveCompare("skip") == .orderedSame }) == true
    }

    public var requiredExtraNames: Set<String> {
        var names = Set((extra ?? []).compactMap { extra -> String? in
            guard extra.isRequired == true else { return nil }
            return extra.name.lowercased()
        })
        for name in extraRequired ?? [] { names.insert(name.lowercased()) }
        return names
    }

    /// Accueil : ignorer les catalogues qui exigent un extra obligatoire.
    public var isHomeEligible: Bool { requiredExtraNames.isEmpty }

    /// Recherche : appelable avec `search` seul — aucun extra requis hors `search`.
    /// Inclut les catalogues qui filtrent sans déclarer `search` (ex. Cinemeta « Featured ») ;
    /// exclut ceux qui exigent `genre` / `skip` / etc., inutilisables sans ces extras.
    public var isSearchEligible: Bool {
        requiredExtraNames.subtracting(["search"]).isEmpty
    }

    /// Découvrir : pas de `search` obligatoire (réservé à la recherche).
    public var isDiscoverEligible: Bool {
        !requiredExtraNames.contains("search")
    }

    /// Extras filtrables (options déclarées), hors `search` / `skip`.
    public var discoverFilters: [AddonExtra] {
        (extra ?? []).filter { entry in
            let name = entry.name.lowercased()
            guard name != "search", name != "skip" else { return false }
            return !(entry.options ?? []).isEmpty
        }
    }
}

public struct AddonResource: Hashable, Sendable {
    public var name: String
    public var types: [String]?
    public var idPrefixes: [String]?

    public init(name: String, types: [String]? = nil, idPrefixes: [String]? = nil) {
        self.name = name
        self.types = types
        self.idPrefixes = idPrefixes
    }
}

extension AddonResource: Codable {
    public init(from decoder: Decoder) throws {
        if let name = try? decoder.singleValueContainer().decode(String.self) {
            self.name = name
            self.types = nil
            self.idPrefixes = nil
            return
        }
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        types = try c.decodeIfPresent([String].self, forKey: .types)
        idPrefixes = try c.decodeIfPresent([String].self, forKey: .idPrefixes)
    }

    public func encode(to encoder: Encoder) throws {
        if types == nil, idPrefixes == nil {
            var c = encoder.singleValueContainer()
            try c.encode(name)
            return
        }
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(name, forKey: .name)
        try c.encodeIfPresent(types, forKey: .types)
        try c.encodeIfPresent(idPrefixes, forKey: .idPrefixes)
    }

    private enum CodingKeys: String, CodingKey { case name, types, idPrefixes }
}

public struct AddonManifest: Codable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var version: String
    public var description: String?
    public var catalogs: [AddonCatalog]?
    public var resources: [AddonResource]?
    public var types: [String]?
    public var idPrefixes: [String]?
    public var logo: String?
    public var background: String?

    public init(id: String, name: String, version: String, description: String? = nil,
                catalogs: [AddonCatalog]? = nil, resources: [AddonResource]? = nil,
                types: [String]? = nil, idPrefixes: [String]? = nil,
                logo: String? = nil, background: String? = nil) {
        self.id = id
        self.name = name
        self.version = version
        self.description = description
        self.catalogs = catalogs
        self.resources = resources
        self.types = types
        self.idPrefixes = idPrefixes
        self.logo = logo
        self.background = background
    }

    public func supports(resource: String, type: String, id: String) -> Bool {
        guard let resources,
              let match = resources.first(where: { $0.name.caseInsensitiveCompare(resource) == .orderedSame })
        else { return false }
        let allowedTypes = match.types ?? types
        if let allowedTypes,
           !allowedTypes.contains(where: { $0.caseInsensitiveCompare(type) == .orderedSame }) {
            return false
        }
        let prefixes = match.idPrefixes ?? idPrefixes
        if let prefixes, !prefixes.isEmpty, !prefixes.contains(where: { id.hasPrefix($0) }) {
            return false
        }
        return true
    }
}

public struct AddonDescriptorFlags: Codable, Hashable, Sendable {
    public var official: Bool
    public var protected: Bool

    public init(official: Bool = false, protected: Bool = false) {
        self.official = official
        self.protected = protected
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        official = try c.decodeIfPresent(Bool.self, forKey: .official) ?? false
        protected = try c.decodeIfPresent(Bool.self, forKey: .protected) ?? false
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(official, forKey: .official)
        try c.encode(protected, forKey: .protected)
    }

    private enum CodingKeys: String, CodingKey { case official, protected }
}

public struct AddonCollectionEntry: Codable, Hashable, Sendable {
    public var transportUrl: String
    public var manifest: AddonManifest?
    public var flags: AddonDescriptorFlags

    public init(
        transportUrl: String,
        manifest: AddonManifest? = nil,
        flags: AddonDescriptorFlags = AddonDescriptorFlags()
    ) {
        self.transportUrl = transportUrl
        self.manifest = manifest
        self.flags = flags
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        transportUrl = try c.decode(String.self, forKey: .transportUrl)
        manifest = try c.decodeIfPresent(AddonManifest.self, forKey: .manifest)
        flags = try c.decodeIfPresent(AddonDescriptorFlags.self, forKey: .flags) ?? AddonDescriptorFlags()
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(transportUrl, forKey: .transportUrl)
        try c.encodeIfPresent(manifest, forKey: .manifest)
        try c.encode(flags, forKey: .flags)
    }

    public var baseURL: String {
        StremioPathEncoding.normalizeTransportURL(transportUrl)
    }

    private enum CodingKeys: String, CodingKey { case transportUrl, manifest, flags }
}

public struct AddonCollectionResult: Codable, Hashable, Sendable {
    public var addons: [AddonCollectionEntry]
}

public struct AddonCollectionSetResult: Codable, Hashable, Sendable {
    public var success: Bool
}
