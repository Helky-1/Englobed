import EnglobeDCore
import IPTVKit
import SwiftUI

// MARK: - Carte de chaîne Direct (mission §6)

/// Style de focus personnalisé des cartes Direct — exception aux règles graphiques
/// générales (ni `.card`, ni `.borderless` + `hoverEffect`), documentée dans
/// `docs/design-regles.md`. Repos : aucun fond. Focus : dégradé violet, bordure 3 pt,
/// ombre violette, échelle 1,03 (1,0 avec « Réduire les animations »). Pressé : 0,98.
struct LiveTVCardFocusStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var focusFill: AnyShapeStyle {
        if reduceTransparency { return AnyShapeStyle(LiveTVStyle.focusSolid) }
        return AnyShapeStyle(LiveTVStyle.focusBackgroundGradient)
    }

    func makeBody(configuration: Configuration) -> some View {
        let focused = configuration.isFocused
        let scale: CGFloat = {
            if configuration.isPressed { return LiveTVStyle.pressedScale }
            if focused, !reduceMotion { return LiveTVStyle.focusScale }
            return 1
        }()
        configuration.label
            .padding(LiveTVStyle.cardPadding)
            .frame(
                maxWidth: .infinity,
                minHeight: LiveTVStyle.cardMinHeight,
                maxHeight: .infinity,
                alignment: .topLeading
            )
            .background {
                if focused {
                    RoundedRectangle(cornerRadius: LiveTVStyle.cardCornerRadius, style: .continuous)
                        .fill(focusFill)
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: LiveTVStyle.cardCornerRadius, style: .continuous)
                    .strokeBorder(
                        focused ? LiveTVStyle.focusBorder : Color.clear,
                        lineWidth: LiveTVStyle.focusBorderWidth
                    )
            }
            .shadow(
                color: focused
                    ? LiveTVStyle.focusBorder.opacity(LiveTVStyle.focusShadowOpacity)
                    : Color.clear,
                radius: LiveTVStyle.focusShadowRadius,
                y: LiveTVStyle.focusShadowY
            )
            .scaleEffect(scale)
            .animation(reduceMotion ? nil : .easeOut(duration: Motion.fast), value: scale)
    }
}

/// Initiales de repli de la tuile logo (jamais d'icône TV générique).
enum LiveTVInitials {
    /// 2 ou 3 initiales : première lettre de chaque mot (3 mots max) ;
    /// mot unique → ses 3 premières lettres. Les points d'arrêt invisibles du nom
    /// affiché sont retirés avant découpage (sinon ils compteraient comme des mots).
    static func forName(_ name: String) -> String {
        let cleaned = IPTVChannelDisplayName.removingSoftBreaks(name)
        let words = cleaned.split(whereSeparator: { !$0.isLetter && !$0.isNumber })
        if words.count >= 2 {
            return words.prefix(3).map { $0.prefix(1).uppercased() }.joined()
        }
        guard let word = words.first else { return "" }
        return word.prefix(3).uppercased()
    }
}

/// Tuile logo 128 × 76 : dégradé à la teinte du nom, logo réel en `.fit` (marge 8 pt),
/// sinon 2 ou 3 initiales en blanc bold.
struct LiveTVChannelLogoTile: View {
    let snapshot: ChannelNowTileSnapshot

    var body: some View {
        ZStack {
            LiveTVStyle.logoTileGradient(hue: ChannelLogoTint.hue(forName: snapshot.name))
            logoOrInitials
        }
        .frame(width: LiveTVStyle.logoTileSize.width, height: LiveTVStyle.logoTileSize.height)
        .clipShape(.rect(cornerRadius: LiveTVStyle.logoTileRadius))
    }

    @ViewBuilder
    private var logoOrInitials: some View {
        if let url = ChannelArtwork.url(for: snapshot.item) {
            CachedImage(url: url, targetSize: LiveTVStyle.logoTileSize) { phase in
                switch phase {
                case .success(let image):
                    image
                        .resizable()
                        .scaledToFit()
                        .padding(LiveTVStyle.logoTilePadding)
                case .failure, .empty:
                    initials
                }
            }
        } else {
            initials
        }
    }

    private var initials: some View {
        Text(LiveTVInitials.forName(snapshot.displayName))
            .font(EnglobedDesign.font(.headline, .bold))
            .foregroundStyle(LiveTVStyle.logoInitials)
            .accessibilityHidden(true)
    }
}

/// Carte de chaîne : nom **en entier** (aucun `lineLimit`, aucun `truncationMode`,
/// aucun `minimumScaleFactor`), badge qualité, programme, horaires, progression.
/// Les cartes d'une même rangée partagent la hauteur de la plus grande (contenu en haut).
struct LiveTVChannelCard: View {
    @Bindable private var epg = IPTVEPGSignal.shared
    let snapshot: ChannelNowTileSnapshot
    var prefetchBusy: Bool = false
    var onRetryGuide: (() -> Void)? = nil
    var focus: FocusState<String?>.Binding
    let play: () -> Void

    var body: some View {
        let _ = epg.revision
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let now = context.date
            let pair = IPTVStore.shared.nowAndNext(for: snapshot.id, at: now)
            let state = IPTVStore.shared.epgRowState(
                for: snapshot.id,
                minProgrammes: 1,
                isPrefetching: prefetchBusy,
                now: now
            )
            Button(action: play) {
                VStack(alignment: .leading, spacing: 12) {
                    topLine
                    nameText
                    epgBlock(state: state, pair: pair, now: now)
                    Spacer(minLength: 12)
                    progressBlock(pair: pair, now: now)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(LiveTVCardFocusStyle())
            .focused(focus, equals: snapshot.id)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(Text(accessibilityLabel(pair: pair, now: now)))
            .accessibilityHint(pair.next.map { L("Next: %@", $0.title) } ?? "")
        }
    }

    private var topLine: some View {
        HStack(alignment: .top, spacing: 12) {
            LiveTVChannelLogoTile(snapshot: snapshot)
            Spacer(minLength: 0)
            if let quality = snapshot.quality {
                QualityBadge(text: quality.rawValue, invertsOnFocus: false)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Règle absolue : le nom grandit verticalement, jamais coupé ni réduit.
    private var nameText: some View {
        Text(snapshot.displayName)
            .font(EnglobedDesign.font(.body, .bold))
            .foregroundStyle(LiveTVStyle.textPrimary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func epgBlock(
        state: EPGRowState,
        pair: (now: IPTVEPGEntry?, next: IPTVEPGEntry?),
        now: Date
    ) -> some View {
        switch state {
        case .loaded:
            VStack(alignment: .leading, spacing: 8) {
                Text(pair.now?.title ?? L("Live"))
                    .font(EnglobedDesign.font(.caption1))
                    .foregroundStyle(LiveTVStyle.textPrimary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let entry = pair.now {
                    timesLine(entry: entry, now: now)
                }
            }
        default:
            // Les trois états guide (chargement / pas de guide / échec) réutilisés tels quels.
            EPGRowStatusView(
                state: state,
                nowChannelId: snapshot.id,
                at: now,
                onRetry: onRetryGuide,
                showsProgress: false
            )
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// « 23:10 – 01:05 · encore 55 min » + fournisseur en fin de ligne si multi-fournisseurs.
    private func timesLine(entry: IPTVEPGEntry, now: Date) -> some View {
        let remaining = ZapProgress.remainingMinutes(end: entry.end, now: now)
        return Focused { focused in
            let secondary = focused ? LiveTVStyle.textSecondaryFocused : LiveTVStyle.textSecondary
            return HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(L(
                    "%@ – %@ · still %ld min",
                    Self.timeFormatter.string(from: entry.start),
                    Self.timeFormatter.string(from: entry.end),
                    remaining
                ))
                .font(EnglobedDesign.font(.caption2))
                .foregroundStyle(secondary)
                if let provider = snapshot.badge, !provider.isEmpty {
                    Text(provider)
                        .font(.system(size: 20))
                        .foregroundStyle(secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private func progressBlock(
        pair: (now: IPTVEPGEntry?, next: IPTVEPGEntry?),
        now: Date
    ) -> some View {
        if let entry = pair.now {
            RefonteProgressBar(
                progress: airedShare(from: entry.start, to: entry.end, now: now),
                height: LiveTVStyle.progressHeight,
                trackColor: LiveTVStyle.progressTrack,
                fillColor: LiveTVStyle.progress
            )
            .frame(maxWidth: .infinity)
        }
    }

    private func accessibilityLabel(
        pair: (now: IPTVEPGEntry?, next: IPTVEPGEntry?),
        now: Date
    ) -> String {
        channelAccessibilityLabel(
            number: snapshot.item.channelNumber,
            name: snapshot.displayName,
            quality: snapshot.quality?.rawValue,
            programme: pair.now?.title,
            remainingMinutes: pair.now.map { ZapProgress.remainingMinutes(end: $0.end, now: now) }
        )
    }

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = .autoupdatingCurrent
        formatter.setLocalizedDateFormatFromTemplate("HHmm")
        return formatter
    }()
}
