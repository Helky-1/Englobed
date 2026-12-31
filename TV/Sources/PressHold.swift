import SwiftUI
import UIKit

/// Tells when the remote's left or right is held down, and when it's let go, which SwiftUI's move
/// commands can't: they report a press once. A recognizer on the window watches the raw presses
/// that reach whatever has focus. It never claims them, so SwiftUI still sees every click, and it
/// runs alongside SwiftUI's own recognizers rather than waiting on them. `begin` returns whether
/// to take this hold.
struct PressHold: UIViewRepresentable {
    typealias Callbacks = (
        generation: () -> UInt64,
        gestureID: () -> UInt64,
        begin: (Int, UInt64, UInt64) -> Bool,
        end: (UInt64, UInt64) -> Void,
        cancel: (UInt64, UInt64) -> Void,
        detach: (UInt64, UInt64) -> Void
    )

    /// The buttons it watches: left and right report -1 and 1, Select 0.
    var presses: [UIPress.PressType] = [.leftArrow, .rightArrow]
    var generation: () -> UInt64
    var gestureID: () -> UInt64
    var begin: (_ direction: Int, _ generation: UInt64, _ gestureID: UInt64) -> Bool
    var end: (_ generation: UInt64, _ gestureID: UInt64) -> Void
    var cancel: (_ generation: UInt64, _ gestureID: UInt64) -> Void
    var onDetach: (_ generation: UInt64, _ gestureID: UInt64) -> Void

    func makeUIView(context: Context) -> Catcher {
        let view = Catcher()
        view.presses = presses
        view.generation = generation
        view.gestureID = gestureID
        view.onDetach = onDetach
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: Catcher, context: Context) {
        view.update(
            generation: generation, gestureID: gestureID,
            begin: begin, end: end, cancel: cancel, onDetach: onDetach
        )
    }

    static func dismantleUIView(_ view: Catcher, coordinator: ()) {
        view.detach()
    }

    final class Catcher: UIView, UIGestureRecognizerDelegate {
        var generation: () -> UInt64 = { 0 }
        var gestureID: () -> UInt64 = { 0 }
        var begin: (Int, UInt64, UInt64) -> Bool = { _, _, _ in false }
        var end: (UInt64, UInt64) -> Void = { _, _ in }
        var cancel: (UInt64, UInt64) -> Void = { _, _ in }
        var onDetach: (UInt64, UInt64) -> Void = { _, _ in }
        var presses: [UIPress.PressType] = [.leftArrow, .rightArrow]
        private var watcher: Watcher?

        func update(
            generation: @escaping () -> UInt64,
            gestureID: @escaping () -> UInt64,
            begin: @escaping (Int, UInt64, UInt64) -> Bool,
            end: @escaping (UInt64, UInt64) -> Void,
            cancel: @escaping (UInt64, UInt64) -> Void,
            onDetach: @escaping (UInt64, UInt64) -> Void
        ) {
            self.generation = generation
            self.gestureID = gestureID
            self.begin = begin
            self.end = end
            self.cancel = cancel
            self.onDetach = onDetach
        }

        func callbacks() -> PressHold.Callbacks {
            (generation, gestureID, begin, end, cancel, onDetach)
        }

        override func willMove(toWindow newWindow: UIWindow?) {
            super.willMove(toWindow: newWindow)
            detach()
            guard let newWindow else { return }
            let watcher = Watcher(presses: presses)
            watcher.delegate = self
            watcher.capture = { [weak self] in self?.callbacks() }
            newWindow.addGestureRecognizer(watcher)
            self.watcher = watcher
        }

        func detach() {
            guard let watcher else { return }
            watcher.invalidate()
            watcher.view?.removeGestureRecognizer(watcher)
            self.watcher = nil
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive press: UIPress) -> Bool {
            presses.contains(press.type)
        }
    }

    /// Stays possible the whole time, so it's never in anyone's way: it times a press itself
    /// and reports a hold past 0.45 s, then the press ending.
    final class Watcher: UIGestureRecognizer {
        var capture: () -> PressHold.Callbacks? = { nil }
        private var timer: Timer?
        private var holding = false
        private var direction = 0
        private var timerGeneration: UInt64 = 0
        private var pressGeneration: UInt64?
        private var pressGestureID: UInt64?
        private var pressEnded: ((UInt64, UInt64) -> Void)?
        private var pressCancelled: ((UInt64, UInt64) -> Void)?
        private var pressDetached: ((UInt64, UInt64) -> Void)?
        private var valid = true
        private var presses: [UIPress.PressType] = [.leftArrow, .rightArrow]

        override init(target: Any?, action: Selector?) {
            super.init(target: target, action: action)
            allowedPressTypes = presses.map { NSNumber(value: $0.rawValue) }
            allowedTouchTypes = []
            cancelsTouchesInView = false
            delaysTouchesBegan = false
            delaysTouchesEnded = false
        }

        convenience init(presses: [UIPress.PressType]) {
            self.init(target: nil, action: nil)
            self.presses = presses
            allowedPressTypes = presses.map { NSNumber(value: $0.rawValue) }
        }

        override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent) {
            guard valid, let press = presses.first(where: { self.presses.contains($0.type) }) else { return }
            stop()
            guard let callbacks = capture() else { return }
            let capturedGeneration = callbacks.generation()
            let capturedGestureID = callbacks.gestureID()
            let capturedBegin = callbacks.begin
            pressGeneration = capturedGeneration
            pressGestureID = capturedGestureID
            pressEnded = callbacks.end
            pressCancelled = callbacks.cancel
            pressDetached = callbacks.detach
            direction = press.type == .leftArrow ? -1 : press.type == .rightArrow ? 1 : 0
            timerGeneration &+= 1
            let currentTimerGeneration = timerGeneration
            timer = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: false) { [weak self] _ in
                guard let self, self.valid, currentTimerGeneration == self.timerGeneration else { return }
                self.holding = capturedBegin(self.direction, capturedGeneration, capturedGestureID)
            }
        }

        override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent) { finish() }

        override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent) {
            cancel()
            state = .failed
        }

        /// Failing at the end of each press lets UIKit reset it for the next.
        private func finish() {
            stop()
            state = .failed
        }

        /// Ends any hold, and the timer before one.
        func stop() {
            timerGeneration &+= 1
            timer?.invalidate()
            timer = nil
            let wasHolding = holding
            let generation = pressGeneration
            let gestureID = pressGestureID
            let ended = pressEnded
            clearPress()
            holding = false
            if wasHolding, let generation, let gestureID, let ended { ended(generation, gestureID) }
        }

        func cancel() {
            timerGeneration &+= 1
            let wasHolding = holding
            let generation = pressGeneration
            let gestureID = pressGestureID
            let cancelled = pressCancelled
            timer?.invalidate()
            timer = nil
            clearPress()
            holding = false
            if wasHolding, let generation, let gestureID, let cancelled { cancelled(generation, gestureID) }
        }

        func invalidate() {
            valid = false
            timerGeneration &+= 1
            let wasHolding = holding
            let generation = pressGeneration
            let gestureID = pressGestureID
            let detached = pressDetached
            timer?.invalidate()
            timer = nil
            clearPress()
            holding = false
            if wasHolding, let generation, let gestureID, let detached { detached(generation, gestureID) }
            capture = { nil }
        }

        private func clearPress() {
            pressGeneration = nil
            pressGestureID = nil
            pressEnded = nil
            pressCancelled = nil
            pressDetached = nil
        }

        override func reset() {
            super.reset()
            stop()
        }
    }
}

extension PressHold {
    init(
        presses: [UIPress.PressType] = [.leftArrow, .rightArrow],
        begin: @escaping (Int) -> Bool,
        end: @escaping () -> Void
    ) {
        self.presses = presses
        generation = { 0 }
        gestureID = { 0 }
        self.begin = { direction, _, _ in begin(direction) }
        self.end = { _, _ in end() }
        cancel = { _, _ in }
        onDetach = { _, _ in }
    }
}
