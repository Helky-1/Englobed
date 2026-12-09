import EnglobeDCore
import Foundation
import IPTVKit
import Observation
import os

/// Prefetch EPG hors `@State` de la page — `busy` + couverture viewport (bandeau), pas chaque slice.
@Observable
@MainActor
final class LiveEPGPrefetchController {
    private(set) var busy = false
    private(set) var coveredCount = 0
    private(set) var targetCount = 0

    @ObservationIgnored private var pending: (ids: [String], limit: Int)?
    @ObservationIgnored private var running = false
    @ObservationIgnored private var drainTask: Task<Void, Never>?
    @ObservationIgnored private var lastKey: String?
    /// Latence tuile → premier programme (tranche visible). Une fois par session Live.
    @ObservationIgnored private var firstProgrammeSignpost: OSSignpostIntervalState?
    @ObservationIgnored private var firstProgrammeStartedAt: Date?
    @ObservationIgnored private var firstProgrammeLogged = false

    func request(ids: [String], limit: Int) {
        guard !ids.isEmpty else { return }
        let key = "\(ids.first ?? "")|\(ids.last ?? "")|\(ids.count)|\(limit)"
        pending = (ids, limit)
        targetCount = ids.count
        coveredCount = ids.count - IPTVStore.shared.missingEPGIds(in: ids, minProgrammes: limit).count
        beginFirstProgrammeLatencyIfNeeded(ids: ids)
        if key == lastKey, running || busy { return }
        lastKey = key
        guard !running else { return }
        drainTask = Task { await drain() }
    }

    /// Onglet quitté ou écran démonté : pas de prefetch orphelin.
    func cancel() {
        drainTask?.cancel()
        drainTask = nil
        pending = nil
    }

    private func drain() async {
        running = true
        busy = true
        defer {
            running = false
            busy = false
        }
        while let next = pending {
            if Task.isCancelled { return }
            pending = nil
            targetCount = next.ids.count
            await IPTVStore.shared.prefetchEPG(for: next.ids, limit: next.limit)
            if Task.isCancelled { return }
            coveredCount = next.ids.count
                - IPTVStore.shared.missingEPGIds(in: next.ids, minProgrammes: next.limit).count
            completeFirstProgrammeLatencyIfNeeded(ids: next.ids)
        }
        // Vague terminée sans programme : ferme le signpost pour éviter un intervalle ouvert.
        abandonFirstProgrammeLatencyIfNeeded()
    }

    private func beginFirstProgrammeLatencyIfNeeded(ids: [String]) {
        guard !firstProgrammeLogged, firstProgrammeStartedAt == nil else { return }
        let hasAnyProgramme = ids.contains { !IPTVStore.shared.epgEntries(for: $0).isEmpty }
        if hasAnyProgramme {
            // Tranche déjà peinte avec un programme (ex. tranche disque) — pas de latence utile.
            firstProgrammeLogged = true
            return
        }
        firstProgrammeStartedAt = Date()
        firstProgrammeSignpost = IPTVSignpost.begin("epg.firstProgramme")
    }

    private func completeFirstProgrammeLatencyIfNeeded(ids: [String]) {
        guard !firstProgrammeLogged, let started = firstProgrammeStartedAt else { return }
        let hasProgramme = ids.contains { id in
            !IPTVStore.shared.epgEntries(for: id).isEmpty
        }
        guard hasProgramme else { return }
        firstProgrammeLogged = true
        if let state = firstProgrammeSignpost {
            IPTVSignpost.end("epg.firstProgramme", state)
            firstProgrammeSignpost = nil
        }
        let ms = max(0, Int(Date().timeIntervalSince(started) * 1_000))
        AppLog.info("iptv", "epg.firstProgramme \(ms)ms")
    }

    private func abandonFirstProgrammeLatencyIfNeeded() {
        guard !firstProgrammeLogged, firstProgrammeSignpost != nil else { return }
        if let state = firstProgrammeSignpost {
            IPTVSignpost.end("epg.firstProgramme", state)
            firstProgrammeSignpost = nil
        }
        firstProgrammeStartedAt = nil
    }
}
