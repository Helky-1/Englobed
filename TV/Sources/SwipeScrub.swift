import SwiftUI
import UIKit

/// Follows a finger sliding across the remote's touch surface, which SwiftUI only reports as
/// separate moves. A pan recognizer on the window watches those touches alongside the focus
/// engine's own. `begin` returns whether to take this swipe; `change` gets how far it has gone
/// across, as a share of the surface's width (negative to the left).
struct SwipeScrub: UIViewRepresentable {
    var generation: () -> UInt64
    var gestureID: () -> UInt64
    var begin: (_ generation: UInt64, _ gestureID: UInt64) -> Bool
    var change: (_ share: Double, _ generation: UInt64, _ gestureID: UInt64) -> Void
    var end: (_ generation: UInt64, _ gestureID: UInt64) -> Void
    var cancel: (_ generation: UInt64, _ gestureID: UInt64) -> Void
    var onDetach: (_ generation: UInt64, _ gestureID: UInt64) -> Void

    func makeUIView(context: Context) -> Catcher {
        let view = Catcher()
        view.generation = generation
        view.gestureID = gestureID
        view.onDetach = onDetach
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: Catcher, context: Context) {
        view.generation = generation
        view.gestureID = gestureID
        view.begin = begin
        view.change = change
        view.end = end
        view.cancel = cancel
        view.onDetach = onDetach
    }

    static func dismantleUIView(_ view: Catcher, coordinator: ()) {
        view.detach()
    }

    final class Catcher: UIView, UIGestureRecognizerDelegate {
        var generation: () -> UInt64 = { 0 }
        var gestureID: () -> UInt64 = { 0 }
        var begin: (UInt64, UInt64) -> Bool = { _, _ in false }
        var change: (Double, UInt64, UInt64) -> Void = { _, _, _ in }
        var end: (UInt64, UInt64) -> Void = { _, _ in }
        var cancel: (UInt64, UInt64) -> Void = { _, _ in }
        var onDetach: (UInt64, UInt64) -> Void = { _, _ in }
        private var pan: UIPanGestureRecognizer?
        private var taken = false
        private var valid = false
        private var activeGeneration: UInt64?
        private var activeGestureID: UInt64?
        private var activeChange: ((Double, UInt64, UInt64) -> Void)?
        private var activeEnd: ((UInt64, UInt64) -> Void)?
        private var activeCancel: ((UInt64, UInt64) -> Void)?
        private var activeDetach: ((UInt64, UInt64) -> Void)?

        override func willMove(toWindow newWindow: UIWindow?) {
            super.willMove(toWindow: newWindow)
            detach()
            guard let newWindow else { return }
            let pan = UIPanGestureRecognizer(target: self, action: #selector(panned(_:)))
            pan.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.indirect.rawValue)]
            pan.allowedPressTypes = []
            pan.cancelsTouchesInView = false
            pan.delegate = self
            newWindow.addGestureRecognizer(pan)
            self.pan = pan
            valid = true
        }

        func detach() {
            valid = false
            detachActiveGesture()
            guard let pan else { return }
            pan.view?.removeGestureRecognizer(pan)
            self.pan = nil
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

        private func clearActiveGesture() {
            taken = false
            activeGeneration = nil
            activeGestureID = nil
            activeChange = nil
            activeEnd = nil
            activeCancel = nil
            activeDetach = nil
        }

        private func cancelActiveGesture() {
            let wasTaken = taken
            let generation = activeGeneration
            let gestureID = activeGestureID
            let cancel = activeCancel
            clearActiveGesture()
            if wasTaken, let generation, let gestureID, let cancel { cancel(generation, gestureID) }
        }

        private func detachActiveGesture() {
            let wasTaken = taken
            let generation = activeGeneration
            let gestureID = activeGestureID
            let detach = activeDetach
            clearActiveGesture()
            if wasTaken, let generation, let gestureID, let detach { detach(generation, gestureID) }
        }

        @objc private func panned(_ pan: UIPanGestureRecognizer) {
            guard valid, pan === self.pan else { return }
            switch pan.state {
            case .began:
                let capturedGeneration = generation()
                let capturedGestureID = gestureID()
                let capturedBegin = begin
                activeGeneration = capturedGeneration
                activeGestureID = capturedGestureID
                activeChange = change
                activeEnd = end
                activeCancel = cancel
                activeDetach = onDetach
                taken = capturedBegin(capturedGeneration, capturedGestureID)
                if !taken { clearActiveGesture() }
            case .changed:
                guard taken, let generation = activeGeneration, let gestureID = activeGestureID,
                      let change = activeChange, let window = pan.view else { return }
                let width = max(window.bounds.width, 1)
                change(Double(pan.translation(in: window).x / width), generation, gestureID)
            case .ended:
                let wasTaken = taken
                let generation = activeGeneration
                let gestureID = activeGestureID
                let end = activeEnd
                clearActiveGesture()
                if wasTaken, let generation, let gestureID, let end { end(generation, gestureID) }
            case .cancelled, .failed:
                cancelActiveGesture()
            default:
                break
            }
        }
    }
}
