import AppKit
import SwiftUI
import UnnamedManagerKit

/// A count of steps, from 1 to 96 (spec v24), laid out as PointsField.
struct StepsField: View {
    let title: String
    @Binding var value: Int

    var body: some View {
        let range = WindowSteps.range
        let clamped = Binding(get: { value }, set: { value = min(max($0, range.lowerBound), range.upperBound) })
        LabeledContent(title) {
            HStack(spacing: Space.sm) {
                TextField("Steps", value: clamped, format: .number)
                    .labelsHidden()
                    .multilineTextAlignment(.trailing)
                    .frame(width: Layout.keyColumnWidth / 2)
                    .accessibilityLabel("\(title), steps")
                Stepper("Steps", value: clamped, in: range)
                    .labelsHidden()
                Text("steps").foregroundStyle(.secondary)
            }
        }
    }
}

/// The Displays section of the Windows tab (S-101): one display's steps
/// and smallest cell, picked from the connected displays and the ones the
/// file already has settings for.
struct DisplaysSection: View {
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undo
    @State private var picked: String?

    /// A display to pick, by its key in `windows.displays`.
    struct Choice: Identifiable {
        let id: String
        let name: String
        let size: CGSize
    }

    private var windows: Config.Windows { model.editor.draft.config.windows }

    /// Connected displays first, as macOS orders them; two of the same size
    /// share one choice, since they share their settings. Then the displays
    /// the file has settings for that aren't connected.
    static func choices(screens: [NSScreen], saved: some Collection<String>) -> [Choice] {
        var choices: [Choice] = []
        for screen in screens {
            let key = Config.Windows.displayKey(for: screen.frame.size)
            if let at = choices.firstIndex(where: { $0.id == key }) {
                choices[at] = Choice(id: key, name: choices[at].name + ", " + screen.localizedName, size: choices[at].size)
            } else {
                choices.append(Choice(id: key, name: screen.localizedName, size: screen.frame.size))
            }
        }
        for key in saved.sorted() where !choices.contains(where: { $0.id == key }) {
            if let size = Config.Windows.size(ofDisplayKey: key) {
                choices.append(Choice(id: key, name: "Not Connected", size: size))
            }
        }
        return choices
    }

    var body: some View {
        let choices = Self.choices(screens: NSScreen.screens, saved: windows.displays.keys)
        let choice = choices.first { $0.id == picked } ?? choices.first
        Section {
            if let choice {
                Picker("Display", selection: Binding(get: { choice.id }, set: { picked = $0 })) {
                    ForEach(choices) { choice in
                        Text(verbatim: "\(choice.name) (\(Int(choice.size.width)) × \(Int(choice.size.height)))").tag(choice.id)
                    }
                }
                StepsField(title: "Steps Across", value: steps(\.across, of: choice))
                StepsField(title: "Steps Down", value: steps(\.down, of: choice))
                StepsField(title: "Smallest Cell Across", value: cell(\.across, of: choice))
                StepsField(title: "Smallest Cell Down", value: cell(\.down, of: choice))
                Button("Use Defaults") {
                    model.editor.edit("Use Display Defaults", undo: undo) { $0.config.windows.displays[choice.id] = nil }
                }
                .disabled(windows.displays[choice.id] == nil)
            }
        } header: {
            Text("Displays")
        } footer: {
            Text("A display's steps start from its shape, and its smallest cell from the one above. Change them for the display picked: more steps across on a wide display gives Arrange Windows and Tidy Windows finer columns. Displays of the same size share these settings.")
        }
    }

    /// One count of a display's steps, which start as the guess.
    private func steps(_ count: WritableKeyPath<WindowSteps, Int>, of choice: Choice) -> Binding<Int> {
        Binding(get: { windows.steps(for: choice.size)[keyPath: count] }, set: { value in
            var steps = windows.steps(for: choice.size)
            guard steps[keyPath: count] != value else { return }
            steps[keyPath: count] = value
            model.editor.edit("Change Display Steps", undo: undo) { $0.config.windows.setSteps(steps, for: choice.size) }
        })
    }

    /// One count of a display's smallest cell, which starts as `minCell`.
    private func cell(_ count: WritableKeyPath<WindowSteps, Int>, of choice: Choice) -> Binding<Int> {
        let current = { windows.displays[choice.id]?.minCell ?? windows.minCell }
        return Binding(get: { current()[keyPath: count] }, set: { value in
            var cell = current()
            guard cell[keyPath: count] != value else { return }
            cell[keyPath: count] = value
            model.editor.edit("Change Display Smallest Cell", undo: undo) { $0.config.windows.setMinCell(cell, for: choice.size) }
        })
    }
}

/// An app's smallest window size in the Apps table (spec v24): the size,
/// or Any, opening a popover with its width and height.
struct AppSizeButton: View {
    let bundleId: String
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undo

    private var rules: Config.Windows.AppRules { model.editor.draft.config.windows.apps[bundleId] ?? .init() }

    static func label(width: Double, height: Double) -> String {
        guard width > 0 || height > 0 else { return "Any" }
        let side = { (value: Double) in value > 0 ? Int(value).formatted() : "Any" }
        return "\(side(width)) × \(side(height))"
    }

    var body: some View {
        @Bindable var model = model
        Button(Self.label(width: rules.minWidth, height: rules.minHeight)) { model.appSizeShown = bundleId }
            .buttonStyle(.borderless)
            .monospacedDigit()
            .help("The smallest size Arrange Windows and Tidy Windows give \(AppIcon.name(bundleId))'s windows")
            .accessibilityLabel("Smallest size for \(AppIcon.name(bundleId))")
            .popover(isPresented: Binding(get: { model.appSizeShown == bundleId },
                                          set: { if !$0, model.appSizeShown == bundleId { model.appSizeShown = nil } }),
                     arrowEdge: .bottom) {
                Grid(alignment: .leading, horizontalSpacing: Space.md, verticalSpacing: Space.sm) {
                    GridRow {
                        Text("Smallest Width")
                        PointsField(value: size(\.minWidth, "Change Smallest Width"), range: 0...10_000, step: 10,
                                    accessibilityLabel: "Smallest width, points")
                    }
                    GridRow {
                        Text("Smallest Height")
                        PointsField(value: size(\.minHeight, "Change Smallest Height"), range: 0...10_000, step: 10,
                                    accessibilityLabel: "Smallest height, points")
                    }
                    Text("Arrange Windows and Tidy Windows give \(AppIcon.name(bundleId))'s windows at least this much room. 0 is any size.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(width: Layout.sizePopoverTextWidth, alignment: .leading)
                        .gridCellColumns(2)
                }
                .padding(Space.lg)
                .noInitialFocus()
            }
    }

    private func size(_ side: WritableKeyPath<Config.Windows.AppRules, Double>, _ name: String) -> Binding<Double> {
        Binding(get: { rules[keyPath: side] }, set: { value in
            guard rules[keyPath: side] != value else { return }
            model.editor.edit(name, undo: undo) { $0.config.windows.apps[bundleId, default: .init()][keyPath: side] = value }
        })
    }
}

/// Borders and dimming on the Windows tab (spec v25): a ring around the
/// focused window and pinned ones, and a faint dimming behind the focused
/// window. Both are off until turned on here.
struct BordersSection: View {
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undo

    private var windows: Config.Windows { model.editor.draft.config.windows }

    var body: some View {
        let border = windows.border
        Section {
            Toggle("Show Borders", isOn: Binding(get: { border.isOn }, set: { on in
                edit(on ? "Show Borders" : "Hide Borders") { $0.width = on ? Config.Windows.Border.startWidth : 0 }
            }))
            Group {
                LabeledContent("Border Width") {
                    PointsField(value: value(\.width, "Change Border Width"), range: 1...20, step: 1, accessibilityLabel: "Border width, points")
                }
                LabeledContent("Corner Radius") {
                    PointsField(value: value(\.radius, "Change Corner Radius"), range: 0...40, step: 1, accessibilityLabel: "Corner radius, points")
                }
                Picker("Place", selection: Binding(get: { border.place }, set: { place in
                    guard place != border.place else { return }
                    edit("Change Border Place") { $0.place = place }
                })) {
                    Text("Below the Window").tag("below")
                    Text("Above the Window").tag("above")
                }
                LabeledContent("Focused Window") {
                    HStack(spacing: Space.sm) {
                        if border.focused != nil {
                            Button("Use Accent Color") { edit("Use Accent Color") { $0.focused = nil } }
                                .buttonStyle(.borderless)
                        }
                        ColorPicker("Focused window color", selection: color(\.focused, fallback: nil, "Change Focused Border Color"))
                            .labelsHidden()
                    }
                }
                LabeledContent("Pinned Window") {
                    ColorPicker("Pinned window color", selection: color(\.pinned, fallback: Config.Windows.Border.standardPinned, "Change Pinned Border Color"))
                        .labelsHidden()
                }
            }
            .disabled(!border.isOn)

            Toggle("Dim Behind the Focused Window", isOn: Binding(get: { windows.dim > 0 }, set: { on in
                model.editor.edit(on ? "Dim Behind" : "Stop Dimming", undo: undo) { $0.config.windows.dim = on ? Config.Windows.startDim : 0 }
            }))
            LabeledContent("Dimming") {
                HStack(spacing: Space.sm) {
                    Slider(value: Binding(get: { min(max(windows.dim, 0.05), 0.5) }, set: { value in
                        let value = (value * 20).rounded() / 20
                        guard value != windows.dim else { return }
                        model.editor.edit("Change Dimming", undo: undo) { $0.config.windows.dim = value }
                    }), in: 0.05...0.5, step: 0.05)
                    .accessibilityLabel("Dimming")
                    Text(windows.dim.formatted(.percent.precision(.fractionLength(0))))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: Layout.keyColumnWidth / 2, alignment: .trailing)
                }
            }
            .disabled(windows.dim <= 0)
        } header: {
            Text("Borders and Dimming")
        } footer: {
            Text("A border rings the focused window in the accent color, and each pinned window in its own color. It sits right next to its window, so windows in front cover it, and it hides while a window moves. Below the window, a corner radius that's a little off only thickens the corners, but the window's shadow darkens the bottom edge. Above the window, the border is one even color, so set the corner radius a little larger than your windows' corners. Dimming darkens everything behind the focused window a little; keep it low, so you can still read the others. Uncheck Border under Apps to leave an app's windows without one.")
        }
    }

    private func edit(_ name: String, _ change: @escaping (inout Config.Windows.Border) -> Void) {
        model.editor.edit(name, undo: undo) { change(&$0.config.windows.border) }
    }

    private func value(_ key: WritableKeyPath<Config.Windows.Border, Double>, _ name: String) -> Binding<Double> {
        Binding(get: { windows.border[keyPath: key] }, set: { value in
            guard windows.border[keyPath: key] != value else { return }
            edit(name) { $0[keyPath: key] = value }
        })
    }

    /// A border color as the color picker shows it. A color left out shows
    /// its default: the accent color, or `fallback`.
    private func color(_ key: WritableKeyPath<Config.Windows.Border, String?>, fallback: String?, _ name: String) -> Binding<Color> {
        Binding(get: {
            let hex = windows.border[keyPath: key] ?? fallback
            guard let parts = hex.flatMap(Config.Windows.Border.components) else { return .accentColor }
            return Color(.sRGB, red: parts[0], green: parts[1], blue: parts[2], opacity: parts[3])
        }, set: { color in
            let hex = Self.hex(color)
            guard windows.border[keyPath: key] != hex else { return }
            edit(name) { $0[keyPath: key] = hex }
        })
    }

    /// "#RRGGBB", or "#RRGGBBAA" when it isn't solid.
    static func hex(_ color: Color) -> String {
        let ns = NSColor(color).usingColorSpace(.sRGB) ?? .black
        let parts = [ns.redComponent, ns.greenComponent, ns.blueComponent].map { Int(($0 * 255).rounded()) }
        let alpha = Int((ns.alphaComponent * 255).rounded())
        return "#" + (parts + (alpha < 255 ? [alpha] : [])).map { String(format: "%02X", min(max($0, 0), 255)) }.joined()
    }
}
