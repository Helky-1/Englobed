import Foundation
import StremioKit
// MARK: - Diagnostics

extension StremioLibraryBridge {
    // MARK: - Diagnostic réimport

    /// Après un pull forcé : inventaire + détail série/épisode (bitfield ↔ meta), erreurs en `warn`.
    /// `log(message, warn)` — utilisé par Réglages → Effacer puis réimporter.
    @MainActor
    static func logWatchedImportDiagnostics(
        items: [LibraryItem],
        session: Session,
        concurrency: Int = 3,
        log: @escaping (String, Bool) -> Void
    ) async {
        let films = items.filter { $0.type.caseInsensitiveCompare("movie") == .orderedSame }
        let series = items.filter { $0.type.caseInsensitiveCompare("series") == .orderedSame }
        let other = items.count - films.count - series.count
        let withBitfield = items.filter {
            let raw = $0.state.watched?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return !raw.isEmpty
        }.count
        log(
            "inventaire — \(items.count) entrées (\(films.count) films, \(series.count) séries\(other > 0 ? ", \(other) autres" : "")), \(withBitfield) avec state.watched",
            false
        )

        for film in films where hasWatchedSignal(film) {
            let st = film.state
            let mark = st.isWatched ? "VU" : "—"
            log(
                "film  \(film._id)  \(film.name)  flagged=\(st.flaggedWatched) times=\(st.timesWatched) offset=\(st.timeOffset)/\(st.duration)  → \(mark)",
                false
            )
        }

        let interesting = series.filter { hasWatchedSignal($0) || hasWatchedRaw($0) }
        log("diagnostic séries — \(interesting.count)/\(series.count) avec historique vu / bitfield", false)
        guard !interesting.isEmpty else { return }

        let addons = session.services.installed
        if addons.isEmpty {
            log("ERREUR addons vides — impossible de résoudre les épisodes (meta)", true)
        }

        let limit = max(1, concurrency)
        var index = 0
        var warnCount = 0
        var alignedTotal = 0

        while index < interesting.count {
            let end = min(index + limit, interesting.count)
            let batch = Array(interesting[index..<end])
            await withTaskGroup(of: SeriesDiag.self) { group in
                for library in batch {
                    group.addTask { @MainActor in
                        await diagnoseSeries(library, session: session, addons: addons)
                    }
                }
                for await diag in group {
                    emitSeriesDiag(diag, log: log)
                    warnCount += diag.warnings
                    alignedTotal += diag.alignedWatched
                }
            }
            index = end
        }

        log(
            "fin diagnostic — \(alignedTotal) épisode(s) VU aligné(s), \(warnCount) alerte(s)",
            warnCount > 0
        )
    }

    private struct SeriesDiagLine: Sendable {
        var text: String
        var warn: Bool
    }

    private struct SeriesDiag: Sendable {
        var header: String
        var lines: [SeriesDiagLine]
        var warnings: Int
        var alignedWatched: Int
    }

    private static func hasWatchedRaw(_ item: LibraryItem) -> Bool {
        let raw = item.state.watched?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return !raw.isEmpty
    }

    private static func hasWatchedSignal(_ item: LibraryItem) -> Bool {
        let st = item.state
        if st.flaggedWatched > 0 || st.timesWatched > 0 || st.timeOffset > 0 { return true }
        if st.isWatched { return true }
        return WatchedBitfield.watchedCount(st.watched) > 0
    }

    @MainActor
    private static func diagnoseSeries(
        _ library: LibraryItem,
        session: Session,
        addons: [InstalledAddon]
    ) async -> SeriesDiag {
        let raw = library.state.watched?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let parsed = WatchedBitfield.parse(library.state.watched)
        let rawBits = parsed.map { $0.bits.reduce(0) { $0 + ($1 ? 1 : 0) } } ?? 0
        var header =
            "série  \(library._id)  \(library.name)  flagged=\(library.state.flaggedWatched) times=\(library.state.timesWatched)"
        if let video = library.state.video_id, !video.isEmpty {
            header += "  video_id=\(video)"
        }
        if raw.isEmpty {
            header += "  bitfield=absente"
        } else if let parsed {
            header += "  bitfield=ok bitsBruts=\(rawBits) ancre=\(parsed.anchorVideoID) len=\(parsed.anchorLength)"
        } else {
            header += "  bitfield=ILLISIBLE (\(min(raw.count, 48)) car.)"
        }

        var lines: [SeriesDiagLine] = []
        var warnings = 0
        var alignedWatched = 0

        func line(_ text: String, warn: Bool = false) {
            lines.append(SeriesDiagLine(text: text, warn: warn))
            if warn { warnings += 1 }
        }

        if !raw.isEmpty && parsed == nil {
            line("  ERREUR parse bitfield — chaîne présente mais non décodable", warn: true)
        }

        if addons.isEmpty {
            line("  ERREUR meta impossible (aucun addon)", warn: true)
            return SeriesDiag(header: header, lines: lines, warnings: warnings, alignedWatched: 0)
        }

        let meta: StremioMeta
        do {
            meta = try await session.services.metas.meta(
                type: library.type.isEmpty ? "series" : library.type,
                id: library._id,
                addons: addons
            )
        } catch {
            line("  ERREUR meta: \(error.localizedDescription)", warn: true)
            return SeriesDiag(header: header, lines: lines, warnings: warnings, alignedWatched: 0)
        }

        let videos = meta.sortedVideos
        let episodeIDs = videos.map(\.id)
        line("  meta OK — \(videos.count) épisode(s) id=\(meta.id)")

        if let parsed {
            if WatchedBitfield.resolveAnchorIndex(parsed.anchorVideoID, in: episodeIDs) == nil {
                line(
                    "  ERREUR ancre introuvable dans meta: \(parsed.anchorVideoID) → realign = 0 VU",
                    warn: true
                )
            }
        } else if raw.isEmpty, library.state.flaggedWatched > 0 || library.state.timesWatched > 0 {
            line(
                "  ALERTE historique série sans bitfield — les coches épisode resteront vides",
                warn: true
            )
        }

        let flags = WatchedBitfield.realign(parsed: parsed, episodeIDs: episodeIDs)
        var bySeason: [Int: (vu: Int, total: Int)] = [:]
        for (index, video) in videos.enumerated() {
            let season = video.season ?? 0
            var bucket = bySeason[season] ?? (0, 0)
            bucket.total += 1
            var played = index < flags.count && flags[index]
            if library.state.video_id == video.id, library.state.isWatched {
                played = true
            }
            if played {
                bucket.vu += 1
                alignedWatched += 1
                let s = video.season.map(String.init) ?? "?"
                let e = video.episode.map(String.init) ?? "?"
                let title = (video.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let suffix = title.isEmpty ? "" : "  \(title)"
                line("  S\(s)E\(e)  \(video.id)\(suffix)  VU")
            }
            bySeason[season] = bucket
        }

        if rawBits > 0, alignedWatched == 0 {
            line(
                "  ERREUR \(rawBits) bit(s) brut(s) mais 0 épisode VU après realign (meta/ancre/offset)",
                warn: true
            )
        }

        let seasonSummary = bySeason.keys.sorted().map { s in
            let b = bySeason[s]!
            return "S\(s)=\(b.vu)/\(b.total)"
        }.joined(separator: " ")
        if !seasonSummary.isEmpty {
            line("  résumé saisons: \(seasonSummary)  total VU=\(alignedWatched)/\(videos.count)")
        }

        return SeriesDiag(
            header: header,
            lines: lines,
            warnings: warnings,
            alignedWatched: alignedWatched
        )
    }

    private static func emitSeriesDiag(
        _ diag: SeriesDiag,
        log: (String, Bool) -> Void
    ) {
        log(diag.header, diag.warnings > 0 && diag.alignedWatched == 0)
        for line in diag.lines {
            log(line.text, line.warn)
        }
    }
}
