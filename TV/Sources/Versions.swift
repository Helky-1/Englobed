import EnglobeDCore
import StremioKit
import SwiftUI

struct VersionsView: View {
    @Environment(Session.self) private var session
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let choice: VersionChoice
    let play: (PlayRequest) -> Void

    @State var rows: [VersionRow] = []
    @State var selectedAddonID: String?
    @State var finished = false
    @State var error: String?
    @State private var partialLoadMessage: String?
    @State private var noSourceMessage: String?
    @State var opening: String?
    @State var failedOption: StreamOption?
    @State var fromStart = false
    @State var resumedVersionID: String?
    @State private var loadGeneration: UInt64 = 0
    @State private var openGeneration: UInt64 = 0
    @State private var loadedChoiceID: UUID?
    @Namespace var versionsScope

    var item: Item { choice.item }
    var resumeMs: Double? { (choice.startMs ?? 0) > 0 ? choice.startMs : nil }
    var partialLoadWarning: String? { partialLoadMessage }
    var noApplicableAddonsMessage: String? { noSourceMessage }

    var addons: [(id: String, name: String)] {
        var seen = Set<String>()
        var list: [(id: String, name: String)] = []
        for row in rows {
            if seen.insert(row.addonID).inserted {
                list.append((row.addonID, row.addonName))
            }
        }
        return list
    }

    var filteredRows: [VersionRow] {
        guard let selectedAddonID else { return rows }
        return rows.filter { $0.addonID == selectedAddonID }
    }

    var defaultVersionID: String? {
        if let resumedVersionID,
           filteredRows.contains(where: { $0.id == resumedVersionID && $0.isPlayable }) {
            return resumedVersionID
        }
        return filteredRows.first(where: \.isPlayable)?.id ?? filteredRows.first?.id
    }

    var body: some View {
        ZStack(alignment: .trailing) {
            Color.black.opacity(reduceTransparency ? 1 : 0.6).ignoresSafeArea()
            OptionsPanel(title: item.isEpisode ? (item.seriesName ?? item.displayTitle) : (item.name ?? ""),
                         onDismiss: { dismiss() }) {
                versionsContent
            }
        }
        .foregroundStyle(.white)
        .task(id: choice.id) {
            resumedVersionID = LastVersions.get(item.id)
            await load(refresh: false)
        }
        .onDisappear {
            invalidateOperations()
        }
        .onChange(of: rows.count) { _, _ in
            if let selectedAddonID, !addons.contains(where: { $0.id == selectedAddonID }) {
                self.selectedAddonID = nil
            }
        }
        .washed(by: choice.item)
    }

    @MainActor
    private func invalidateOperations() {
        loadGeneration &+= 1
        openGeneration &+= 1
        opening = nil
    }

    @MainActor
    private func isCurrentLoad(_ generation: UInt64, choiceID: UUID) -> Bool {
        !Task.isCancelled && generation == loadGeneration && choiceID == choice.id
    }

    @MainActor func load(refresh: Bool) async {
        invalidateOperations()
        let generation = loadGeneration
        let choiceID = choice.id
        let isNewChoice = loadedChoiceID != choiceID
        loadedChoiceID = choiceID
        error = nil
        partialLoadMessage = nil
        noSourceMessage = nil
        failedOption = nil
        finished = false
        if refresh || isNewChoice {
            rows = []
            selectedAddonID = nil
        }
        if item.isYouTubeVideo {
            finished = true
            let request = await YouTubeItemBridge.makePlayRequest(
                for: item,
                startMs: choice.startMs,
                queue: choice.queue
            )
            guard isCurrentLoad(generation, choiceID: choiceID) else { return }
            if let request {
                play(request)
            } else {
                error = YouTubeItemBridge.lastPlayError ?? L("This YouTube video didn't play.")
            }
            return
        }
        if session.services.installed.isEmpty {
            await session.refreshAddons()
        }
        guard isCurrentLoad(generation, choiceID: choiceID) else { return }
        let installed = session.services.installed
        guard !installed.isEmpty else {
            finished = true
            noSourceMessage = L("Aucun addon. Ajoutez-en sur Stremio puis rafraîchissez.")
            return
        }

        let type = item.isEpisode ? "series" : item.stremioType
        let id = item.stremioID
        let applicableAddons = installed.filter {
            $0.manifest.supports(resource: "stream", type: type, id: id)
        }
        guard !applicableAddons.isEmpty else {
            finished = true
            noSourceMessage = L("Aucun addon compatible avec ce contenu.")
            return
        }
        let service = session.services.streams

        var seen = Set<String>()
        var built: [VersionRow] = rows
        for row in built {
            seen.insert(row.option.dedupeKey)
        }
        var loadFailures: [AddonFailure] = []
        var successfulAddonIDs = Set<String>()
        for await event in service.streamEvents(type: type, id: id, addons: applicableAddons) {
            guard isCurrentLoad(generation, choiceID: choiceID) else { return }
            switch event {
            case .option(let option):
                successfulAddonIDs.insert(option.addonID)
                if seen.insert(option.dedupeKey).inserted {
                    built.append(VersionRow.make(option))
                    built.sort { StreamTriage.compare($0.option, $1.option) }
                    rows = built
                }
            case .addonEmpty(let addonID, _):
                successfulAddonIDs.insert(addonID)
            case .addonFailed(let failure):
                if !failure.isCancellation {
                    loadFailures.append(failure)
                }
            case .finished:
                break
            }
        }
        guard isCurrentLoad(generation, choiceID: choiceID) else { return }
        built.sort { StreamTriage.compare($0.option, $1.option) }
        rows = built
        if let selectedAddonID, !addons.contains(where: { $0.id == selectedAddonID }) {
            self.selectedAddonID = nil
        }
        finished = true

        let succeededCount = successfulAddonIDs.count
        let playable = rows.map(\.option).filter(\.isPlayableOnTV)
        let willAutoOpen = succeededCount > 0 && !refresh && choice.mode != .list && playable.count == 1

        // Distinguer échec total / succès partiel / vide réel : une annulation n'est jamais
        // affichée, un succès partiel n'est pas un échec total, un échec n'est pas un succès vide.
        if !loadFailures.isEmpty {
            if succeededCount == 0 {
                error = L("Couldn't load versions. Check your addons and try again.")
            } else if !willAutoOpen {
                // Résultats partiels : bandeau discret, ne masque pas les versions déjà reçues.
                // Pas de bandeau si l'auto-ouverture va lancer la lecture (évite un flash).
                partialLoadMessage = L("Some addons couldn't be reached.")
            }
        }

        if willAutoOpen, let only = playable.first {
            await open(
                only,
                expectedLoadGeneration: generation,
                expectedChoiceID: choiceID
            )
        }
    }

    @MainActor
    func requestOpen(_ option: StreamOption) {
        let expectedLoadGeneration = loadGeneration
        let expectedChoiceID = choice.id
        Task { @MainActor in
            await open(
                option,
                expectedLoadGeneration: expectedLoadGeneration,
                expectedChoiceID: expectedChoiceID
            )
        }
    }

    @MainActor
    private func open(
        _ option: StreamOption,
        expectedLoadGeneration: UInt64,
        expectedChoiceID: UUID
    ) async {
        guard !Task.isCancelled, option.isPlayableOnTV, opening == nil else { return }
        guard expectedLoadGeneration == loadGeneration, expectedChoiceID == choice.id else { return }
        openGeneration &+= 1
        let generation = openGeneration
        let choiceID = choice.id
        opening = option.id
        error = nil
        partialLoadMessage = nil
        failedOption = nil
        defer {
            if openGeneration == generation, choiceID == choice.id {
                opening = nil
            }
        }
        let request = await option.makePlayRequest(
            for: item,
            startMs: fromStart ? 0 : choice.startMs,
            queue: choice.queue
        )
        guard !Task.isCancelled, openGeneration == generation, choiceID == choice.id else { return }
        guard let request else {
            failedOption = option
            if option.stream.hasYouTubeReference {
                error = YouTubeItemBridge.lastPlayError ?? L("This YouTube video didn't play.")
            } else {
                error = L("This version didn't play")
            }
            return
        }
        LastVersions.set(item.id, request.source)
        play(request)
    }

    func clock(_ ms: Double) -> String {
        MediaFormat.clock(milliseconds: ms)
    }
}
