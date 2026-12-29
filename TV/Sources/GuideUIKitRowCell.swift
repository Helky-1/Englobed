import EnglobeDCore
import IPTVKit
import SwiftUI
import UIKit

/// Rangée guide 100 % UIKit — focus tvOS natif + logo (H5.2 / H5.3).
@MainActor
final class GuideUIKitRowCell: UICollectionViewCell {
    static let reuseId = "GuideUIKitRowCell"

    private static let logoSize = GuideUIKitTheme.logoSize

    private let stationButton = UIButton(type: .system)
    private let logoContainer = UIView()
    private let logoFallback = UILabel()
    private let logoView = UIImageView()
    private let nameLabel = UILabel()
    private let nowLabel = UILabel()
    private let laneView = UIView()
    private let laneBackground = UIView()
    private let emptyLabel = UILabel()
    private let nowMarker = UIView()
    private var programmeButtons: [UIButton] = []
    private var logoTask: Task<Void, Never>?
    private var logoURL: URL?

    private var channelId: String = ""
    private var timeWindow: (start: Date, end: Date) = (.now, .now)
    private var rowHeight: CGFloat = 0
    private var labelWidth: CGFloat = 0
    private var hourWidth: CGFloat = 0
    private var totalWidth: CGFloat = 0
    private var prefetchBusy = false
    private var reduceTransparency: Bool { UIAccessibility.isReduceTransparencyEnabled }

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
        logoContainer.layer.cornerRadius = EnglobedTheme.Design.thumbnailRadius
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

        nameLabel.font = GuideUIKitTheme.font(.body, .semibold)
        nameLabel.textColor = GuideUIKitTheme.primaryText
        nameLabel.numberOfLines = 1
        nameLabel.lineBreakMode = .byTruncatingTail
        nameLabel.translatesAutoresizingMaskIntoConstraints = false

        nowLabel.font = GuideUIKitTheme.font(.caption2)
        nowLabel.textColor = GuideUIKitTheme.tertiaryText
        nowLabel.numberOfLines = 1
        nowLabel.lineBreakMode = .byTruncatingTail
        nowLabel.translatesAutoresizingMaskIntoConstraints = false

        let textStack = UIStackView(arrangedSubviews: [nameLabel, nowLabel])
        textStack.axis = .vertical
        textStack.spacing = EnglobedTheme.Design.space8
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
                constant: EnglobedTheme.Design.space8
            ),
            logoView.leadingAnchor.constraint(
                equalTo: logoContainer.leadingAnchor,
                constant: EnglobedTheme.Design.space8
            ),
            logoView.trailingAnchor.constraint(
                equalTo: logoContainer.trailingAnchor,
                constant: -EnglobedTheme.Design.space8
            ),
            logoView.bottomAnchor.constraint(
                equalTo: logoContainer.bottomAnchor,
                constant: -EnglobedTheme.Design.space8
            ),

            textStack.leadingAnchor.constraint(
                equalTo: logoContainer.trailingAnchor,
                constant: EnglobedTheme.Design.space16
            ),
            textStack.trailingAnchor.constraint(
                equalTo: stationButton.trailingAnchor,
                constant: -EnglobedTheme.Design.space8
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
                constant: EnglobedTheme.Design.space16
            ),
            emptyLabel.centerYAnchor.constraint(equalTo: laneView.centerYAnchor),
            emptyLabel.trailingAnchor.constraint(
                lessThanOrEqualTo: laneView.trailingAnchor,
                constant: -EnglobedTheme.Design.space16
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
        stationButton.layer.cornerRadius = EnglobedTheme.Design.thumbnailRadius

        let channel = IPTVStore.shared.channel(id: channelId)
        let name = channel?.name ?? " "
        nameLabel.text = name
        let pair = IPTVStore.shared.nowAndNext(for: channelId, at: now)
        let nowTitle = pair.now?.title ?? L("Live")
        nowLabel.text = L("Now: %@", nowTitle)
        stationButton.accessibilityLabel = name
        stationButton.accessibilityHint = L("Now: %@", nowTitle)

        applyLogoFallback(name: name)
        loadLogo(url: channel?.logoURL)

        rebuildProgrammes(now: now)
        applyFocusChrome(to: stationButton, focused: stationButton.isFocused)
        for button in programmeButtons {
            applyFocusChrome(to: button, focused: button.isFocused)
        }
    }

    // MARK: - Logo

    private func applyLogoFallback(name: String) {
        logoContainer.backgroundColor = UIColor(ChannelArtwork.placeholderColor(for: name))
        logoFallback.text = nil
        logoFallback.isHidden = true
        logoView.isHidden = true
        logoView.image = nil
    }

    private func loadLogo(url: URL?) {
        cancelLogoLoad()
        logoURL = url
        guard let url else { return }

        let pixels = ImageMemoryCache.maxPixelSize(
            for: Self.logoSize,
            scale: traitCollection.displayScale
        )
        if let cached = ImageMemoryCache.image(for: url, maxPixelSize: pixels) {
            applyLogoImage(cached, for: url)
            return
        }

        let expected = url
        logoTask = Task { [weak self] in
            let image = await ImageMemoryCache.load(url, maxPixelSize: pixels)
            guard let self, !Task.isCancelled, self.logoURL == expected else { return }
            if let image {
                self.applyLogoImage(image, for: expected)
            }
        }
    }

    private func applyLogoImage(_ image: UIImage, for url: URL) {
        guard logoURL == url else { return }
        logoView.image = image
        logoView.isHidden = false
        logoFallback.isHidden = true
    }

    private func cancelLogoLoad() {
        logoTask?.cancel()
        logoTask = nil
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
        let width = max(
            EnglobedTheme.Design.space64,
            CGFloat(end.timeIntervalSince(start) / 3600) * hourWidth - EnglobedTheme.Design.space8
        )
        let isLive = entry.isAiring(at: now)

        let button = UIButton(type: .system)
        button.tag = isLive ? 1 : 0
        button.frame = CGRect(
            x: x,
            y: EnglobedTheme.Design.space8,
            width: width,
            height: max(EnglobedTheme.Design.space64, rowHeight - EnglobedTheme.Design.space16)
        )
        button.layer.cornerRadius = EnglobedTheme.Design.thumbnailRadius
        button.clipsToBounds = false
        button.backgroundColor = isLive
            ? (reduceTransparency ? GuideUIKitTheme.surface : GuideUIKitTheme.accent.withAlphaComponent(0.35))
            : GuideUIKitTheme.surface
        var config = UIButton.Configuration.plain()
        config.contentInsets = NSDirectionalEdgeInsets(
            top: EnglobedTheme.Design.space8,
            leading: EnglobedTheme.Design.space16,
            bottom: EnglobedTheme.Design.space8,
            trailing: EnglobedTheme.Design.space16
        )
        config.titleLineBreakMode = .byTruncatingTail
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = GuideUIKitTheme.font(.caption2, .medium)
            outgoing.foregroundColor = GuideUIKitTheme.primaryText
            return outgoing
        }
        let title = isLive ? "\(L("Now")) · \(entry.title)" : entry.title
        config.title = title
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

    private func applyFocusChrome(to button: UIButton, focused: Bool) {
        let scale = focused && !GuideUIKitTheme.reduceMotion
            ? EnglobedTheme.Design.commandFocusScale
            : 1
        button.transform = CGAffineTransform(scaleX: scale, y: scale)
        button.layer.borderWidth = 0
        button.layer.borderColor = nil
        button.layer.shadowOpacity = focused ? Float(EnglobedTheme.Design.focusShadowOpacity) : 0
        button.layer.shadowRadius = focused ? EnglobedTheme.Design.focusShadowRadius : 0
        button.layer.shadowOffset = focused
            ? CGSize(width: 0, height: EnglobedTheme.Design.focusShadowY)
            : .zero
        button.layer.shadowColor = UIColor.black.cgColor

        if button === stationButton {
            button.backgroundColor = focused ? .white : GuideUIKitTheme.surface(alpha: 0.55)
            nameLabel.textColor = focused ? GuideUIKitTheme.ink : GuideUIKitTheme.primaryText
            nowLabel.textColor = focused ? GuideUIKitTheme.ink : GuideUIKitTheme.tertiaryText
            logoFallback.textColor = focused ? GuideUIKitTheme.ink : GuideUIKitTheme.secondaryText
            return
        }

        let isLive = button.tag == 1
        button.backgroundColor = focused
            ? .white
            : (isLive && !reduceTransparency
                ? GuideUIKitTheme.accent.withAlphaComponent(0.35)
                : GuideUIKitTheme.surface)
        var config = button.configuration ?? UIButton.Configuration.plain()
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = GuideUIKitTheme.font(.caption2, .medium)
            outgoing.foregroundColor = focused ? GuideUIKitTheme.ink : GuideUIKitTheme.primaryText
            return outgoing
        }
        button.configuration = config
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
