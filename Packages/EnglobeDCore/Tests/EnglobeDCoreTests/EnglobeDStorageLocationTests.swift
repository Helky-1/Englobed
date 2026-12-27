import Foundation
import Testing
@testable import EnglobeDCore

@Test func storageLocationPrefersCachesAndKeepsLegacyReadPath() {
    let caches = URL(fileURLWithPath: "/tmp/Library/Caches", isDirectory: true)
    let applicationSupport = URL(fileURLWithPath: "/tmp/Library/Application Support", isDirectory: true)

    let location = EnglobeDStorageLocation(
        cachesDirectory: caches,
        applicationSupportDirectory: applicationSupport
    )

    #expect(location?.directory == caches.appendingPathComponent("EnglobeD", isDirectory: true))
    #expect(
        location?.legacyDirectory == applicationSupport.appendingPathComponent("EnglobeD", isDirectory: true)
    )
}

@Test func storageLocationDoesNotFallBackToApplicationSupport() {
    let applicationSupport = URL(fileURLWithPath: "/tmp/Library/Application Support", isDirectory: true)

    let location = EnglobeDStorageLocation(
        cachesDirectory: nil,
        applicationSupportDirectory: applicationSupport
    )

    #expect(location == nil)
}

@Test func storageLocationAllowsMissingLegacyDirectory() {
    let caches = URL(fileURLWithPath: "/tmp/Library/Caches", isDirectory: true)

    let location = EnglobeDStorageLocation(
        cachesDirectory: caches,
        applicationSupportDirectory: nil
    )

    #expect(location?.directory == caches.appendingPathComponent("EnglobeD", isDirectory: true))
    #expect(location?.legacyDirectory == nil)
}

@Test func readableFileUsesLegacyOnlyWhenPrimaryIsMissing() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let primary = directory.appendingPathComponent("snapshot-v7.json")
    let legacy = directory.appendingPathComponent("legacy-snapshot-v7.json")
    try Data("legacy".utf8).write(to: legacy)

    #expect(EnglobeDStorageLocation.readableFile(primary: primary, legacy: legacy) == legacy)

    try Data("primary".utf8).write(to: primary)

    #expect(EnglobeDStorageLocation.readableFile(primary: primary, legacy: legacy) == primary)
}
