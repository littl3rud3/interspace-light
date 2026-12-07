import AppKit
import CDockSwipe
import os

private let log = Logger(subsystem: "com.cnrad.interspace", category: "spaces")

/// Switches spaces with the speed of the fingers, and no animation or screen capture.
///
/// The Dock still does every switch. An event tap takes the system's swipe before macOS starts its own
/// transition; this posts a synthetic swipe that the Dock finishes in about one frame. One swipe can pass
/// several spaces, and a press of the keyboard shortcut switches at once.
final class TransitionController {
    /// Set to false to make every gesture callback do nothing.
    var isEnabled = false {
        didSet {
            if !isEnabled, oldValue { abort() }
        }
    }

    private let recognizer = SwipeRecognizer()

    private var layout: SpaceLayout?
    private var baseIndex = 0
    private var dockIndex = 0
    private var dockPostTime: CFTimeInterval = 0

    private var instantSwipeActive = false
    private var instantSwipeFired = false
    /// The space the swipe started on, the direction of its first movement (+1 or -1),
    /// and the number of spaces it has gone since, with a sign.
    private var instantOrigin = 0
    private var instantDirection = 0
    private var instantSteps = 0
    /// Keeps the Dock going to the space the swipe asked for, one step at a time, also after the fingers lift.
    private var instantPump: Timer?

    /// The Dock reports intermediate state for a moment after a synthetic swipe, so our own count is the
    /// truth during that time. A swipe past the last space can wedge the Dock.
    private var lastSwitch: (displayUUID: String, spaceIDs: [UInt64], index: Int, time: CFTimeInterval)?

    init() {
        recognizer.onBegin = { [weak self] in self?.begin() }
        recognizer.onChange = { [weak self] dx in self?.change(dx) }
        recognizer.onEnd = { [weak self] _, _ in self?.end() }
    }

    func handle(_ frame: TouchFrame) {
        guard isEnabled else { return }
        recognizer.handle(frame)
    }

    func displaysChanged() {
        layout = nil
    }

    // MARK: - Gesture

    private func begin() {
        if instantPump == nil {
            layout = currentLayout()
            setBase(layout?.currentIndex ?? 0)
        }
        // If the Dock is still on its way from the swipe before, this one goes on from where that one ends.
        instantOrigin = baseIndex
        instantDirection = 0
        instantSteps = 0
        instantSwipeActive = layout != nil
        instantSwipeFired = false
    }

    private func change(_ dx: CGFloat) {
        instantChange(Self.progress(forFingerTravel: dx))
    }

    private func end() {
        guard instantSwipeActive else { return }
        instantSwipeActive = false
        finishInstantIfDone()
    }

    // MARK: - Keyboard

    /// A press of the shortcut for the space to the left (-1) or to the right (+1).
    func keyboardStep(_ direction: Int) {
        guard isEnabled, direction != 0, instantPump == nil,
              let layout = currentLayout()
        else { return }
        self.layout = layout
        setBase(layout.currentIndex)
        _ = postSwitch(direction)
        self.layout = nil
    }

    /// How far the fingers must come back past a step before that step is undone, in spaces.
    /// Without it, fingers that rest on the line between two steps would switch back and forth.
    private static let instantBackMargin: CGFloat = 0.15

    /// `travel` is how far the fingers have moved since the swipe started, in spaces, with the swipe
    /// sensitivity in it. The first movement switches one space at once. After that, each further whole
    /// space of travel switches one more, as a scroll does, and travel back undoes them.
    /// At normal sensitivity a full trackpad width is under one space, so one swipe is one space.
    private func instantChange(_ travel: CGFloat) {
        guard let layout else { return }
        if !instantSwipeFired {
            guard travel != 0 else { return }
            instantSwipeFired = true
            instantDirection = travel > 0 ? 1 : -1
        }
        // In the direction of the first movement. The first step is there at no travel at all.
        let forward = travel * CGFloat(instantDirection) + 1
        var steps = instantSteps * instantDirection
        while forward >= CGFloat(steps + 1) { steps += 1 }
        while forward < CGFloat(steps) - Self.instantBackMargin { steps -= 1 }

        let wanted = min(max(instantOrigin + steps * instantDirection, 0), layout.spaceIDs.count - 1)
        // At the first or the last space the count stops too, so the way back starts at once.
        instantSteps = wanted - instantOrigin
        guard wanted != baseIndex else { return }
        baseIndex = wanted
        pumpDock()
        if instantPump == nil, dockIndex != baseIndex {
            // The Dock takes one step at a time. This sends the next one when the step before is done.
            let timer = Timer(timeInterval: 1.0 / 120, repeats: true) { [weak self] _ in
                guard let self else { return }
                self.pumpDock()
                self.finishInstantIfDone()
            }
            RunLoop.main.add(timer, forMode: .common)
            instantPump = timer
        }
    }

    /// Ends the swipe when the fingers are up and the Dock is where the swipe asked.
    private func finishInstantIfDone() {
        guard !instantSwipeActive, dockIndex == baseIndex || layout == nil else { return }
        instantPump?.invalidate()
        instantPump = nil
        layout = nil
    }

    /// Sends the Dock one space closer to `baseIndex`, when it has finished the step before.
    private func pumpDock() {
        guard layout != nil, dockIndex != baseIndex else { return }
        let now = CACurrentMediaTime()
        if dockPostTime > 0, !dockIsOn(dockIndex) {
            guard now - dockPostTime > 1.0 else { return }
            log.error("the Dock did not reach index \(self.dockIndex)")
            if let live = currentLayout() { setBase(live.currentIndex) }
            return
        }
        if !postSwitch(baseIndex > dockIndex ? 1 : -1) {
            if let live = currentLayout() { setBase(live.currentIndex) }
        }
    }

    /// Makes the Dock switch one space now, from the space it was last sent to, with no animation of its own.
    private func postSwitch(_ target: Int) -> Bool {
        guard let layout, layout.spaceIDs.indices.contains(dockIndex + target) else { return false }
        // A swipe past the last space can wedge the Dock. If a desktop was added or removed since this
        // gesture read the list, our index is not safe: do not switch.
        guard let live = Spaces.layout(for: layout.screen), live.spaceIDs == layout.spaceIDs else {
            log.notice("the list of spaces changed during a gesture, no switch")
            return false
        }
        guard ds_post_switch(target > 0 ? DSDirectionRight : DSDirectionLeft) else { return false }
        dockIndex += target
        dockPostTime = CACurrentMediaTime()
        lastSwitch = (layout.displayUUID, layout.spaceIDs, dockIndex, dockPostTime)
        return true
    }

    private func setBase(_ index: Int) {
        baseIndex = index
        dockIndex = index
        dockPostTime = 0
    }

    private func currentLayout() -> SpaceLayout? {
        guard let screen = NSScreen.underCursor, var layout = Spaces.layout(for: screen) else { return nil }
        if let lastSwitch,
           lastSwitch.displayUUID == layout.displayUUID,
           lastSwitch.spaceIDs == layout.spaceIDs,
           CACurrentMediaTime() - lastSwitch.time < 1.0,
           layout.spaceIDs.indices.contains(lastSwitch.index) {
            layout.currentIndex = lastSwitch.index
        }
        return layout
    }

    /// True when the Dock shows the space at `index`. Also true when that cannot be known.
    private func dockIsOn(_ index: Int) -> Bool {
        guard let layout, layout.spaceIDs.indices.contains(index),
              let live = Spaces.layout(for: layout.screen)
        else { return true }
        return live.spaceIDs.indices.contains(live.currentIndex)
            && live.spaceIDs[live.currentIndex] == layout.spaceIDs[index]
    }

    /// Content follows the fingers: with natural scrolling, fingers that move left bring in the space on the right.
    private static func progress(forFingerTravel dx: CGFloat) -> CGFloat {
        let natural = (UserDefaults.standard.object(forKey: "com.apple.swipescrolldirection") as? Bool) ?? true
        return (natural ? -dx : dx) * Config.travelPerTrackpadWidth * CGFloat(AppSettings.shared.sensitivity)
    }

    /// Stops everything now, for example when the app is disabled in the middle of a swipe.
    private func abort() {
        instantSwipeActive = false
        instantPump?.invalidate()
        instantPump = nil
        recognizer.reset()
        layout = nil
    }
}
