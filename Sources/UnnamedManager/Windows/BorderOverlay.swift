import AppKit
import UnnamedManagerKit

/// Borders and dimming (spec v25): a ring around the focused window and
/// each pinned one, and a faint dark layer behind the focused window. Each
/// is a window of this app's own, kept directly below the window it goes
/// with, so a corner radius that doesn't match only thickens the corners,
/// or directly above it (spec v26), over the window's shadow. Either way,
/// windows in front cover the ring too. It follows windows through the
/// window server's list, which needs no permission, and does nothing while
/// borders and dimming are both off.
final class BorderOverlay {
    private let settings: () -> Config.Windows
    private let pinned: () -> [CGWindowID]
    private var timer: Timer?
    private var tokens: [any NSObjectProtocol] = []
    private let focusRing = RingPanel()
    private var pinRings: [RingPanel] = []
    private var dimmers: [DimPanel] = []
    private var lastFrames: [CGWindowID: CGRect] = [:]
    private var movedAt: [CGWindowID: Date] = [:]
    private var bundleIds: [pid_t: String] = [:]

    /// How often windows are checked, and how long one must keep still
    /// before its ring shows again.
    private static let rate: TimeInterval = 0.1
    private static let settle: TimeInterval = 0.15

    init(settings: @escaping () -> Config.Windows, pinned: @escaping () -> [CGWindowID]) {
        self.settings = settings
        self.pinned = pinned
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.activeSpaceDidChangeNotification] {
            tokens.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.update() }
            })
        }
        tokens.append(NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                                             object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.dimmers.forEach { $0.orderOut(nil) }; self?.dimmers = [] }
        })
        let timer = Timer(timeInterval: Self.rate, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.update() } }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    isolated deinit {
        timer?.invalidate()
        tokens.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0); NotificationCenter.default.removeObserver($0) }
    }

    /// One window in the window server's list, front to back.
    struct Listed {
        let id: CGWindowID
        let pid: pid_t
        let layer: Int
        let frame: CGRect
    }

    private func update() {
        let settings = settings(), border = settings.border
        guard border.isOn || settings.dim > 0 else { hideAll(); return }
        let list = Self.windowList()
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        // This app's own windows, like Settings, get a ring too; only the rings and dimming don't.
        let overlay = Set(([focusRing] + pinRings + dimmers).map(\.windowNumber))
        let focused = list.first {
            $0.pid == front && $0.layer == 0 && !overlay.contains(Int($0.id)) && $0.frame.width > 40 && $0.frame.height > 40
        }
        let pinnedIDs = pinned()

        var below = focused.map { Int($0.id) }
        // The dimming goes below a ring that's below its window; a ring above
        // its window leaves the dimming right below the window.
        let ringsBelow = !border.isAbove
        // The focused window's ring, unless it's pinned: a pinned window keeps its own color.
        if border.isOn, let focused, !pinnedIDs.contains(focused.id), shows(focused, settings: settings) {
            focusRing.color = color(border.focused) ?? .controlAccentColor
            if show(focusRing, around: focused, border: border, list: list), ringsBelow { below = focusRing.windowNumber }
        } else {
            focusRing.orderOut(nil)
        }
        // A ring for each pinned window on screen.
        let pins = border.isOn ? pinnedIDs.compactMap { id in list.first { $0.id == id } }.filter { shows($0, settings: settings) } : []
        while pinRings.count < pins.count { pinRings.append(RingPanel()) }
        for (index, ring) in pinRings.enumerated() {
            guard index < pins.count else { ring.orderOut(nil); continue }
            ring.color = color(border.pinned) ?? color(Config.Windows.Border.standardPinned)!
            if show(ring, around: pins[index], border: border, list: list), ringsBelow, pins[index].id == focused?.id {
                below = ring.windowNumber
            }
        }
        // The dimming goes right below the focused window and its ring.
        if settings.dim > 0, let below {
            if dimmers.isEmpty { dimmers = NSScreen.screens.map(DimPanel.init) }
            var previous = below
            for dimmer in dimmers {
                dimmer.amount = settings.dim
                order(dimmer, next: previous, above: false, list: list)
                previous = dimmer.windowNumber
            }
        } else {
            dimmers.forEach { $0.orderOut(nil) }
        }
        lastFrames = Dictionary(list.map { ($0.id, $0.frame) }, uniquingKeysWith: { first, _ in first })
    }

    private func hideAll() {
        focusRing.orderOut(nil)
        pinRings.forEach { $0.orderOut(nil) }
        dimmers.forEach { $0.orderOut(nil) }
        lastFrames = [:]
    }

    /// No ring for an app with `"border": false`, or a window in full screen.
    private func shows(_ window: Listed, settings: Config.Windows) -> Bool {
        if NSScreen.screens.contains(where: { Self.appKitFrame(window.frame) == $0.frame }) { return false }
        if bundleIds[window.pid] == nil {
            bundleIds[window.pid] = NSRunningApplication(processIdentifier: window.pid)?.bundleIdentifier ?? ""
        }
        return settings.showsBorder(for: bundleIds[window.pid])
    }

    /// Shows a ring around a window once it keeps still, directly below or
    /// above it, as `place` says.
    /// Returns whether the ring shows.
    private func show(_ ring: RingPanel, around window: Listed, border: Config.Windows.Border, list: [Listed]) -> Bool {
        if let last = lastFrames[window.id], last != window.frame {
            movedAt[window.id] = Date()
            ring.orderOut(nil)
            return false
        }
        if let moved = movedAt[window.id], Date().timeIntervalSince(moved) < Self.settle { return false }
        movedAt[window.id] = nil
        ring.place(around: Self.appKitFrame(window.frame), width: border.width, radius: border.radius)
        order(ring, next: Int(window.id), above: border.isAbove, list: list)
        return true
    }

    /// Puts a window of ours directly below or above window `id`, when it
    /// isn't already. The list runs front to back.
    private func order(_ panel: NSPanel, next id: Int, above: Bool, list: [Listed]) {
        if panel.isVisible, let at = list.firstIndex(where: { Int($0.id) == id }) {
            let neighbor = above ? at - 1 : at + 1
            if list.indices.contains(neighbor), Int(list[neighbor].id) == panel.windowNumber { return }
        }
        panel.order(above ? .above : .below, relativeTo: id)
    }

    private func color(_ hex: String?) -> NSColor? {
        guard let hex, let parts = Config.Windows.Border.components(hex) else { return nil }
        return NSColor(srgbRed: parts[0], green: parts[1], blue: parts[2], alpha: parts[3])
    }

    static func windowList() -> [Listed] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return list.compactMap { info in
            guard let id = info[kCGWindowNumber as String] as? CGWindowID,
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t,
                  let layer = info[kCGWindowLayer as String] as? Int,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds) else { return nil }
            return Listed(id: id, pid: pid, layer: layer, frame: frame)
        }
    }

    /// Window server frames start at the top left of the main display; AppKit's at the bottom left.
    static func appKitFrame(_ frame: CGRect) -> CGRect {
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        return CGRect(x: frame.minX, y: top - frame.maxY, width: frame.width, height: frame.height)
    }
}

/// A borderless window of ours that's never key, takes no clicks, shows on
/// every Space, and stays out of Mission Control and the window switchers.
private class OverlayPanel: NSPanel {
    init(frame: CGRect) {
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        level = .normal
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle, .fullScreenNone]
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// A ring around a window, sticking out `width` past its edges and
/// stopping at them.
private final class RingPanel: OverlayPanel {
    private let ring = RingView()

    init() {
        super.init(frame: .zero)
        contentView = ring
    }

    var color: NSColor {
        get { ring.color }
        set { if ring.color != newValue { ring.color = newValue; ring.needsDisplay = true } }
    }

    func place(around frame: CGRect, width: Double, radius: Double) {
        if ring.width != width || ring.radius != radius {
            ring.width = width
            ring.radius = radius
            ring.needsDisplay = true
        }
        let outer = frame.insetBy(dx: -width, dy: -width)
        if self.frame != outer { setFrame(outer, display: true) }
    }
}

private final class RingView: NSView {
    var color: NSColor = .controlAccentColor
    var width: CGFloat = 0
    var radius: CGFloat = 0

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds, xRadius: radius + width, yRadius: radius + width)
        path.append(NSBezierPath(roundedRect: bounds.insetBy(dx: width, dy: width), xRadius: radius, yRadius: radius))
        path.windingRule = .evenOdd
        color.setFill()
        path.fill()
    }
}

/// A faint dark layer over a whole display.
private final class DimPanel: OverlayPanel {
    init(screen: NSScreen) {
        super.init(frame: screen.frame)
        setFrame(screen.frame, display: false)
    }

    var amount: Double = 0 {
        didSet { if amount != oldValue { backgroundColor = NSColor.black.withAlphaComponent(amount) } }
    }
}
