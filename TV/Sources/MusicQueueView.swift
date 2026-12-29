import SwiftUI

struct MusicQueueView: View {
    @State private var store = MusicQueueStore()
    @State private var needsInitialFocus = true
    @State private var isClosing = false
    @State private var scrollRequest: MusicQueueScrollRequest?
    @State private var scrollGeneration: UInt64 = 0
    @FocusState private var focus: MusicQueueFocus?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.isShellPlaceActive) private var isActive
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            EnglobedDesign.background
                .ignoresSafeArea()
            OptionsPanel(title: L("Queue"), onDismiss: close) {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: EnglobedDesign.space24) {
                            ListRow(
                                title: L("Back"),
                                systemImage: "chevron.backward",
                                action: close
                            )
                            .focused($focus, equals: .back)

                            switch store.phase {
                            case .loading:
                                MusicLoadingNotice(title: L("Loading Music…"), showsProgress: true)
                            case .failed:
                                MusicQueueErrorView(
                                    message: L("Unable to load the queue."),
                                    focus: $focus,
                                    retry: {
                                        Task { await store.load() }
                                    }
                                )
                            case .empty:
                                EnglobedMessageStateView(
                                    kind: .empty,
                                    message: L("No tracks to show.")
                                )
                            case .loaded(let queue):
                                MusicQueueContentView(
                                    queue: queue,
                                    store: store,
                                    focus: $focus,
                                    focusApplied: requestScroll
                                )
                            }
                        }
                        .padding(.vertical, EnglobedDesign.space8)
                    }
                    .scrollClipDisabled()
                    .task(id: isActive) {
                        guard isActive else { return }
                        await store.load()
                        guard !Task.isCancelled, isActive else { return }
                        restoreFocus()
                    }
                    .task(id: scrollRequest) {
                        guard let scrollRequest, let rowID = scrollRequest.focus.rowID else { return }
                        scrollTo(rowID, proxy: proxy)
                    }
                    .onChange(of: store.phase) { _, _ in
                        restoreFocus()
                    }
                }
            }
        }
        .foregroundStyle(EnglobedDesign.primaryText)
        .navigationTitle(L("Queue"))
        .onDisappear {
            store.cancelMutations()
            if isClosing {
                isClosing = false
                MusicQueueNavigation.postDidClose()
            }
        }
    }

    private func close() {
        isClosing = true
        dismiss()
    }

    private func requestScroll(_ focus: MusicQueueFocus) {
        scrollGeneration &+= 1
        scrollRequest = MusicQueueScrollRequest(focus: focus, generation: scrollGeneration)
    }

    private func scrollTo(_ rowID: String, proxy: ScrollViewProxy) {
        guard reduceMotion else {
            proxy.scrollTo(rowID, anchor: .center)
            return
        }
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            proxy.scrollTo(rowID, anchor: .center)
        }
    }

    private func restoreFocus() {
        if needsInitialFocus {
            switch store.phase {
            case .loading:
                if focus == nil {
                    focus = .back
                }
            case .failed:
                focus = .retry
                needsInitialFocus = false
            case .empty:
                focus = .back
                needsInitialFocus = false
            case .loaded(let queue):
                focus = MusicQueueFocus.first(in: queue) ?? .back
                needsInitialFocus = false
            }
            return
        }
        switch store.phase {
        case .loading:
            if focus == .retry {
                focus = .back
            }
        case .failed:
            focus = .retry
        case .empty:
            focus = .back
        case .loaded:
            break
        }
    }
}
