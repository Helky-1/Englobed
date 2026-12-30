import EnglobeDCore
import IPTVKit
import SwiftUI
import UIKit

/// Rangée guide 100 % UIKit — focus tvOS natif + logo (H5.2 / H5.3).
@MainActor
final class GuideUIKitRowCell: UICollectionViewCell {
    static let reuseId = "GuideUIKitRowCell"

    static let logoSize = GuideUIKitTheme.channelLogoSize

    let stationButton = UIButton(type: .system)
    let logoContainer = UIView()
    let logoFallback = UILabel()
    let logoView = UIImageView()
    let nameLabel = UILabel()
    private let qualityBadgeContainer = UIView()
    private let qualityLabel = UILabel()
    let nowLabel = UILabel()
    private let laneView = UIView()
    private let laneBackground = UIView()
    private let emptyLabel = UILabel()
    private let nowMarker = UIView()
    var programmeButtons: [UIButton] = []
    var logoTask: Task<Void, Never>?
    var logoURL: URL?

    private var channelId: String = ""
    private var timeWindow: (start: Date, end: Date) = (.now, .now)
    private var rowHeight: CGFloat = 0
    private var labelWidth: CGFloat = 0
    private var hourWidth: CGFloat = 0
    private var totalWidth: CGFloat = 0
    private var prefetchBusy = false
    var reduceTransparency: Bool { UIAccessibility.isReduceTransparencyEnabled }

    var playId: (String) -> Void = { _ in }
    var onOpenProgram: (GuideProgramSelection) -> Void = { _ in }
    var onRetryGuide: (() -> Void)?
    var onFocusChannel: () -> Void = {}
    var onFocusProgram: (IPTVEPGEntry) -> Void = { _ in }

    override var canBecomeFocused: Bool { false }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        clipsToBounds = false
        contentView.backgroundColor = .clear
        contentView.clipsToBounds = false

        stationButton.translatesAutoresizingMaskIntoConstraints = false
        stationButton.addTarget(self, action: #selector(stationTapped), for: .primaryActionTriggered)
        contentView.addSubview(stationButton)

        logoContainer.translatesAutoresizingMaskIntoConstraints = false
        logoContainer.layer.cornerRadius = EnglobedDesign.thumbnailRadius
        logoContainer.clipsToBounds = true
        stationButton.addSubview(logoContainer)

        logoFallback.translatesAutoresizingMaskIntoConstraints = false
        logoFallback.textAlignment = .center
        logoFallback.font = GuideUIKitTheme.font(.body, .semibold)
        logoFallback.textColor = GuideUIKitTheme.secondaryText
        logoContainer.addSubview(logoFallback)

        logoView.translatesAutoresizingMaskIntoConstraints = false
        logoView.contentMode = .scaleAspectFit
        logoView.clipsToBounds = true
        logoContainer.addSubview(logoView)

        // Nom en entier : aucune troncature — la ligne grandit si le nom déborde.
        // Césure par caractère : un mot insécable plus large que le label passe à la
        // ligne au lieu de déborder horizontalement sur la lane (les points d'arrêt
        // invisibles d'IPTVChannelDisplayName offrent en plus des coupures propres).
        nameLabel.font = GuideUIKitTheme.font(.body, .semibold)
        nameLabel.textColor = GuideUIKitTheme.primaryText
        nameLabel.numberOfLines = 0
        nameLabel.lineBreakMode = .byCharWrapping
        nameLabel.translatesAutoresizingMaskIntoConstraints = false

        qualityBadgeContainer.translatesAutoresizingMaskIntoConstraints = false
        qualityBadgeContainer.layer.cornerRadius = EnglobedDesign.badgeRadius
        qualityBadgeContainer.layer.borderWidth = 1
        qualityBadgeContainer.clipsToBounds = true
        qualityBadgeContainer.isHidden = true

        qualityLabel.translatesAutoresizingMaskIntoConstraints = false
        qualityLabel.font = GuideUIKitTheme.font(.caption2, .bold)
        qualityLabel.textAlignment = .center
        qualityBadgeContainer.addSubview(qualityLabel)
        NSLayoutConstraint.activate([
            qualityLabel.topAnchor.constraint(equalTo: qualityBadgeContainer.topAnchor, constant: 2),
            qualityLabel.bottomAnchor.constraint(equalTo: qualityBadgeContainer.bottomAnchor, constant: -2),
            qualityLabel.leadingAnchor.constraint(equalTo: qualityBadgeContainer.leadingAnchor, constant: 8),
            qualityLabel.trailingAnchor.constraint(equalTo: qualityBadgeContainer.trailingAnchor, constant: -8),
        ])

        nowLabel.font = GuideUIKitTheme.font(.caption2)
        nowLabel.textColor = GuideUIKitTheme.tertiaryText
        nowLabel.numberOfLines = 1
        nowLabel.lineBreakMode = .byTruncatingTail
        nowLabel.translatesAutoresizingMaskIntoConstraints = false

        // Sous le nom : badge qualité puis programme en cours sur 1 ligne.
        let nowRow = UIStackView(arrangedSubviews: [qualityBadgeContainer, nowLabel])
        nowRow.axis = .horizontal
        nowRow.alignment = .center
        nowRow.spacing = EnglobedDesign.space8
        nowRow.translatesAutoresizingMaskIntoConstraints = false

        let textStack = UIStackView(arrangedSubviews: [nameLabel, nowRow])
        textStack.axis = .vertical
        textStack.spacing = EnglobedDesign.space8
        textStack.translatesAutoresizingMaskIntoConstraints = false
        stationButton.addSubview(textStack)

        laneView.translatesAutoresizingMaskIntoConstraints = false
        laneView.clipsToBounds = false
        contentView.addSubview(laneView)

        laneBackground.backgroundColor = GuideUIKitTheme.surface(alpha: 0.35)
        laneBackground.translatesAutoresizingMaskIntoConstraints = false
        laneView.addSubview(laneBackground)

        emptyLabel.font = GuideUIKitTheme.font(.caption2)
        emptyLabel.textColor = GuideUIKitTheme.tertiaryText
        emptyLabel.numberOfLines = 2
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        emptyLabel.isHidden = true
        laneView.addSubview(emptyLabel)

        nowMarker.backgroundColor = GuideUIKitTheme.live
        nowMarker.translatesAutoresizingMaskIntoConstraints = false
        nowMarker.isHidden = true
        laneView.addSubview(nowMarker)

        NSLayoutConstraint.activate([
            stationButton.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            stationButton.topAnchor.constraint(equalTo: contentView.topAnchor),
            stationButton.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            logoContainer.leadingAnchor.constraint(equalTo: stationButton.leadingAnchor),
            logoContainer.centerYAnchor.constraint(equalTo: stationButton.centerYAnchor),
            logoContainer.widthAnchor.constraint(equalToConstant: Self.logoSize.width),
            logoContainer.heightAnchor.constraint(equalToConstant: Self.logoSize.height),

            logoFallback.topAnchor.constraint(equalTo: logoContainer.topAnchor),
            logoFallback.leadingAnchor.constraint(equalTo: logoContainer.leadingAnchor),
            logoFallback.trailingAnchor.constraint(equalTo: logoContainer.trailingAnchor),
            logoFallback.bottomAnchor.constraint(equalTo: logoContainer.bottomAnchor),

            logoView.topAnchor.constraint(
                equalTo: logoContainer.topAnchor,
                constant: EnglobedDesign.space8
            ),
            logoView.leadingAnchor.constraint(
                equalTo: logoContainer.leadingAnchor,
                constant: EnglobedDesign.space8
            ),
            logoView.trailingAnchor.constraint(
                equalTo: logoContainer.trailingAnchor,
                constant: -EnglobedDesign.space8
            ),
            logoView.bottomAnchor.constraint(
                equalTo: logoContainer.bottomAnchor,
                constant: -EnglobedDesign.space8
            ),

            textStack.leadingAnchor.constraint(
                equalTo: logoContainer.trailingAnchor,
                constant: EnglobedDesign.space16
            ),
            textStack.trailingAnchor.constraint(
                equalTo: stationButton.trailingAnchor,
                constant: -EnglobedDesign.space8
            ),
            textStack.centerYAnchor.constraint(equalTo: stationButton.centerYAnchor),

            laneView.leadingAnchor.constraint(equalTo: stationButton.trailingAnchor),
            laneView.topAnchor.constraint(equalTo: contentView.topAnchor),
            laneView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            laneView.trailingAnchor.constraint(lessThanOrEqualTo: contentView.trailingAnchor),

            laneBackground.topAnchor.constraint(equalTo: laneView.topAnchor),
            laneBackground.leadingAnchor.constraint(equalTo: laneView.leadingAnchor),
            laneBackground.trailingAnchor.constraint(equalTo: laneView.trailingAnchor),
            laneBackground.bottomAnchor.constraint(equalTo: laneView.bottomAnchor),

            emptyLabel.leadingAnchor.constraint(
                equalTo: laneView.leadingAnchor,
                constant: EnglobedDesign.space16
            ),
            emptyLabel.centerYAnchor.constraint(equalTo: laneView.centerYAnchor),
            emptyLabel.trailingAnchor.constraint(
                lessThanOrEqualTo: laneView.trailingAnchor,
                constant: -EnglobedDesign.space16
            ),

            nowMarker.topAnchor.constraint(equalTo: laneView.topAnchor),
            nowMarker.bottomAnchor.constraint(equalTo: laneView.bottomAnchor),
            nowMarker.widthAnchor.constraint(equalToConstant: 2),
        ])

        stationWidthConstraint = stationButton.widthAnchor.constraint(
            equalToConstant: GuideUIKitTheme.labelWidth
        )
        stationWidthConstraint.isActive = true
        laneWidthConstraint = laneView.widthAnchor.constraint(
            equalToConstant: GuideUIKitTheme.preferredHourWidth
        )
        laneWidthConstraint.isActive = true
        nowMarkerLeading = nowMarker.leadingAnchor.constraint(equalTo: laneView.leadingAnchor)
        nowMarkerLeading.isActive = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    private var stationWidthConstraint: NSLayoutConstraint!
    private var laneWidthConstraint: NSLayoutConstraint!
    private var nowMarkerLeading: NSLayoutConstraint!

    override func prepareForReuse() {
        super.prepareForReuse()
        cancelLogoLoad()
        clearProgrammeButtons()
        nameLabel.text = nil
        qualityLabel.text = nil
        qualityBadgeContainer.isHidden = true
        nowLabel.text = nil
        emptyLabel.isHidden = true
        nowMarker.isHidden = true
        channelId = ""
        logoURL = nil
        logoView.image = nil
        logoView.isHidden = true
        logoFallback.text = nil
        layer.zPosition = 0
        applyFocusChrome(to: stationButton, focused: false)
    }

    override func didUpdateFocus(in context: UIFocusUpdateContext, with coordinator: UIFocusAnimationCoordinator) {
        super.didUpdateFocus(in: context, with: coordinator)
        coordinator.addCoordinatedAnimations {
            self.applyFocusChrome(to: self.stationButton, focused: context.nextFocusedView === self.stationButton)
            for button in self.programmeButtons {
                self.applyFocusChrome(to: button, focused: context.nextFocusedView === button)
            }
        }
        if let button = context.nextFocusedView as? UIButton {
            layer.zPosition = button === stationButton || programmeButtons.contains(button) ? 1 : 0
        } else {
            layer.zPosition = 0
        }
        if context.nextFocusedView === stationButton {
            onFocusChannel()
            return
        }
        if let button = context.nextFocusedView as? UIButton,
           let entry = programmeEntry(for: button) {
            onFocusProgram(entry)
        }
    }

    func configure(
        channelId: String,
        displayName: String,
        quality: IPTVChannelDisplayQuality?,
        timeWindow: (start: Date, end: Date),
        rowHeight: CGFloat,
        labelWidth: CGFloat,
        hourWidth: CGFloat,
        totalWidth: CGFloat,
        prefetchBusy: Bool,
        now: Date = .now
    ) {
        self.channelId = channelId
        self.timeWindow = timeWindow
        self.rowHeight = rowHeight
        self.labelWidth = labelWidth
        self.hourWidth = hourWidth
        self.totalWidth = totalWidth
        self.prefetchBusy = prefetchBusy

        logoFallback.font = GuideUIKitTheme.font(.body, .semibold)
        nameLabel.font = GuideUIKitTheme.font(.body, .semibold)
        nowLabel.font = GuideUIKitTheme.font(.caption2)
        emptyLabel.font = GuideUIKitTheme.font(.caption2)
        stationWidthConstraint.constant = labelWidth
        laneWidthConstraint.constant = totalWidth
        stationButton.backgroundColor = GuideUIKitTheme.surface(alpha: 0.55)
        stationButton.layer.cornerRadius = EnglobedDesign.thumbnailRadius

        let channel = IPTVStore.shared.channel(id: channelId)
        let rawName = channel?.name ?? " "
        nameLabel.text = displayName
        applyQualityBadge(quality)
        let pair = IPTVStore.shared.nowAndNext(for: channelId, at: now)
        let nowTitle = pair.now?.title ?? L("Live")
        nowLabel.text = L("Now: %@", nowTitle)
        var accessibilityParts = [displayName]
        if let quality { accessibilityParts.append(quality.rawValue) }
        stationButton.accessibilityLabel = accessibilityParts.joined(separator: ", ")
        stationButton.accessibilityHint = L("Now: %@", nowTitle)

        applyLogoFallback(name: rawName)
        loadLogo(url: channel?.logoURL)

        rebuildProgrammes(now: now)
        applyFocusChrome(to: stationButton, focused: stationButton.isFocused)
        for button in programmeButtons {
            applyFocusChrome(to: button, focused: button.isFocused)
        }
    }

    /// Badge qualité sous le nom — miroir du rendu de repos de `QualityBadge`
    /// (pas d'inversion au focus sur le violet).
    private func applyQualityBadge(_ quality: IPTVChannelDisplayQuality?) {
        guard let quality else {
            qualityBadgeContainer.isHidden = true
            qualityLabel.text = nil
            return
        }
        let prominent = quality == .fourK
        qualityLabel.text = quality.rawValue
        qualityLabel.textColor = prominent ? GuideUIKitTheme.ink : GuideUIKitTheme.primaryText
        qualityBadgeContainer.backgroundColor = prominent ? UIColor.white : .clear
        qualityBadgeContainer.layer.borderColor = (
            prominent ? UIColor.white : UIColor.white.withAlphaComponent(0.38)
        ).cgColor
        qualityBadgeContainer.isHidden = false
    }

    // MARK: - Programmes

    private func rebuildProgrammes(now: Date) {
        clearProgrammeButtons()

        let entries = IPTVStore.shared.epgEntries(for: channelId).filter { entry in
            entry.end > timeWindow.start && entry.start < timeWindow.end
        }

        if entries.isEmpty {
            let state = IPTVStore.shared.epgRowState(
                for: channelId,
                minProgrammes: 1,
                isPrefetching: prefetchBusy,
                now: now
            )
            emptyLabel.isHidden = false
            emptyLabel.text = emptyMessage(for: state)
        } else {
            emptyLabel.isHidden = true
            for entry in entries {
                laneView.addSubview(makeProgrammeButton(entry, now: now))
            }
        }

        let nowInWindow = now >= timeWindow.start && now <= timeWindow.end
        nowMarker.isHidden = !nowInWindow
        if nowInWindow {
            nowMarkerLeading.constant = xOffset(for: now)
            laneView.bringSubviewToFront(nowMarker)
        }
    }

    private func makeProgrammeButton(_ entry: IPTVEPGEntry, now: Date) -> UIButton {
        let start = max(entry.start, timeWindow.start)
        let end = min(entry.end, timeWindow.end)
        let x = xOffset(for: start)
        // Largeur fidèle à la durée réelle : aucun plancher qui ferait recouvrir
        // le voisin. Un programme très court donne une cellule étroite.
        let width = max(
            1,
            CGFloat(end.timeIntervalSince(start) / 3600) * hourWidth - EnglobedDesign.space8
        )
        let isLive = entry.isAiring(at: now)

        let button = UIButton(type: .system)
        button.tag = isLive ? 1 : 0
        button.frame = CGRect(
            x: x,
            y: EnglobedDesign.space8,
            width: width,
            height: max(EnglobedDesign.space64, rowHeight - EnglobedDesign.space16)
        )
        button.layer.cornerRadius = EnglobedDesign.thumbnailRadius
        button.clipsToBounds = false
        button.backgroundColor = isLive
            ? (reduceTransparency ? GuideUIKitTheme.surface : GuideUIKitTheme.accent.withAlphaComponent(0.35))
            : GuideUIKitTheme.surface
        var config = UIButton.Configuration.plain()
        config.contentInsets = NSDirectionalEdgeInsets(
            top: EnglobedDesign.space8,
            leading: EnglobedDesign.space16,
            bottom: EnglobedDesign.space8,
            trailing: EnglobedDesign.space16
        )
        config.titleLineBreakMode = .byTruncatingTail
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = GuideUIKitTheme.font(.caption2, .medium)
            outgoing.foregroundColor = GuideUIKitTheme.primaryText
            return outgoing
        }
        let title = isLive ? "\(L("Now")) · \(entry.title)" : entry.title
        // Titre visible seulement si la cellule reste lisible : le titre tient en
        // entier, ou il reste assez de largeur pour un extrait tronqué lisible.
        // Sinon cellule nue — le titre est conservé dans le label VoiceOver.
        let font = GuideUIKitTheme.font(.caption2, .medium)
        let availableTextWidth = width - EnglobedDesign.space16 * 2
        let fullTitleWidth = (title as NSString).size(withAttributes: [.font: font]).width
        let showsTitle = availableTextWidth >= min(fullTitleWidth, GuideUIKitTheme.minimumReadableTitleWidth)
        config.title = showsTitle ? title : nil
        config.titleAlignment = .leading
        button.configuration = config
        button.accessibilityIdentifier = entry.id
        button.accessibilityLabel = title
        button.addTarget(self, action: #selector(programmeTapped(_:)), for: .primaryActionTriggered)
        programmeButtons.append(button)
        return button
    }

    private func clearProgrammeButtons() {
        programmeButtons.forEach { $0.removeFromSuperview() }
        programmeButtons.removeAll()
    }

    private func programmeEntry(for button: UIButton) -> IPTVEPGEntry? {
        guard let id = button.accessibilityIdentifier else { return nil }
        return IPTVStore.shared.epgEntries(for: channelId).first { $0.id == id }
    }

    private func xOffset(for date: Date) -> CGFloat {
        CGFloat(date.timeIntervalSince(timeWindow.start) / 3600) * hourWidth
    }

    private func emptyMessage(for state: EPGRowState) -> String {
        switch state {
        case .loading:
            return L("Chargement du guide")
        case .unavailable(.noMatch), .loaded:
            return L("Pas de guide pour cette chaîne")
        case .unavailable(.downloadFailed(let minutes)):
            return L("Guide indisponible, nouvel essai dans %ld min", minutes)
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        for button in [stationButton] + programmeButtons {
            guard let gradient = focusGradientLayer(for: button) else { continue }
            gradient.frame = button.bounds
            gradient.cornerRadius = button.layer.cornerRadius
        }
    }

    @objc private func stationTapped() {
        playId(channelId)
    }

    @objc private func programmeTapped(_ sender: UIButton) {
        guard let entry = programmeEntry(for: sender) else { return }
        let name = IPTVStore.shared.channel(id: channelId)?.name ?? ""
        onOpenProgram(GuideProgramSelection(channelId: channelId, channelName: name, entry: entry))
    }
}
