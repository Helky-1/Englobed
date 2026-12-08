import UIKit

/// En-tête timeline du guide — 100 % UIKit (plus de `UIHostingController` / `AnyView`).
@MainActor
final class GuideUIKitHeaderReusableView: UICollectionReusableView {
    static let reuseId = "guide.header"
    static let preferredHeight = Theme.px(40)

    private let backgroundFill = UIView()
    private let labelSpacer = UIView()
    private let laneView = UIView()
    private let nowBadge = UIView()
    private let nowBadgeLabel = UILabel()
    private let nowLine = UIView()
    private var tickLabels: [UILabel] = []

    private var timeWindow: (start: Date, end: Date) = (.now, .now)
    private var labelWidth: CGFloat = 0
    private var hourWidth: CGFloat = 0
    private var totalWidth: CGFloat = 0

    private var labelWidthConstraint: NSLayoutConstraint!
    private var laneWidthConstraint: NSLayoutConstraint!
    private var nowLineLeading: NSLayoutConstraint!

    private static let timeLabel: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = .autoupdatingCurrent
        formatter.setLocalizedDateFormatFromTemplate("HHmm")
        return formatter
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        clipsToBounds = true
        isAccessibilityElement = false

        backgroundFill.translatesAutoresizingMaskIntoConstraints = false
        backgroundFill.backgroundColor = UIColor(white: 16 / 255, alpha: 0.96)
        backgroundFill.isUserInteractionEnabled = false
        addSubview(backgroundFill)

        labelSpacer.translatesAutoresizingMaskIntoConstraints = false
        labelSpacer.backgroundColor = UIColor(white: 16 / 255, alpha: 0.55)
        labelSpacer.isAccessibilityElement = false
        addSubview(labelSpacer)

        laneView.translatesAutoresizingMaskIntoConstraints = false
        // Pas de clip : le badge « Now » peut dépasser un peu en bord de fenêtre.
        laneView.clipsToBounds = false
        laneView.isAccessibilityElement = false
        addSubview(laneView)

        nowBadge.translatesAutoresizingMaskIntoConstraints = false
        nowBadge.backgroundColor = UIColor.red.withAlphaComponent(0.18)
        nowBadge.layer.cornerRadius = Theme.px(8)
        nowBadge.clipsToBounds = true
        nowBadge.isHidden = true
        nowBadge.isAccessibilityElement = true
        nowBadge.accessibilityLabel = L("Now")
        laneView.addSubview(nowBadge)

        nowBadgeLabel.translatesAutoresizingMaskIntoConstraints = false
        nowBadgeLabel.text = L("Now")
        nowBadgeLabel.font = .systemFont(ofSize: Theme.px(Theme.xs), weight: .semibold)
        nowBadgeLabel.textColor = .red
        nowBadgeLabel.textAlignment = .center
        nowBadgeLabel.isAccessibilityElement = false
        nowBadge.addSubview(nowBadgeLabel)

        nowLine.translatesAutoresizingMaskIntoConstraints = false
        nowLine.backgroundColor = UIColor.red.withAlphaComponent(0.9)
        nowLine.isHidden = true
        nowLine.isUserInteractionEnabled = false
        laneView.addSubview(nowLine)

        labelWidthConstraint = labelSpacer.widthAnchor.constraint(equalToConstant: Theme.px(200))
        laneWidthConstraint = laneView.widthAnchor.constraint(equalToConstant: Theme.px(220))
        nowLineLeading = nowLine.leadingAnchor.constraint(equalTo: laneView.leadingAnchor)

        NSLayoutConstraint.activate([
            backgroundFill.topAnchor.constraint(equalTo: topAnchor),
            backgroundFill.leadingAnchor.constraint(equalTo: leadingAnchor),
            backgroundFill.trailingAnchor.constraint(equalTo: trailingAnchor),
            backgroundFill.bottomAnchor.constraint(equalTo: bottomAnchor),

            labelSpacer.leadingAnchor.constraint(equalTo: leadingAnchor),
            labelSpacer.topAnchor.constraint(equalTo: topAnchor),
            labelSpacer.heightAnchor.constraint(equalToConstant: Theme.px(32)),
            labelWidthConstraint,

            laneView.leadingAnchor.constraint(
                equalTo: labelSpacer.trailingAnchor,
                constant: Theme.px(8)
            ),
            laneView.topAnchor.constraint(equalTo: topAnchor),
            laneView.heightAnchor.constraint(equalToConstant: Theme.px(32)),
            laneView.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
            laneWidthConstraint,

            nowBadge.topAnchor.constraint(equalTo: laneView.topAnchor),
            nowBadge.centerXAnchor.constraint(equalTo: nowLine.centerXAnchor),
            nowBadge.heightAnchor.constraint(equalToConstant: Theme.px(18)),

            nowBadgeLabel.topAnchor.constraint(equalTo: nowBadge.topAnchor),
            nowBadgeLabel.bottomAnchor.constraint(equalTo: nowBadge.bottomAnchor),
            nowBadgeLabel.leadingAnchor.constraint(
                equalTo: nowBadge.leadingAnchor,
                constant: Theme.px(4)
            ),
            nowBadgeLabel.trailingAnchor.constraint(
                equalTo: nowBadge.trailingAnchor,
                constant: -Theme.px(4)
            ),

            nowLine.topAnchor.constraint(equalTo: nowBadge.bottomAnchor, constant: Theme.px(2)),
            nowLineLeading,
            nowLine.widthAnchor.constraint(equalToConstant: 2),
            nowLine.heightAnchor.constraint(equalToConstant: Theme.px(10)),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func prepareForReuse() {
        super.prepareForReuse()
        clearTicks()
        nowBadge.isHidden = true
        nowLine.isHidden = true
    }

    func apply(
        timeWindow: (start: Date, end: Date),
        labelWidth: CGFloat,
        hourWidth: CGFloat,
        totalWidth: CGFloat,
        now: Date = .now
    ) {
        let metricsChanged = abs(self.labelWidth - labelWidth) > 0.5
            || abs(self.hourWidth - hourWidth) > 0.5
            || abs(self.totalWidth - totalWidth) > 0.5
            || self.timeWindow.start != timeWindow.start
            || self.timeWindow.end != timeWindow.end

        self.timeWindow = timeWindow
        self.labelWidth = labelWidth
        self.hourWidth = hourWidth
        self.totalWidth = totalWidth

        labelWidthConstraint.constant = labelWidth
        laneWidthConstraint.constant = totalWidth

        // `prepareForReuse` vide les ticks : reconstruire si métriques changent ou liste vide.
        if metricsChanged || tickLabels.isEmpty {
            rebuildTicks()
        }
        updateNowMarker(at: now)
    }

    /// Rafraîchit uniquement le marqueur « Now » (tick 30 s / EPG watch).
    func refreshNowMarker(at now: Date = .now) {
        updateNowMarker(at: now)
    }

    // MARK: - Private

    private var tickStepHours: Double {
        timeWindow.end.timeIntervalSince(timeWindow.start) >= 18 * 3600 ? 2 : 1
    }

    private var tickWidth: CGFloat {
        hourWidth * CGFloat(tickStepHours)
    }

    private func hourTicks() -> [Date] {
        var ticks: [Date] = []
        var cursor = timeWindow.start
        let step = tickStepHours * 3600
        while cursor < timeWindow.end {
            ticks.append(cursor)
            cursor = cursor.addingTimeInterval(step)
        }
        return ticks
    }

    private func rebuildTicks() {
        clearTicks()
        let width = tickWidth
        for (index, tick) in hourTicks().enumerated() {
            let label = UILabel()
            label.translatesAutoresizingMaskIntoConstraints = false
            label.font = .systemFont(ofSize: Theme.px(Theme.xs), weight: .medium)
            label.textColor = UIColor(white: 143 / 255, alpha: 1)
            label.text = Self.timeLabel.string(from: tick)
            label.isAccessibilityElement = true
            label.accessibilityTraits = .staticText
            laneView.insertSubview(label, at: index)
            NSLayoutConstraint.activate([
                label.leadingAnchor.constraint(
                    equalTo: laneView.leadingAnchor,
                    constant: CGFloat(index) * width
                ),
                label.centerYAnchor.constraint(equalTo: laneView.centerYAnchor),
                label.widthAnchor.constraint(equalToConstant: max(width - Theme.px(4), Theme.px(32))),
            ])
            tickLabels.append(label)
        }
        laneView.bringSubviewToFront(nowBadge)
        laneView.bringSubviewToFront(nowLine)
    }

    private func clearTicks() {
        tickLabels.forEach { $0.removeFromSuperview() }
        tickLabels.removeAll()
    }

    private func updateNowMarker(at now: Date) {
        let nowInWindow = now >= timeWindow.start && now <= timeWindow.end
        nowBadge.isHidden = !nowInWindow
        nowLine.isHidden = !nowInWindow
        guard nowInWindow else { return }

        // Trait aligné sur les rangées (`GuideUIKitRowCell.nowMarker`) ; badge centré dessus.
        nowLineLeading.constant = CGFloat(now.timeIntervalSince(timeWindow.start) / 3600) * hourWidth
        laneView.bringSubviewToFront(nowBadge)
        laneView.bringSubviewToFront(nowLine)
    }
}
