import CoreGraphics
import UnnamedManagerKit

/// A pinned window and what it's pinned to (spec v25).
struct Pin {
    let window: WindowRef
    var parts: PinParts
}

extension WindowCommand {
    /// The commands that move or resize the focused window, which a pin in
    /// place stops (spec v25). Minimize isn't one.
    var movesWindow: Bool {
        switch self {
        case .fill, .place, .resize, .move, .swap: true
        case .minimize, .focus, .arrange, .tidy, .undoLayout, .pin: false
        }
    }
}

extension WindowControl {
    /// What a window is pinned to; none for a window that isn't.
    func pinParts(of window: WindowRef) -> PinParts {
        pins.first { $0.window == window }?.parts ?? []
    }

    /// Pin Window (spec v25): a window with every part `scope` names loses
    /// them, otherwise it gains them. A window keeps its place in the order
    /// it was first pinned, which the edge strip goes by.
    func togglePin(_ window: WindowRef, _ scope: PinScope) {
        dropClosedPins()
        let parts = pinParts(of: window).toggled(scope)
        if let index = pins.firstIndex(where: { $0.window == window }) {
            if parts.isEmpty { pins.remove(at: index) } else { pins[index].parts = parts }
        } else if !parts.isEmpty {
            pins.append(Pin(window: window, parts: parts))
        }
    }

    /// Fails, with the alert sound, for a window pinned to `part` (spec v25).
    func checkNotPinned(_ window: WindowRef, _ part: PinParts) throws(PlanError) {
        guard pinParts(of: window).contains(part) else { return }
        throw PlanError(part == .space ? "This window is pinned to its Space. Pin Window again to unpin it."
                                       : "This window is pinned in place. Pin Window again to unpin it.", alerts: true)
    }

    /// The windows pinned in place, in the order they were pinned.
    func pinnedInPlace() -> [WindowRef] {
        dropClosedPins()
        return pins.filter { $0.parts.contains(.position) }.map(\.window)
    }

    /// The window server's ids of the pinned windows, for their borders.
    func pinnedWindowIDs() -> [CGWindowID] {
        guard let system = system as? AXWindowSystem else { return [] }
        dropClosedPins()
        return pins.compactMap { system.windowID(of: $0.window) }
    }

    /// A pin lasts as long as its window.
    func dropClosedPins() {
        pins.removeAll { system.frame(of: $0.window) == nil }
    }

    /// The area Tidy Windows and Arrange Windows lay out on a display, with
    /// the strips of windows pinned in place left out (spec v25), and the
    /// steps and smallest cell that cover what's left.
    func layoutArea(on screen: WindowGeometry.Screen) -> (screen: WindowGeometry.Screen, steps: WindowSteps, minCell: WindowSteps) {
        let settings = settings()
        let steps = settings.steps(for: screen.frame.size), minCell = settings.minCell(for: screen.frame.size)
        let screens = system.screens()
        let frames = pinnedInPlace().compactMap { system.frame(of: $0) }
            .filter { WindowGeometry.screen(for: $0, among: screens) == screen }
        let strip = EdgeStrip.area(usable: screen.usable, steps: steps, pinned: frames)
        guard strip.area != screen.usable else { return (screen, steps, minCell) }
        // The strips end on step lines, so what's left is a whole number of steps.
        let left = WindowSteps(across: max(1, Int((strip.area.width / (screen.usable.width / CGFloat(steps.across))).rounded())),
                               down: max(1, Int((strip.area.height / (screen.usable.height / CGFloat(steps.down))).rounded())))
        return (WindowGeometry.Screen(frame: screen.frame, usable: strip.area), left,
                WindowSteps(across: min(minCell.across, left.across), down: min(minCell.down, left.down)))
    }
}
