#if DEBUG
import EnglobeDCore
import SwiftUI

struct RefonteDemoView: View {
    @State private var selectedPill: String? = "home"
    @State private var isPlaying = false
    @State private var isShuffling = false
    @State private var showsOptions = false

    private let pills = [
        SectionPills.Item(id: "home", title: RefonteDemoData.home),
        SectionPills.Item(id: "discover", title: RefonteDemoData.discover),
        SectionPills.Item(id: "search", title: RefonteDemoData.search),
        SectionPills.Item(id: "library", title: RefonteDemoData.library)
    ]

    private let menuItems = [
        ActionMenu.Item(id: "info", title: RefonteDemoData.information, systemImage: "info.circle", action: {}),
        ActionMenu.Item(id: "later", title: RefonteDemoData.watchLater, systemImage: "bookmark", action: {})
    ]

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: EnglobedTheme.Design.space40) {
                Text(RefonteDemoData.title)
                    .font(EnglobedTheme.Design.font(.title2, .bold))
                    .foregroundStyle(EnglobedTheme.Design.primaryText)
                    .padding(.horizontal, EnglobedTheme.Design.pageHorizontalMargin)

                HeroHeader(
                    eyebrow: RefonteDemoData.resume,
                    title: RefonteDemoData.sampleTitle,
                    metadata: RefonteDemoData.sampleMetadata,
                    summary: RefonteDemoData.sampleSummary
                ) {
                    PrimaryPlayButton(
                        accessibilityLabel: RefonteDemoData.play,
                        progress: 0.35,
                        remainingTime: RefonteDemoData.remaining,
                        action: {}
                    )
                    CircleGlassButton(label: RefonteDemoData.watchLater, systemImage: "bookmark", action: {})
                    CircleGlassButton(label: RefonteDemoData.information, systemImage: "info.circle", action: {})
                }

                section(RefonteDemoData.commands)
                SectionPills(items: pills, selectedID: selectedPill, onSelect: { selectedPill = $0 })
                    .padding(.horizontal, EnglobedTheme.Design.pageHorizontalMargin)
                HStack(spacing: EnglobedTheme.Design.space24) {
                    PrimaryPlayButton(accessibilityLabel: RefonteDemoData.play, action: {})
                    CircleGlassButton(label: RefonteDemoData.watchLater, systemImage: "bookmark", action: {})
                    ActionMenu(title: RefonteDemoData.more, systemImage: "ellipsis.circle", items: menuItems)
                    Button(RefonteDemoData.information) { showsOptions = true }
                        .buttonStyle(.bordered)
                        .tint(EnglobedTheme.Design.focus)
                }
                .padding(.horizontal, EnglobedTheme.Design.pageHorizontalMargin)
                TransportBar(
                    playLabel: RefonteDemoData.play,
                    pauseLabel: RefonteDemoData.pause,
                    previousLabel: RefonteDemoData.previous,
                    nextLabel: RefonteDemoData.next,
                    shuffleLabel: RefonteDemoData.shuffle,
                    queueLabel: RefonteDemoData.queue,
                    moreLabel: RefonteDemoData.more,
                    isPlaying: isPlaying,
                    isShuffling: isShuffling,
                    onShuffle: { isShuffling.toggle() },
                    onPrevious: {},
                    onPlayPause: { isPlaying.toggle() },
                    onNext: {},
                    onQueue: {},
                    onMore: { showsOptions = true }
                )
                .frame(maxWidth: .infinity)

                Shelf(title: RefonteDemoData.cards, emptyMessage: RefonteDemoData.empty) {
                    MediaCard(
                        title: RefonteDemoData.sampleTitle,
                        subtitle: RefonteDemoData.sampleSubtitle,
                        progress: 0.35,
                        progressAccessibilityLabel: RefonteDemoData.progress,
                        badgeText: RefonteDemoData.duration,
                        action: {}
                    )
                    MediaCard(title: RefonteDemoData.secondTitle, subtitle: RefonteDemoData.sampleSubtitle, shape: .poster23, action: {})
                    MediaCard(title: RefonteDemoData.thirdTitle, subtitle: RefonteDemoData.sampleSubtitle, shape: .square11, action: {})
                    MediaCard(title: RefonteDemoData.sampleSubtitle, subtitle: RefonteDemoData.sampleMetadata, systemImage: "person.crop.circle", shape: .artistCircle, action: {})
                }

                section(RefonteDemoData.rows)
                VStack(spacing: EnglobedTheme.Design.space16) {
                    ListRow(title: RefonteDemoData.sampleTitle, subtitle: RefonteDemoData.sampleSubtitle, metadata: RefonteDemoData.duration, systemImage: "play.rectangle", isSelected: true, action: {})
                    ListRow(title: RefonteDemoData.secondTitle, subtitle: RefonteDemoData.sampleSubtitle, metadata: RefonteDemoData.duration, action: {})
                    ListRow(title: RefonteDemoData.disabled, isEnabled: false, action: {})
                }
                .padding(.horizontal, EnglobedTheme.Design.pageHorizontalMargin)

                section(RefonteDemoData.states)
                EnglobedSkeletonView(style: .row)
                    .padding(.horizontal, EnglobedTheme.Design.pageHorizontalMargin)
                HStack(spacing: EnglobedTheme.Design.space40) {
                    EnglobedMessageStateView(kind: .empty, message: RefonteDemoData.empty)
                    EnglobedMessageStateView(
                        kind: .error,
                        message: RefonteDemoData.error,
                        actionTitle: RefonteDemoData.retry,
                        onAction: {}
                    )
                }
                .frame(height: 320)
                EnglobedContentStateView(
                    phase: .offline,
                    hasCachedContent: true,
                    emptyMessage: RefonteDemoData.empty,
                    errorMessage: RefonteDemoData.error,
                    offlineMessage: RefonteDemoData.offline,
                    retryTitle: RefonteDemoData.retry,
                    onRetry: {},
                    skeleton: { EnglobedSkeletonView(style: .videoCard) },
                    content: {
                        MediaCard(title: RefonteDemoData.cached, subtitle: RefonteDemoData.sampleSubtitle, action: {})
                    }
                )
                .padding(.horizontal, EnglobedTheme.Design.pageHorizontalMargin)
            }
            .padding(.vertical, EnglobedTheme.Design.pageVerticalMargin)
        }
        .background(EnglobedTheme.Design.background.ignoresSafeArea())
        .fullScreenCover(isPresented: $showsOptions) {
            OptionsPanel(title: RefonteDemoData.information, onDismiss: { showsOptions = false }) {
                ListRow(title: RefonteDemoData.sampleTitle, subtitle: RefonteDemoData.sampleSubtitle, isSelected: true, action: {})
                ListRow(title: RefonteDemoData.secondTitle, subtitle: RefonteDemoData.sampleSubtitle, action: {})
                ListRow(title: RefonteDemoData.thirdTitle, subtitle: RefonteDemoData.sampleSubtitle, action: {})
            }
            .background(EnglobedTheme.Design.background)
        }
    }

    private func section(_ title: String) -> some View {
        Text(title)
            .font(EnglobedTheme.Design.font(.headline, .bold))
            .foregroundStyle(EnglobedTheme.Design.primaryText)
            .padding(.horizontal, EnglobedTheme.Design.pageHorizontalMargin)
    }
}

#Preview {
    RefonteDemoView()
        .preferredColorScheme(.dark)
}
#endif
