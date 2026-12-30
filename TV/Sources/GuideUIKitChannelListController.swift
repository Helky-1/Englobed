import IPTVKit
import UIKit

/// Contrôleur UIKit du guide : `UICollectionView` sur `totalCount` + cache de pages.
@MainActor
final class GuideUIKitChannelListController: UIViewController,
    UICollectionViewDataSource,
    UICollectionViewDelegateFlowLayout,
    UICollectionViewDataSourcePrefetching
{
    private lazy var collectionView: UICollectionView = {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .vertical
        layout.minimumLineSpacing = EnglobedDesign.space16
        layout.minimumInteritemSpacing = 0
        layout.sectionHeadersPinToVisibleBounds = true
        let view = UICollectionView(frame: .zero, collectionViewLayout: layout)
        view.backgroundColor = .clear
        view.clipsToBounds = false
        view.alwaysBounceVertical = true
        view.contentInsetAdjustmentBehavior = .never
        view.remembersLastFocusedIndexPath = false
        view.dataSource = self
        view.delegate = self
        view.prefetchDataSource = self
        view.isPrefetchingEnabled = true
        view.register(GuideUIKitRowCell.self, forCellWithReuseIdentifier: GuideUIKitRowCell.reuseId)
        view.register(
            GuideUIKitHeaderReusableView.self,
            forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader,
            withReuseIdentifier: GuideUIKitHeaderReusableView.reuseId
        )
        return view
    }()

    private let pageCache = GuideChannelPageCache()
    private let viewportTracker = GuideViewportTracker()
    private var lastLayoutWidth: CGFloat = 0
    private var epgWatchTask: Task<Void, Never>?
    private var pageLoadTasks: [Int: Task<Void, Never>] = [:]
    private var lastEPGRevision: UInt64 = 0
    private var lastNowTickBucket: Int = -1
    /// Hauteur calculée par chaîne (nom en entier → la ligne grandit), mise en cache.
    private var rowHeightCache: [String: CGFloat] = [:]
    /// Nom affiché + qualité calculés une fois par chaîne (regex statiques IPTVKit).
    private var displayNameCache: [String: (name: String, quality: IPTVChannelDisplayQuality?)] = [:]
    /// Label de mesure configuré **identiquement** à celui de la cellule (même fonte,
    /// même césure par mot) : la hauteur calculée correspond au rendu réel, sans
    /// débordement ni espace mort. Reconfiguré à chaque mesure (fonte scaled à jour).
    private let nameMeasurementLabel: UILabel = {
        let label = UILabel()
        label.numberOfLines = 0
        label.lineBreakMode = .byWordWrapping
        return label
    }()

    var totalCount: Int = 0
    var categoryId: String?
    var preferredChannelId: String?
    var timeWindow: (start: Date, end: Date) = (.now, .now)
    var prefetchBusy = false
    var playId: (String) -> Void = { _ in }
    var onOpenProgram: (GuideProgramSelection) -> Void = { _ in }
    var onViewport: (_ first: Int, _ last: Int, _ direction: Int) -> Void = { _, _, _ in }
    var onRetryGuide: (() -> Void)?
    var focusBridge: GuideFocusBridge?
    var rowHeight: CGFloat = GuideUIKitTheme.rowHeight
    var labelWidth: CGFloat = GuideUIKitTheme.labelWidth
    var hourWidth: CGFloat = GuideUIKitTheme.preferredHourWidth
    var totalWidth: CGFloat = GuideUIKitTheme.preferredHourWidth
    var contentInsets = NSDirectionalEdgeInsets(
        top: 0,
        leading: 0,
        bottom: GuideUIKitTheme.contentBottom,
        trailing: 0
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
        cancelPageLoads()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let width = collectionView.bounds.width
        guard width > 1, abs(width - lastLayoutWidth) > 0.5 else { return }
        lastLayoutWidth = width
        collectionView.collectionViewLayout.invalidateLayout()
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        rowHeight = GuideUIKitTheme.rowHeight(for: traitCollection)
        rowHeightCache.removeAll()
        if isViewLoaded {
            collectionView.collectionViewLayout.invalidateLayout()
            collectionView.reloadData()
            refreshVisibleHeaders()
        }
    }

    func apply(_ model: GuideUIKitChannelListModel) {
        let countChanged = totalCount != model.totalCount
        let categoryChanged = categoryId != model.categoryId
        let windowChanged = timeWindow.start != model.window.start || timeWindow.end != model.window.end
        let resolvedRowHeight = GuideUIKitTheme.rowHeight(for: traitCollection, base: model.rowHeight)
        let metricsChanged = abs(hourWidth - model.hourWidth) > 0.5
            || abs(totalWidth - model.totalWidth) > 0.5
            || abs(labelWidth - model.labelWidth) > 0.5
            || abs(rowHeight - resolvedRowHeight) > 0.5

        totalCount = model.totalCount
        categoryId = model.categoryId
        preferredChannelId = model.preferredChannelId
        timeWindow = model.window
        prefetchBusy = model.prefetchBusy
        playId = model.playId
        onOpenProgram = model.onOpenProgram
        onViewport = model.onViewport
        onRetryGuide = model.onRetryGuide
        focusBridge = model.focusBridge
        pageCache.loadPage = model.loadPage
        rowHeight = resolvedRowHeight
        labelWidth = model.labelWidth
        hourWidth = model.hourWidth
        totalWidth = model.totalWidth
        contentInsets = model.contentInsets
        applyContentInsets()

        if countChanged || categoryChanged {
            pageCache.invalidate()
            rowHeightCache.removeAll()
            displayNameCache.removeAll()
            cancelPageLoads()
            collectionView.reloadData()
            seedPreferredPage()
        } else if windowChanged || metricsChanged {
            rowHeightCache.removeAll()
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

    private func seedPreferredPage() {
        guard totalCount > 0 else { return }
        let seedIndex: Int
        if let preferred = preferredChannelId,
           let absolute = IPTVStore.shared.channelAbsoluteIndex(preferred, categoryId: categoryId) {
            seedIndex = min(max(0, absolute), totalCount - 1)
        } else {
            seedIndex = 0
        }
        requestPage(containing: seedIndex, reloadVisible: true)
    }

    // MARK: - Data source

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        totalCount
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
                timeWindow: timeWindow,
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
        let height: CGFloat
        if let id = pageCache.id(at: indexPath.item) {
            height = rowHeight(forChannelId: id)
        } else {
            height = rowHeight
        }
        return CGSize(width: width, height: height)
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
        return CGSize(
            width: width,
            height: GuideUIKitTheme.headerHeight(for: traitCollection)
        )
    }

    func collectionView(
        _ collectionView: UICollectionView,
        willDisplay cell: UICollectionViewCell,
        forItemAt indexPath: IndexPath
    ) {
        let index = indexPath.item
        guard index >= 0, index < totalCount else { return }
        requestPage(containing: index, reloadVisible: false)
        if let report = viewportTracker.note(index, appearing: true) {
            onViewport(report.lo, report.hi, report.direction)
        }
    }

    func collectionView(
        _ collectionView: UICollectionView,
        didEndDisplaying cell: UICollectionViewCell,
        forItemAt indexPath: IndexPath
    ) {
        let index = indexPath.item
        guard index >= 0, index < totalCount else { return }
        if let report = viewportTracker.note(index, appearing: false) {
            onViewport(report.lo, report.hi, report.direction)
        }
    }

    func collectionView(
        _ collectionView: UICollectionView,
        prefetchItemsAt indexPaths: [IndexPath]
    ) {
        for path in indexPaths {
            requestPage(containing: path.item, reloadVisible: false)
        }
    }

    func collectionView(
        _ collectionView: UICollectionView,
        cancelPrefetchingForItemsAt indexPaths: [IndexPath]
    ) {
        // Pages partagées — pas d’annulation fine ; les tasks sont bornées LRU.
        _ = indexPaths
    }

    private func configureRowCell(_ cell: UICollectionViewCell, at indexPath: IndexPath) {
        guard let row = cell as? GuideUIKitRowCell else { return }
        let absoluteIndex = indexPath.item
        guard absoluteIndex >= 0, absoluteIndex < totalCount else { return }

        if pageCache.id(at: absoluteIndex) == nil {
            requestPage(containing: absoluteIndex, reloadVisible: true)
        }
        guard let id = pageCache.id(at: absoluteIndex) else {
            row.prepareForReuse()
            return
        }

        let bridge = focusBridge
        row.playId = playId
        row.onOpenProgram = onOpenProgram
        row.onRetryGuide = onRetryGuide
        row.onFocusChannel = { bridge?.focusChannel(id) }
        row.onFocusProgram = { entry in
            bridge?.focusProgram(channelId: id, entry: entry)
        }
        let display = displayName(forChannelId: id)
        row.configure(
            channelId: id,
            displayName: display.name,
            quality: display.quality,
            timeWindow: timeWindow,
            rowHeight: rowHeight(forChannelId: id),
            labelWidth: labelWidth,
            hourWidth: hourWidth,
            totalWidth: totalWidth,
            prefetchBusy: prefetchBusy
        )
    }

    /// Nom affiché + qualité, calculés une fois par chaîne puis mis en cache.
    private func displayName(forChannelId id: String) -> (name: String, quality: IPTVChannelDisplayQuality?) {
        if let cached = displayNameCache[id] { return cached }
        let raw = IPTVStore.shared.channel(id: id)?.name ?? ""
        let display = IPTVChannelDisplayName.make(raw: raw)
        displayNameCache[id] = display
        return display
    }

    /// Hauteur de la rangée : le nom en entier peut la faire grandir au-delà de la
    /// hauteur de base. Mesurée avec un label configuré comme celui de la cellule
    /// (`sizeThatFits`), puis mise en cache par chaîne.
    private func rowHeight(forChannelId id: String) -> CGFloat {
        if let cached = rowHeightCache[id] { return cached }
        let display = displayName(forChannelId: id)
        let textWidth = max(
            1,
            labelWidth
                - GuideUIKitTheme.channelLogoSize.width
                - EnglobedDesign.space16
                - EnglobedDesign.space8 * 2
        )
        nameMeasurementLabel.font = GuideUIKitTheme.font(.body, .semibold)
        nameMeasurementLabel.text = display.name
        let fitting = nameMeasurementLabel.sizeThatFits(
            CGSize(width: textWidth, height: .greatestFiniteMagnitude)
        )
        let nameHeight = ceil(fitting.height)
        let nowRowHeight = GuideUIKitTheme.font(.caption2, .bold).lineHeight + EnglobedDesign.space8
        let needed = nameHeight + EnglobedDesign.space8 + nowRowHeight + EnglobedDesign.space16
        let height = max(rowHeight, ceil(needed))
        rowHeightCache[id] = height
        return height
    }

    private func requestPage(containing absoluteIndex: Int, reloadVisible: Bool) {
        guard absoluteIndex >= 0, absoluteIndex < totalCount else { return }
        if pageCache.id(at: absoluteIndex) != nil {
            if reloadVisible { /* already hot */ }
            return
        }
        let pageIndex = absoluteIndex / GuideChannelPageCache.pageSize
        guard pageLoadTasks[pageIndex] == nil else { return }
        pageLoadTasks[pageIndex] = Task { [weak self] in
            guard let self else { return }
            await self.pageCache.prefetch(around: absoluteIndex)
            self.pageLoadTasks[pageIndex] = nil
            guard !Task.isCancelled, self.isViewLoaded else { return }
            let visible = self.collectionView.indexPathsForVisibleItems.filter {
                $0.item / GuideChannelPageCache.pageSize == pageIndex
            }
            if !visible.isEmpty {
                self.collectionView.reloadItems(at: visible)
            } else if reloadVisible {
                self.collectionView.reloadItems(at: [IndexPath(item: absoluteIndex, section: 0)])
            }
            if let preferred = self.preferredChannelId,
               self.focusBridge?.channelId == nil,
               let id = self.pageCache.id(at: absoluteIndex),
               id == preferred || absoluteIndex == 0 {
                self.focusBridge?.focusChannel(id)
            }
        }
    }

    private func cancelPageLoads() {
        for task in pageLoadTasks.values {
            task.cancel()
        }
        pageLoadTasks.removeAll()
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
                    timeWindow: timeWindow,
                    labelWidth: labelWidth,
                    hourWidth: hourWidth,
                    totalWidth: totalWidth
                )
            }
        }
    }
}
