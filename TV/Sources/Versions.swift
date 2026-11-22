import StremioKit
import SwiftUI

// Choix de version : streams Stremio en parallèle, UI ouverte immédiatement.

struct VersionsView: View {
    @EnvironmentObject private var session: Session
    @Environment(\.dismiss) private var dismiss
    let choice: VersionChoice
    let play: (PlayRequest) -> Void

    @State private var options: [StreamOption] = []
    @State private var selectedAddonID: String?
    @State private var finished = false
    @State private var error: String?
    @State private var opening: String?
    @State private var fromStart = false
    @FocusState private var focusedVersion: String?

    private var item: Item { choice.item }
    private var resumeMs: Double? { (choice.startMs ?? 0) > 0 ? choice.startMs : nil }
    private var sources: [MediaSource] { options.map { $0.asMediaSource() } }

    /// Onglets : uniquement les addons qui ont déjà au moins un résultat (jamais vide).
    private var addons: [(id: String, name: String)] {
        var seen = Set<String>()
        var list: [(id: String, name: String)] = []
        for option in options {
            if seen.insert(option.addonID).inserted {
                list.append((option.addonID, option.addonName))
            }
        }
        return list
    }

    private var filteredOptions: [StreamOption] {
        guard let selectedAddonID else { return options }
        return options.filter { $0.addonID == selectedAddonID }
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
            .clipShape(RoundedRectangle(cornerRadius: Theme.px(16), style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.px(16), style: .continuous)
                    .stroke(.white.opacity(0.1), lineWidth: Theme.px(1))
            )
            .shadow(color: .black.opacity(0.6), radius: Theme.px(40))
        }
        .foregroundStyle(.white)
        .task { await load(refresh: false) }
        .onChange(of: selectedAddonID) { _, _ in
            focusedVersion = filteredOptions.first?.id
        }
        .onChange(of: options.count) { _, _ in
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
                if let line = item.isEpisode ? item.displayTitle : item.productionYear.map(String.init) {
                    Text(line).font(Theme.font(Theme.sm)).foregroundStyle(Theme.gray400).lineLimit(1)
                }
            }
            HStack(spacing: Theme.px(8)) {
                Text(finished
                     ? L("%ld versions", filteredOptions.count)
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
                .disabled(!finished && error == nil && options.isEmpty)
            }
            .focusSection()
            if let resumeMs {
                HStack(spacing: Theme.px(4)) {
                    Button(L("Resume from %@", "\(clock(resumeMs))")) { fromStart = false }
                        .buttonStyle(SegmentStyle(selected: !fromStart))
                    Button(L("From the start")) { fromStart = true }
                        .buttonStyle(SegmentStyle(selected: fromStart))
                }
                .padding(Theme.px(4))
                .background(Capsule().fill(.black.opacity(0.4)))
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
        let shown = filteredOptions
        let hideAddonName = selectedAddonID != nil
        if !shown.isEmpty {
            ScrollView {
                LazyVStack(spacing: Theme.px(8)) {
                    ForEach(shown) { option in
                        Button {
                            Task { await open(option) }
                        } label: {
                            VersionCard(
                                option: option,
                                opening: opening == option.id,
                                showsAddonName: !hideAddonName
                            )
                        }
                        .buttonStyle(VersionCardStyle())
                        .disabled(opening != nil || !option.isPlayableOnTV)
                        .opacity(option.isPlayableOnTV ? 1 : 0.45)
                        .focused($focusedVersion, equals: option.id)
                    }
                }
                .padding(.horizontal, Theme.px(20))
                .padding(.vertical, Theme.px(12))
            }
            .scrollClipDisabled()
            .focusSection()
            .onAppear { focusedVersion = shown.first?.id }
        } else if selectedAddonID != nil, !options.isEmpty {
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

    private func load(refresh: Bool) async {
        error = nil
        if refresh {
            options = []
            selectedAddonID = nil
            finished = false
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
        for await option in service.streams(type: type, id: id, addons: installed) {
            if seen.insert(option.dedupeKey).inserted {
                options.append(option)
                options = options.sortedForTriage()
            }
        }
        options = options.sortedForTriage()
        if let selectedAddonID, !addons.contains(where: { $0.id == selectedAddonID }) {
            self.selectedAddonID = nil
        }
        finished = true

        if !refresh, choice.mode != .list {
            let playable = options.filter(\.isPlayableOnTV)
            if playable.count == 1, let only = playable.first {
                await open(only)
            }
        }
    }

    private func open(_ option: StreamOption) async {
        guard option.isPlayableOnTV else { return }
        opening = option.id
        defer { opening = nil }
        let source = option.asMediaSource()
        LastVersions.set(item.id, source)
        play(PlayRequest(
            item: item,
            source: source,
            playSessionId: nil,
            startMs: fromStart ? 0 : choice.startMs,
            queue: choice.queue
        ))
    }

    private func clock(_ ms: Double) -> String {
        let seconds = Int(ms / 1000)
        return seconds >= 3600
            ? String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
            : String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}

private struct VersionCard: View {
    @Environment(\.isFocused) private var focused
    let option: StreamOption
    let opening: Bool
    var showsAddonName = true

    private var badges: [String] { option.parsedMeta.badges }

    var body: some View {
        HStack(alignment: .top, spacing: Theme.px(12)) {
            ZStack {
                Circle().fill(focused ? Color.white : Color.white.opacity(0.1))
                if opening {
                    ProgressView().scaleEffect(0.6)
                } else {
                    Image(systemName: option.isPlayableOnTV ? "play.fill" : "xmark")
                        .font(.system(size: Theme.px(14)))
                        .foregroundStyle(focused ? Color.black : Color.white)
                }
            }
            .frame(width: Theme.px(36), height: Theme.px(36))
            VStack(alignment: .leading, spacing: Theme.px(4)) {
                if showsAddonName {
                    Text(option.addonName)
                        .font(Theme.font(Theme.sm, .semibold))
                        .foregroundStyle(Theme.gray400)
                }
                Text(option.stream.displayLabel)
                    .font(Theme.font(Theme.base, .medium))
                    .multilineTextAlignment(.leading)
                if !badges.isEmpty {
                    HStack(spacing: Theme.px(6)) {
                        ForEach(badges, id: \.self) { badge in
                            Text(badge)
                                .font(Theme.font(Theme.xs, .semibold))
                                .foregroundStyle(Theme.gray200)
                                .padding(.horizontal, Theme.px(8))
                                .padding(.vertical, Theme.px(2))
                                .background(Capsule().fill(Color.white.opacity(0.08)))
                        }
                    }
                }
                if option.stream.isTorrentOnly {
                    Text(L("Torrent : non lisible sur Apple TV"))
                        .font(Theme.font(Theme.sm))
                        .foregroundStyle(Theme.gray300)
                } else if let description = option.stream.description ?? option.stream.title,
                          description != option.stream.displayLabel, !description.isEmpty {
                    Text(description)
                        .font(Theme.font(Theme.sm))
                        .foregroundStyle(Theme.gray300)
                        .multilineTextAlignment(.leading)
                        .lineSpacing(Theme.px(2))
                }
            }
            Spacer(minLength: 0)
        }
        .padding(Theme.px(12))
        .frame(maxWidth: .infinity, alignment: .leading)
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
            let shape = RoundedRectangle(cornerRadius: Theme.px(12), style: .continuous)
            label
                .background(shape.fill(Color.white.opacity(focused ? 0.06 : 0.03)))
                .overlay(shape.stroke(focused ? Theme.ring : Color.white.opacity(0.05), lineWidth: focused ? Theme.px(2) : Theme.px(1)))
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
                .frame(maxWidth: .infinity)
                .frame(height: Theme.px(32))
                .background(Capsule().fill(selected ? Color.white : (focused ? Color.white.opacity(0.12) : Color.clear)))
                .focusRing(focused)
                .animation(Motion.selection(reduceMotion: reduceMotion), value: selected)
        }
    }
}

@MainActor
enum VersionSearches {
    static func start(_ itemId: String) {}
}
