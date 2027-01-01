import SwiftUI
import YouTubeKit
import YouTubeMusicKit

struct MusicQueueContentView: View {
    let queue: YouTubeMusicQueueSnapshot
    let store: MusicQueueStore
    let focus: FocusState<MusicQueueFocus?>.Binding
    let focusApplied: (MusicQueueFocus) -> Void

    @Environment(\.playMusicQueue) private var playMusicQueue

    var body: some View {
        VStack(alignment: .leading, spacing: EnglobedDesign.space40) {
            if store.actionFailed {
                MusicQueueErrorView(
                    message: L("Unable to update the queue."),
                    focus: focus,
                    retry: retryLastMutation
                )
            }

            if let current = queue.current {
                MusicQueueSectionView(
                    title: L("Current track"),
                    section: .current,
                    songs: [current],
                    focus: focus,
                    onReplay: replay,
                    onRemove: { remove($0, section: .current) },
                    clearTitle: L("Clear queue"),
                    clearMessage: L("This removes the current track and up next titles. History is kept."),
                    clearFocus: .clearQueue,
                    onClear: clearQueue
                )
            }

            if !queue.upNext.isEmpty {
                MusicQueueSectionView(
                    title: L("Up next"),
                    section: .upNext,
                    songs: queue.upNext,
                    focus: focus,
                    onReplay: replay,
                    onRemove: { remove($0, section: .upNext) },
                    onMove: move,
                    clearTitle: queue.current == nil ? L("Clear queue") : nil,
                    clearMessage: L("This removes the current track and up next titles. History is kept."),
                    clearFocus: .clearQueue,
                    onClear: clearQueue
                )
            }

            if !queue.history.isEmpty {
                MusicQueueSectionView(
                    title: L("History"),
                    section: .history,
                    songs: queue.history,
                    focus: focus,
                    onReplay: replay,
                    onRemove: { remove($0, section: .history) },
                    clearTitle: L("Clear history"),
                    clearMessage: L("This clears only the queue history on this Apple TV."),
                    clearFocus: .clearHistory,
                    onClear: clearHistory
                )
            }
        }
    }

    private func move(_ song: MusicSong, offset: Int) {
        let queueEntryID = song.queueEntryID
        guard let index = queue.upNext.firstIndex(where: { $0.queueEntryID == queueEntryID }) else { return }
        let destination = index + offset
        guard queue.upNext.indices.contains(destination) else { return }
        let count = queue.upNext.count
        store.move(queueEntryID, offset: offset) { success, _ in
            let nextFocus: MusicQueueFocus
            if !success {
                nextFocus = offset < 0
                    ? .moveUp(queueEntryID: queueEntryID)
                    : .moveDown(queueEntryID: queueEntryID)
            } else if offset < 0, destination == 0 {
                nextFocus = .moveDown(queueEntryID: queueEntryID)
            } else if offset > 0, destination == count - 1 {
                nextFocus = .moveUp(queueEntryID: queueEntryID)
            } else {
                nextFocus = offset < 0
                    ? .moveUp(queueEntryID: queueEntryID)
                    : .moveDown(queueEntryID: queueEntryID)
            }
            applyFocus(nextFocus)
        }
    }

    private func remove(_ song: MusicSong, section: MusicQueueSection) {
        let queueEntryID = song.queueEntryID
        let nextID: String? = section == .upNext
            ? YouTubeMusicQueueEditor.focusID(afterRemovingUpNext: queueEntryID, in: queue)
            : nil
        store.remove(queueEntryID, section: section) { success, updated in
            let nextFocus: MusicQueueFocus
            if !success {
                nextFocus = .remove(section: section, queueEntryID: queueEntryID)
            } else if let nextID {
                nextFocus = .replay(section: .upNext, queueEntryID: nextID)
            } else {
                nextFocus = MusicQueueFocus.first(in: updated) ?? .back
            }
            applyFocus(nextFocus)
        }
    }

    private func clearQueue() {
        store.clearQueue { success, updated in
            let nextFocus = success
                ? (MusicQueueFocus.first(in: updated) ?? .back)
                : .clearQueue
            applyFocus(nextFocus)
        }
    }

    private func clearHistory() {
        store.clearHistory { success, updated in
            let nextFocus = success
                ? (MusicQueueFocus.first(in: updated) ?? .back)
                : .clearHistory
            applyFocus(nextFocus)
        }
    }

    private func retryLastMutation() {
        store.retryLastMutation { success, updated in
            let nextFocus = success
                ? (MusicQueueFocus.first(in: updated) ?? .back)
                : .retry
            applyFocus(nextFocus)
        }
    }

    private func replay(_ song: MusicSong) {
        guard let updated = store.replay(for: song.queueEntryID), let current = updated.current else {
            return
        }
        playMusicQueue(MusicQueuePlayback(
            current: MusicItemBridge.item(for: current),
            upNext: MusicItemBridge.items(for: updated.upNext),
            history: MusicItemBridge.items(for: updated.history),
            originalQueueIDs: updated.originalQueueIDs
        ))
    }

    private func applyFocus(_ newValue: MusicQueueFocus) {
        focus.wrappedValue = newValue
        focusApplied(newValue)
    }
}
