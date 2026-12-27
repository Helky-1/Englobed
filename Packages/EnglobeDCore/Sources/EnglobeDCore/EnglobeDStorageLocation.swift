import Foundation

public struct EnglobeDStorageLocation: Equatable, Sendable {
    public let directory: URL
    public let legacyDirectory: URL?

    public init?(fileManager: FileManager = .default) {
        self.init(
            cachesDirectory: fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first,
            applicationSupportDirectory: fileManager.urls(
                for: .applicationSupportDirectory,
                in: .userDomainMask
            ).first
        )
    }

    public init?(cachesDirectory: URL?, applicationSupportDirectory: URL?) {
        guard let cachesDirectory else { return nil }
        directory = cachesDirectory.appendingPathComponent("EnglobeD", isDirectory: true)
        legacyDirectory = applicationSupportDirectory?
            .appendingPathComponent("EnglobeD", isDirectory: true)
    }

    public static func readableFile(
        primary: URL,
        legacy: URL?,
        fileManager: FileManager = .default
    ) -> URL {
        if fileManager.fileExists(atPath: primary.path) { return primary }
        guard let legacy, fileManager.fileExists(atPath: legacy.path) else { return primary }
        return legacy
    }
}
