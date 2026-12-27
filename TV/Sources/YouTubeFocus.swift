import Foundation
import SwiftUI

struct YouTubeCardFocus {
    let id: String
    let binding: FocusState<String?>.Binding
}

enum YouTubeFocusCache {
    private static let lock = NSLock()
    private static var ids: [String: String] = [:]
    private static let limit = 100

    static func id(for key: String) -> String? {
        lock.lock()
        defer { lock.unlock() }
        return ids[key]
    }

    static func remember(_ id: String?, for key: String) {
        guard let id else { return }
        lock.lock()
        ids[key] = id
        if ids.count > limit, let first = ids.keys.first {
            ids.removeValue(forKey: first)
        }
        lock.unlock()
    }

    static func forget(for key: String) {
        lock.lock()
        ids.removeValue(forKey: key)
        lock.unlock()
    }

    static func reconciled(
        focusedID: String?,
        restoredID: String?,
        visibleIDs: [String]
    ) -> (focused: String?, restored: String?) {
        let restored = restoredID.flatMap { visibleIDs.contains($0) ? $0 : nil } ?? visibleIDs.first
        guard let focusedID else { return (nil, restored) }
        return (visibleIDs.contains(focusedID) ? focusedID : restored, restored)
    }

    static func removeAll() {
        lock.lock()
        ids.removeAll()
        lock.unlock()
    }
}

extension View {
    @ViewBuilder
    func youTubeFocus(_ focus: YouTubeCardFocus?) -> some View {
        if let focus {
            focused(focus.binding, equals: focus.id)
        } else {
            self
        }
    }

    @ViewBuilder
    func youTubeDefaultFocus(
        _ active: Bool,
        namespace: Namespace.ID?
    ) -> some View {
        if active, let namespace {
            prefersDefaultFocus(true, in: namespace)
        } else {
            self
        }
    }

    @ViewBuilder
    func youTubeRoadmapRailFocus(
        _ active: Bool,
        binding: FocusState<String?>.Binding,
        currentID: String?,
        restoredID: String?,
        cacheKey: String
    ) -> some View {
        if active {
            defaultFocus(binding, restoredID)
                .onChange(of: currentID) { _, newValue in
                    YouTubeFocusCache.remember(newValue, for: cacheKey)
                }
        } else {
            self
        }
    }
}
