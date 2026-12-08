import IPTVKit
import UIKit

/// Contrôleur UIKit du guide : `UICollectionView` virtualisé + header/rangées UIKit pures.
@MainActor
final class GuideUIKitChannelListController: UIViewController,
    UICollectionViewDataSource,
    UICollectionViewDelegateFlowLayout
{
    private lazy var collectionView: UICollectionView = {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .vertical
        layout.minimumLineSpacing = 0
        layout.minimumInteritemSpacing = 0
        layout.sectionHeadersPinToVisibleBounds = true
        let view = UICollectionView(frame: .zero, collectionViewLayout: layout)
        view.backgroundColor = .clear
        view.alwaysBounceVertical = true
        view.contentInsetAdjustmentBehavior = .never
        view.remembersLastFocusedIndexPath = false
        view.dataSource = self
        view.delegate = self
        view.register(GuideUIKitRowCell.self, forCellWithReuseIdentifier: GuideUIKitRowCell.reuseId)
        view.register(
            GuideUIKitHeaderReusableView.self,
            forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader,
            withReuseIdentifier: GuideUIKitHeaderReusableView.reuseId
        )
        return view
    }()

    private let viewportTracker = GuideViewportTracker()
    private var lastLayoutWidth: CGFloat = 0
    private var epgWatchTask: Task<Void, Never>?
    private var lastEPGRevision: UInt64 = 0
    private var lastNowTickBucket: Int = -1

    var channelIds: [String] = []
    var indexById: [String: Int] = [:]
    var window: (start: Date, end: Date) = (.now, .now)
    var prefetchBusy = false
    var playId: (String) -> Void = { _ in }
    var onOpenProgram: (GuideProgramSelection) -> Void = { _ in }
    var onViewport: (_ first: Int, _ last: Int, _ direction: Int) -> Void = { _, _, _ in }
    var onRetryGuide: (() -> Void)?
    var focusBridge: GuideFocusBridge?
    var rowHeight: CGFloat = Theme.px(72)
    var labelWidth: CGFloat = Theme.px(200)
    var hourWidth: CGFloat = Theme.px(220)
    var totalWidth: CGFloat = Theme.px(220)
    var contentInsets = NSDirectionalEdgeInsets(
        top: 0,
        leading: Theme.px(12),
        bottom: Theme.px(40),
        trailing: Theme.px(32)
    )

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(collectionView)
        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: view.topAnchor),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        applyContentInsets()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        startEPGWatch()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        epgWatchTask?.cancel()
        epgWatchTask = nil
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let width = collectionView.bounds.width
        guard width > 1, abs(width - lastLayoutWidth) > 0.5 else { return }
        lastLayoutWidth = width
        collectionView.collectionViewLayout.invalidateLayout()
    }

    func apply(_ model: GuideUIKitChannelListModel) {
        let idsChanged = channelIds != model.channelIds
        let windowChanged = window.start != model.window.start || window.end != model.window.end
        let metricsChanged = abs(hourWidth - model.hourWidth) > 0.5
            || abs(totalWidth - model.totalWidth) > 0.5
            || abs(labelWidth - model.labelWidth) > 0.5
            || abs(rowHeight - model.rowHeight) > 0.5

        channelIds = model.channelIds
        indexById = model.indexById
        window = model.window
        prefetchBusy = model.prefetchBusy
        playId = model.playId
        onOpenProgram = model.onOpenProgram
        onViewport = model.onViewport
        onRetryGuide = model.onRetryGuide
        focusBridge = model.focusBridge
        rowHeight = model.rowHeight
        labelWidth = model.labelWidth
        hourWidth = model.hourWidth
        totalWidth = model.totalWidth
        contentInsets = model.contentInsets
        applyContentInsets()

        if idsChanged || windowChanged || metricsChanged {
            collectionView.reloadData()
        } else if isViewLoaded {
            for cell in collectionView.visibleCells {
                guard let indexPath = collectionView.indexPath(for: cell) else { continue }
                configureRowCell(cell, at: indexPath)
            }
            refreshVisibleHeaders()
        }
    }

    private func applyContentInsets() {
        collectionView.contentInset = UIEdgeInsets(
            top: contentInsets.top,
            left: contentInsets.leading,
            bottom: contentInsets.bottom,
            right: contentInsets.trailing
        )
        collectionView.scrollIndicatorInsets = collectionView.contentInset
    }

    // MARK: - Data source

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        channelIds.count
    }

    func collectionView(
        _ collectionView: UICollectionView,
        cellForItemAt indexPath: IndexPath
    ) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: GuideUIKitRowCell.reuseId,
            for: indexPath
        )
        configureRowCell(cell, at: indexPath)
        return cell
    }

    func collectionView(
        _ collectionView: UICollectionView,
        viewForSupplementaryElementOfKind kind: String,
        at indexPath: IndexPath
    ) -> UICollectionReusableView {
        let header = collectionView.dequeueReusableSupplementaryView(
            ofKind: kind,
            withReuseIdentifier: GuideUIKitHeaderReusableView.reuseId,
            for: indexPath
        )
        if let typed = header as? GuideUIKitHeaderReusableView {
            typed.apply(
                window: window,
                labelWidth: labelWidth,
                hourWidth: hourWidth,
                totalWidth: totalWidth
            )
        }
        return header
    }

    func collectionView(
        _ collectionView: UICollectionView,
        layout collectionViewLayout: UICollectionViewLayout,
        sizeForItemAt indexPath: IndexPath
    ) -> CGSize {
        let width = max(
            1,
            collectionView.bounds.width - contentInsets.leading - contentInsets.trailing
        )
        return CGSize(width: width, height: rowHeight)
    }

    func collectionView(
        _ collectionView: UICollectionView,
        layout collectionViewLayout: UICollectionViewLayout,
        referenceSizeForHeaderInSection section: Int
    ) -> CGSize {
        let width = max(
            1,
            collectionView.bounds.width - contentInsets.leading - contentInsets.trailing
        )
        return CGSize(width: width, height: GuideUIKitHeaderReusableView.preferredHeight)
    }

    func collectionView(
        _ collectionView: UICollectionView,
        willDisplay cell: UICollectionViewCell,
        forItemAt indexPath: IndexPath
    ) {
        guard channelIds.indices.contains(indexPath.item) else { return }
        let id = channelIds[indexPath.item]
        guard let index = indexById[id] else { return }
        if let report = viewportTracker.note(index, appearing: true) {
            onViewport(report.lo, report.hi, report.direction)
        }
    }

    func collectionView(
        _ collectionView: UICollectionView,
        didEndDisplaying cell: UICollectionViewCell,
        forItemAt indexPath: IndexPath
    ) {
        guard channelIds.indices.contains(indexPath.item) else { return }
        let id = channelIds[indexPath.item]
        guard let index = indexById[id] else { return }
        if let report = viewportTracker.note(index, appearing: false) {
            onViewport(report.lo, report.hi, report.direction)
        }
    }

    private func configureRowCell(_ cell: UICollectionViewCell, at indexPath: IndexPath) {
        guard channelIds.indices.contains(indexPath.item),
              let row = cell as? GuideUIKitRowCell else { return }
        let id = channelIds[indexPath.item]
        let bridge = focusBridge
        row.playId = playId
        row.onOpenProgram = onOpenProgram
        row.onRetryGuide = onRetryGuide
        row.onFocusChannel = { bridge?.focusChannel(id) }
        row.onFocusProgram = { entry in
            bridge?.focusProgram(channelId: id, entry: entry)
        }
        row.configure(
            channelId: id,
            window: window,
            rowHeight: rowHeight,
            labelWidth: labelWidth,
            hourWidth: hourWidth,
            totalWidth: totalWidth,
            prefetchBusy: prefetchBusy
        )
    }

    private func startEPGWatch() {
        epgWatchTask?.cancel()
        lastEPGRevision = IPTVEPGSignal.shared.revision
        lastNowTickBucket = Int(Date.now.timeIntervalSince1970) / 30
        epgWatchTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(500))
                guard let self, !Task.isCancelled else { return }
                let revision = IPTVEPGSignal.shared.revision
                let tickBucket = Int(Date.now.timeIntervalSince1970) / 30
                guard revision != self.lastEPGRevision || tickBucket != self.lastNowTickBucket else {
                    continue
                }
                self.lastEPGRevision = revision
                self.lastNowTickBucket = tickBucket
                self.refreshVisibleRows()
            }
        }
    }

    private func refreshVisibleRows() {
        for cell in collectionView.visibleCells {
            guard let indexPath = collectionView.indexPath(for: cell) else { continue }
            configureRowCell(cell, at: indexPath)
        }
        refreshVisibleHeaders(nowOnly: true)
    }

    private func refreshVisibleHeaders(nowOnly: Bool = false) {
        for case let header as GuideUIKitHeaderReusableView in collectionView.visibleSupplementaryViews(
            ofKind: UICollectionView.elementKindSectionHeader
        ) {
            if nowOnly {
                header.refreshNowMarker()
            } else {
                header.apply(
                    window: window,
                    labelWidth: labelWidth,
                    hourWidth: hourWidth,
                    totalWidth: totalWidth
                )
            }
        }
    }
}
