import EnglobeDCore
import StremioKit
import SwiftUI

// Choix de version : streams Stremio en parallèle, UI ouverte immédiatement.

struct VersionsView: View {
    @Environment(Session.self) private var session
    @Environment(\.dismiss) private var dismiss
    let choice: VersionChoice
    let play: (PlayRequest) -> Void

    @State private var rows: [VersionRow] = []
    @State private var selectedAddonID: String?
    @State private var finished = false
    @State private var error: String?
    @State private var opening: String?
    @State private var fromStart = false
    @FocusState private var focusedVersion: String?

    private var item: Item { choice.item }
    private var resumeMs: Double? { (choice.startMs ?? 0) > 0 ? choice.startMs : nil }

    /// Onglets : uniquement les addons qui ont déjà au moins un résultat (jamais vide).
    private var addons: [(id: String, name: String)] {
        var seen = Set<String>()
        var list: [(id: String, name: String)] = []
        for row in rows {
            if seen.insert(row.addonID).inserted {
                list.append((row.addonID, row.addonName))
            }
        }
        return list
    }

    private var filteredRows: [VersionRow] {
        guard let selectedAddonID else { return rows }
        return rows.filter { $0.addonID == selectedAddonID }
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
            VStack(spacing: 0) {
                header
                addonBar
                list
            }
            .frame(width: Theme.px(896))
            .frame(maxHeight: Theme.px(612))
            .background(alignment: .top) {
                ZStack(alignment: .top) {
                    Color(white: 17 / 255)
                    banner
                }
            }
            .clipShape(.rect(cornerRadius: Theme.px(16)))
            .overlay {
                RoundedRectangle(cornerRadius: Theme.px(16))
                    .stroke(.white.opacity(0.1), lineWidth: Theme.px(1))
            }
            .shadow(color: .black.opacity(0.6), radius: Theme.px(40))
        }
        .foregroundStyle(.white)
        .task { await load(refresh: false) }
        .onChange(of: selectedAddonID) { _, _ in
            focusedVersion = filteredRows.first?.id
        }
        .onChange(of: rows.count) { _, _ in
            if let selectedAddonID, !addons.contains(where: { $0.id == selectedAddonID }) {
                self.selectedAddonID = nil
            }
        }
        .onExitCommand { dismiss() }
        .washed(by: choice.item)
    }

    private var banner: some View {
        ZStack {
            RemoteImage(url: ArtURL.backdrop(item, height: 540))
                .opacity(0.25)
            LinearGradient(
                colors: [Color(white: 17 / 255).opacity(0.3), Color(white: 17 / 255).opacity(0.7), Color(white: 17 / 255)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .frame(maxWidth: .infinity)
        .frame(height: Theme.px(180))
        .clipped()
        .allowsHitTesting(false)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: Theme.px(12)) {
            VStack(alignment: .leading, spacing: Theme.px(4)) {
                Text(item.isEpisode ? (item.seriesName ?? item.displayTitle) : (item.name ?? ""))
                    .font(Theme.font(Theme.xl, .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                if let line = item.isEpisode ? item.displayTitle : item.productionYear.map(String.init) {
                    Text(line).font(Theme.font(Theme.sm)).foregroundStyle(Theme.gray400)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
            }
            HStack(spacing: Theme.px(8)) {
                Text(finished
                     ? L("%ld versions", filteredRows.count)
                     : L("Finding versions"))
                    .font(Theme.font(Theme.sm))
                    .foregroundStyle(Theme.gray400)
                if !finished { ProgressView().scaleEffect(0.7) }
                Spacer()
                Button {
                    Task { await load(refresh: true) }
                } label: {
                    Image(systemName: "arrow.triangle.2.circlepath")
                }
                .buttonStyle(CircleIconStyle())
                .disabled(!finished && error == nil && rows.isEmpty)
            }
            .focusSection()
            if let error, !rows.isEmpty {
                ErrorText(text: error)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let resumeMs {
                HStack(spacing: Theme.px(4)) {
                    Button(L("Resume from %@", "\(clock(resumeMs))")) { fromStart = false }
                        .buttonStyle(SegmentStyle(selected: !fromStart))
                    Button(L("From the start")) { fromStart = true }
                        .buttonStyle(SegmentStyle(selected: fromStart))
                }
                .padding(Theme.px(4))
                .background(.black.opacity(0.4), in: Capsule())
                .focusSection()
            }
        }
        .padding(.horizontal, Theme.px(20))
        .padding(.top, Theme.px(20))
        .padding(.bottom, Theme.px(12))
    }

    @ViewBuilder
    private var addonBar: some View {
        let tabs = addons
        if tabs.count > 1 {
            ScrollView(.horizontal) {
                HStack(spacing: Theme.px(8)) {
                    Button(L("All")) {
                        selectedAddonID = nil
                    }
                    .buttonStyle(SoftPillStyle(selected: selectedAddonID == nil))
                    ForEach(tabs, id: \.id) { addon in
                        Button(addon.name) {
                            selectedAddonID = addon.id
                        }
                        .buttonStyle(SoftPillStyle(selected: selectedAddonID == addon.id))
                    }
                }
                .padding(.horizontal, Theme.px(20))
                .padding(.bottom, Theme.px(8))
            }
            .scrollClipDisabled()
            .focusSection()
        }
    }

    @ViewBuilder private var list: some View {
        let shown = filteredRows
        let hideAddonName = selectedAddonID != nil
        if !shown.isEmpty {
            ScrollView {
                LazyVStack(spacing: Theme.px(6)) {
                    ForEach(shown) { row in
                        if row.isPlayable {
                            Button {
                                Task { await open(row.option) }
                            } label: {
                                VersionCard(
                                    row: row,
                                    opening: opening == row.id,
                                    showsAddonName: !hideAddonName,
                                    highlighted: focusedVersion == row.id
                                )
                            }
                            .buttonStyle(VersionCardStyle())
                            .disabled(opening != nil)
                            .focused($focusedVersion, equals: row.id)
                        } else {
                            VersionCard(row: row, opening: false, showsAddonName: !hideAddonName, highlighted: false)
                                .focusable(false)
                                .accessibilityHidden(false)
                        }
                    }
                }
                .padding(.horizontal, Theme.px(20))
                .padding(.vertical, Theme.px(8))
            }
            .scrollClipDisabled()
            .focusSection()
            .onAppear { focusedVersion = shown.first(where: \.isPlayable)?.id ?? shown.first?.id }
        } else if selectedAddonID != nil, !rows.isEmpty {
            VStack(spacing: Theme.px(16)) {
                Text(finished
                     ? L("No playable versions found. Only streams with a link play: use debrid or Usenet.")
                     : L("Searching your addons…"))
                    .font(Theme.font(Theme.base))
                    .foregroundStyle(Theme.gray400)
                    .multilineTextAlignment(.center)
                if !finished { ProgressView() }
                Button(L("All")) { selectedAddonID = nil }.buttonStyle(SoftPillStyle())
            }
            .padding(Theme.px(40))
        } else if let error {
            VStack(spacing: Theme.px(16)) {
                ErrorText(text: error)
                Button(L("Try again")) { Task { await load(refresh: true) } }.buttonStyle(SoftPillStyle())
            }
            .padding(Theme.px(40))
        } else if finished {
            VStack(spacing: Theme.px(16)) {
                Text(L("No playable versions found. Only streams with a link play: use debrid or Usenet."))
                    .font(Theme.font(Theme.base))
                    .foregroundStyle(Theme.gray400)
                    .multilineTextAlignment(.center)
                Button(L("Search again")) { Task { await load(refresh: true) } }.buttonStyle(SoftPillStyle())
            }
            .padding(Theme.px(40))
        } else {
            VStack(spacing: Theme.px(12)) {
                ProgressView()
                Text(L("Searching your addons…")).font(Theme.font(Theme.sm)).foregroundStyle(Theme.gray400)
            }
            .padding(Theme.px(48))
        }
    }

    @MainActor private func load(refresh: Bool) async {
        error = nil
        if refresh {
            rows = []
            selectedAddonID = nil
            finished = false
        }
        if item.isYouTubeVideo {
            // Defensive path for an explicitly requested version sheet: never query addons
            // with a YouTube item, even if a caller bypasses PlayFlow's straight-play guard.
            finished = true
            let request = await YouTubeItemBridge.makePlayRequest(
                for: item,
                startMs: choice.startMs,
                queue: choice.queue
            )
            guard !Task.isCancelled else { return }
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
        let installed = session.services.installed
        guard !installed.isEmpty else {
            finished = true
            error = L("Aucun addon. Ajoutez-en sur Stremio puis rafraîchissez.")
            return
        }

        let type = item.isEpisode ? "series" : item.stremioType
        let id = item.stremioID
        let service = session.services.streams

        var seen = Set<String>()
        var built: [VersionRow] = rows
        for row in built {
            seen.insert(row.option.dedupeKey)
        }
        for await option in service.streams(type: type, id: id, addons: installed) {
            if seen.insert(option.dedupeKey).inserted {
                built.append(VersionRow.make(option))
                built.sort { StreamTriage.compare($0.option, $1.option) }
                rows = built
            }
        }
        built.sort { StreamTriage.compare($0.option, $1.option) }
        rows = built
        if let selectedAddonID, !addons.contains(where: { $0.id == selectedAddonID }) {
            self.selectedAddonID = nil
        }
        finished = true

        if !refresh, choice.mode != .list {
            let playable = rows.map(\.option).filter(\.isPlayableOnTV)
            if playable.count == 1, let only = playable.first {
                await open(only)
            }
        }
    }

    @MainActor private func open(_ option: StreamOption) async {
        guard option.isPlayableOnTV else { return }
        opening = option.id
        error = nil
        defer { opening = nil }
        let request = await option.makePlayRequest(
            for: item,
            startMs: fromStart ? 0 : choice.startMs,
            queue: choice.queue
        )
        guard !Task.isCancelled else { return }
        guard let request else {
            if option.stream.hasYouTubeReference {
                error = YouTubeItemBridge.lastPlayError ?? L("This YouTube video didn't play.")
            }
            return
        }
        LastVersions.set(item.id, request.source)
        play(request)
    }

    private func clock(_ ms: Double) -> String {
        MediaFormat.clock(milliseconds: ms)
    }
}

struct VersionChip: Hashable {
    var text: String
    var symbol: String
}

/// Construit une fois dans `VersionsView.load`. Le `body` ne relit pas `parsedMeta`.
struct VersionRow: Hashable, Identifiable {
    var id: String
    var option: StreamOption
    var addonID: String
    var headline: String
    var chips: [VersionChip]
    var addonName: String
    var addonDetail: String?
    var fileDetail: String?
    var isPlayable: Bool
    var isTorrent: Bool
    var accessibilityText: String

    static func make(_ option: StreamOption) -> VersionRow {
        let meta = StreamTriage.meta(for: option)
        let resolution = meta.resolution.badge
        let hdr: String? = switch meta.hdr {
        case .dolbyVision: "Dolby Vision"
        case .hdr: meta.hdr.badge
        case .none: nil
        }
        let quality = meta.quality.badge
        let fallback = option.stream.displayLabel
        let headline = VersionHeadline.make(
            resolutionBadge: resolution,
            hdrBadge: hdr,
            qualityBadge: quality,
            fallback: fallback
        )
        var chips: [VersionChip] = []
        if VersionHeadline.qualityRemainsChip(hdrBadge: hdr), let quality, !quality.isEmpty {
            chips.append(VersionChip(text: quality, symbol: "tag"))
        }
        if let codec = meta.encode.badge, !codec.isEmpty {
            chips.append(VersionChip(text: codec, symbol: "film"))
        }
        let rawDetail = option.stream.description ?? option.stream.title
        let addonDetail: String? = {
            guard let rawDetail, !rawDetail.isEmpty, rawDetail != fallback, !option.stream.isTorrentOnly else { return nil }
            return rawDetail
        }()
        let fileDetail: String? = headline == fallback ? nil : fallback
        var spoken = [headline.replacingOccurrences(of: " · ", with: " ")]
        spoken.append(contentsOf: chips.map(\.text))
        spoken.append("addon \(option.addonName)")
        spoken.append(option.isPlayableOnTV ? L("lisible") : L("non lisible"))
        return VersionRow(
            id: option.id,
            option: option,
            addonID: option.addonID,
            headline: headline,
            chips: chips,
            addonName: option.addonName,
            addonDetail: addonDetail,
            fileDetail: fileDetail,
            isPlayable: option.isPlayableOnTV,
            isTorrent: option.stream.isTorrentOnly,
            accessibilityText: spoken.joined(separator: ", ")
        )
    }
}

private struct VersionCard: View {
    let row: VersionRow
    let opening: Bool
    var showsAddonName = true
    /// Focus réel du bouton (le label n’hérite pas toujours `isFocused` sur tvOS).
    var highlighted = false

    var body: some View {
        HStack(alignment: .top, spacing: Theme.px(10)) {
            ZStack {
                Circle().fill(row.isPlayable && highlighted ? Color.white : Color.white.opacity(0.1))
                if opening {
                    ProgressView().scaleEffect(0.6)
                } else {
                    Image(systemName: row.isTorrent ? "xmark.circle" : (row.isPlayable ? "play.fill" : "xmark.circle"))
                        .font(Theme.symbol(14))
                        .foregroundStyle(iconColor)
                }
            }
            .frame(width: Theme.px(32), height: Theme.px(32))
            VStack(alignment: .leading, spacing: Theme.px(2)) {
                Text(row.headline)
                    .font(Theme.font(Theme.xl, .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if !row.chips.isEmpty {
                    FlowBadges(chips: row.chips)
                }
                if showsAddonName {
                    Text(row.addonName)
                        .font(Theme.font(Theme.sm))
                        .foregroundStyle(Theme.gray400)
                        .lineLimit(1)
                }
                if let fileDetail = row.fileDetail {
                    Text(fileDetail)
                        .font(Theme.font(Theme.sm))
                        .foregroundStyle(Theme.gray400)
                        .lineLimit(1)
                }
                if row.isTorrent {
                    Text(L("Torrent : non lisible sur Apple TV"))
                        .font(Theme.font(Theme.sm))
                        .foregroundStyle(Theme.gray300)
                        .lineLimit(2)
                } else if let detail = row.addonDetail {
                    Text(detail)
                        .font(Theme.font(Theme.sm))
                        .foregroundStyle(Theme.gray400)
                        .lineLimit(highlighted ? 4 : 2)
                        .multilineTextAlignment(.leading)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Theme.px(10))
        .padding(.vertical, Theme.px(8))
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(row.accessibilityText))
    }

    /// Torrent : gris clair sur fond sombre, sans opacité qui casserait le contraste.
    private var iconColor: Color {
        if row.isPlayable { return highlighted ? Color.black : Color.white }
        return Theme.gray300
    }
}

private struct VersionCardStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Card(label: configuration.label, pressed: configuration.isPressed)
    }

    private struct Card<Label: View>: View {
        @Environment(\.isFocused) private var focused
        let label: Label
        let pressed: Bool

        var body: some View {
            label
                .background(
                    Color.white.opacity(focused ? 0.06 : 0.03),
                    in: .rect(cornerRadius: Theme.px(12))
                )
                .overlay {
                    RoundedRectangle(cornerRadius: Theme.px(12))
                        .stroke(
                            focused ? Theme.ring : Color.white.opacity(0.05),
                            lineWidth: focused ? Theme.px(2) : Theme.px(1)
                        )
                }
                .opacity(pressed ? 0.85 : 1)
        }
    }
}

private struct SegmentStyle: ButtonStyle {
    var selected: Bool

    func makeBody(configuration: Configuration) -> some View {
        Segment(label: configuration.label, selected: selected)
    }

    private struct Segment<Label: View>: View {
        @Environment(\.isFocused) private var focused
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        let label: Label
        let selected: Bool

        var body: some View {
            label
                .font(Theme.font(Theme.sm, .medium))
                .foregroundStyle(selected ? Color.black : Color.white)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity)
                .frame(height: Theme.px(36))
                .background(selected ? Color.white : (focused ? Color.white.opacity(0.12) : Color.clear), in: Capsule())
                .focusRing(focused)
                .animation(Motion.selection(reduceMotion: reduceMotion), value: selected)
        }
    }
}

/// Pastilles de version — empilement horizontal avec retour à la ligne (pas de GeometryReader).
private struct FlowBadges: View {
    let chips: [VersionChip]

    var body: some View {
        let rows = stride(from: 0, to: chips.count, by: 3).map { start in
            Array(chips[start..<min(start + 3, chips.count)])
        }
        VStack(alignment: .leading, spacing: Theme.px(4)) {
            ForEach(Array(rows.indices), id: \.self) { rowIndex in
                let row = rows[rowIndex]
                HStack(spacing: Theme.px(6)) {
                    ForEach(Array(row.indices), id: \.self) { chipIndex in
                        let chip = row[chipIndex]
                        HStack(spacing: Theme.px(4)) {
                            Image(systemName: chip.symbol)
                            Text(chip.text)
                        }
                        .font(Theme.font(Theme.xs, .semibold))
                        .foregroundStyle(Theme.gray200)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .padding(.horizontal, Theme.px(8))
                        .padding(.vertical, Theme.px(3))
                        .background(Color.white.opacity(0.08), in: Capsule())
                    }
                }
            }
        }
    }
}

#if DEBUG
#Preview("Version 4K DV") {
    VersionCard(row: VersionRow.make(previewOption(
        name: "Torrentio",
        title: "Film.2160p.WEB-DL.DV.HEVC",
        url: "https://example.invalid/a.mkv"
    )), opening: false)
    .padding()
    .background(Color(white: 17 / 255))
}

#Preview("Version sans méta") {
    VersionCard(row: VersionRow.make(previewOption(
        name: "Addon",
        title: "release-sans-meta",
        url: "https://example.invalid/b.mkv"
    )), opening: false)
    .padding()
    .background(Color(white: 17 / 255))
}

#Preview("Torrent seul") {
    VersionCard(row: VersionRow.make(previewOption(
        name: "Torrent",
        title: "Film.1080p.WEB-DL",
        url: nil,
        infoHash: "abc"
    )), opening: false)
    .padding()
    .background(Color(white: 17 / 255))
}

private func previewOption(name: String, title: String, url: String?, infoHash: String? = nil) -> StreamOption {
    StreamOption(
        addonID: name,
        addonName: name,
        stream: StremioStream(url: url, title: title, name: name, infoHash: infoHash)
    )
}
#endif

@MainActor
enum VersionSearches {
    static func start(_ itemId: String) {}
}
