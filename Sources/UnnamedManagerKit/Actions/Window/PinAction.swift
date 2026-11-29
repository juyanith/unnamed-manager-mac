import Foundation

/// What Pin Window pins (spec v25): the window's Space or desktop, its place, or both.
public enum PinScope: String, CaseIterable, Sendable {
    case space, position, both

    /// The parts this pins.
    public var parts: PinParts {
        switch self {
        case .space: .space
        case .position: .position
        case .both: [.space, .position]
        }
    }
}

/// The parts of a pin a window has (spec v25).
public struct PinParts: OptionSet, Sendable, Hashable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let space = PinParts(rawValue: 1)
    public static let position = PinParts(rawValue: 2)

    /// Pin Window's toggle: a window with every part `scope` names loses
    /// them; otherwise it gains them.
    public func toggled(_ scope: PinScope) -> PinParts {
        isSuperset(of: scope.parts) ? subtracting(scope.parts) : union(scope.parts)
    }
}

/// Pin Window (spec v25): pins the focused window to its Space, its
/// place, or both, so this app's actions don't move it, or unpins it.
public struct PinAction: ActionValue {
    public var pin: PinScope

    public init(pin: PinScope = .both) {
        self.pin = pin
    }

    public static let kinds = [ActionKind(type: "window.pin", displayName: "Pin Window", symbol: "pin")]

    public var type: String { "window.pin" }

    public static func blank(_ type: String) -> PinAction {
        PinAction()
    }

    public init(type: String, fields: ActionFields) throws {
        try fields.allow(["pin"])
        pin = try fields.choice("pin") ?? .both
    }

    /// `pin` is left out for the default, both.
    public func write(to fields: inout ActionFieldWriter) {
        if pin != .both { fields.string("pin", pin.rawValue) }
    }

    /// Built-in actions (spec v25): `window-pin`, and `window-pin-` and a value.
    public static func builtIn(_ type: String, value: String?) -> PinAction? {
        guard let value else { return PinAction() }
        return PinScope(rawValue: value).map(PinAction.init)
    }

    public static func builtInValues(_ type: String) -> [String?] {
        [nil] + PinScope.allCases.map(\.rawValue)
    }

    public static func schema(_ type: String) -> ActionSchema {
        ActionSchema(["pin": ["enum": PinScope.allCases.map(\.rawValue),
                              "description": "What to pin: the window's Space or desktop, its place, or both (default). Run again on a window with every part pinned, it unpins them."]])
    }

    public func plan(home: URL) throws(PlanError) -> ActionPlan {
        .custom(AnyActionStep(WindowCommand.pin(pin)))
    }
}
