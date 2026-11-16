import Combine
import Foundation
import IPTVKit
import SwiftUI

/// Catalogue IPTV partagé (une source). Charge à la demande ; EPG selon politique anti-ban.
@MainActor
final class IPTVStore: ObservableObject {
    static let shared = IPTVStore()

    @Published private(set) var snapshot: IPTVCatalogSnapshot?
    @Published private(set) var loading = false
    @Published private(set) var error: String?
    @Published private(set) var configured = IPTVKeychain.isConfigured

    private var service: IPTVCatalogService?
    private var barrier = IPTVConnectionBarrier(maxConnections: 1)
    private var loadTask: Task<Void, Never>?

    var isReady: Bool { configured && snapshot != nil }

    func credentialsChanged() {
        configured = IPTVKeychain.isConfigured
        service = nil
        snapshot = nil
        error = nil
        if configured {
            Task { await reload(force: true) }
        }
    }

    func reload(force: Bool = false) async {
        guard let creds = IPTVKeychain.credentials, creds.isComplete else {
            configured = false
            snapshot = nil
            service = nil
            error = L("Configurez un compte IPTV dans Réglages → Compte.")
            return
        }
        configured = true
        if service == nil || force {
            service = IPTVCatalogService(credentials: creds)
        }
        guard let service else { return }
        if let existing = loadTask {
            await existing.value
            if !force, snapshot != nil { return }
        }
        loading = true
        error = nil
        let task = Task { @MainActor in
            do {
                let loaded = try await service.load(force: force)
                snapshot = loaded
                barrier = IPTVConnectionBarrier(maxConnections: loaded.maxConnections)
            } catch {
                self.error = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
            loading = false
        }
        loadTask = task
        await task.value
        loadTask = nil
    }

    func refreshEPG(force: Bool = false, foregroundResume: Bool = false) async {
        guard let service else { return }
        if let updated = await service.refreshEPGIfNeeded(force: force, foregroundResume: foregroundResume) {
            snapshot = updated
        }
    }

    func prefetchEPG(for channelIds: [String]) async {
        guard let service else { return }
        let map = await service.prefetchShortEPG(for: channelIds, limit: 2)
        guard !map.isEmpty, var current = snapshot else { return }
        for (id, list) in map {
            current.epgByChannel[id] = list
        }
        snapshot = current
    }

    /// Ouvre un flux seulement sur sélection confirmée (B.3).
    func beginPlayback(trigger: IPTVPlayTrigger = .confirmedSelection) -> Bool {
        barrier.open(trigger: trigger)
    }

    func endPlayback() {
        barrier.close()
    }

    func channel(id: String) -> IPTVChannel? {
        snapshot?.channels.first { $0.id == id }
    }

    func orderedChannels(categoryId: String?) -> [IPTVChannel] {
        guard let snapshot else { return [] }
        if categoryId == IPTVCatalogService.recentCategoryId {
            let recent = RecentChannels.ids
            let byId = Dictionary(uniqueKeysWithValues: snapshot.channels.map { ($0.id, $0) })
            return recent.compactMap { byId[$0] }
        }
        return snapshot.channels(inCategory: categoryId)
    }

    func playbackURL(for channel: IPTVChannel) async throws -> URL {
        guard let service else { throw IPTVError.incompleteCredentials }
        return try await service.playbackURL(for: channel)
    }

    func makePlayRequest(for item: Item) async -> PlayRequest? {
        guard item.isChannel, let channel = channel(id: item.id) ?? channelMatching(item) else { return nil }
        guard beginPlayback(trigger: .confirmedSelection) else { return nil }
        do {
            let url = try await playbackURL(for: channel)
            var enriched = item
            if enriched.name == nil { enriched.name = channel.name }
            if let logo = channel.logoURL?.absoluteString {
                enriched.imageTags = ["primary": logo]
            }
            if let now = snapshot?.nowAndNext(for: channel.id).now {
                enriched.currentProgram = Programme(
                    id: now.id,
                    name: now.title,
                    episodeTitle: nil,
                    startDate: ISO8601DateFormatter().string(from: now.start),
                    endDate: ISO8601DateFormatter().string(from: now.end)
                )
            }
            let source = MediaSource(
                id: channel.id,
                name: channel.name,
                path: url.absoluteString,
                isInfiniteStream: true
            )
            RecentChannels.note(channel.id)
            return PlayRequest(item: enriched, source: source, playSessionId: nil, startMs: nil)
        } catch {
            endPlayback()
            return nil
        }
    }

    func zap(from currentId: String, step: Int, categoryId: String? = nil) -> Item? {
        let list = orderedChannels(categoryId: categoryId ?? UserDefaults.standard.string(forKey: "live.group"))
        guard let index = list.firstIndex(where: { $0.id == currentId }), list.count > 1 else {
            let all = snapshot?.channels ?? []
            guard let index = all.firstIndex(where: { $0.id == currentId }), all.count > 1 else { return nil }
            let next = all[(index + step + all.count) % all.count]
            return next.asItem()
        }
        let next = list[(index + step + list.count) % list.count]
        return next.asItem()
    }

    private func channelMatching(_ item: Item) -> IPTVChannel? {
        snapshot?.channels.first { $0.name == item.name }
    }
}

extension IPTVChannel {
    func asItem(now: IPTVEPGEntry? = nil) -> Item {
        var item = Item(id: id, name: name, type: "TvChannel")
        if let logoURL {
            item.imageTags = ["primary": logoURL.absoluteString]
        }
        if let now {
            item.currentProgram = Programme(
                id: now.id,
                name: now.title,
                episodeTitle: nil,
                startDate: ISO8601DateFormatter().string(from: now.start),
                endDate: ISO8601DateFormatter().string(from: now.end)
            )
            item.overview = now.summary
        }
        item.locationType = "File"
        return item
    }
}
