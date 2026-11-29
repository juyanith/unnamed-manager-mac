import CoreGraphics

/// What a window action does to the focused window of the app in front
/// (spec v2). The window families plan one, and the app carries it out.
public enum WindowCommand: ActionStep {
    case fill(toggle: Bool)
    case minimize
    case place(FractionFrame)
    case resize(ResizeAction.Change, anchor: WindowAnchor)
    case move(MoveAction)
    case focus(WindowTarget, scope: WindowScope = .all)
    case arrange(ArrangeAction)
    case tidy
    case undoLayout
    case pin(PinScope)
    case swap(WindowTarget, scope: WindowScope = .all)

    /// How Focus Window says there's nothing that way. A number says how many windows there are, so it has none here.
    public var failure: String? {
        if case let .focus(.window(direction), _) = self { direction.failure } else { nil }
    }

    /// The verb in "<App> has no window to fill."
    public var verb: String {
        switch self {
        case .fill: "fill"
        case .minimize: "minimize"
        case .place: "place"
        case .resize: "resize"
        case .move: "move"
        case .focus: "focus from"
        case .arrange: "arrange"
        case .tidy: "tidy"
        case .undoLayout: "undo"
        case .pin: "pin"
        case .swap: "swap"
        }
    }
}
