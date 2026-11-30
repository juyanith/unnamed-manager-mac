import CoreGraphics
import Foundation
import Testing
@testable import UnnamedManagerKit

@Suite("Pin Window, borders and dimming (S-102, S-103, spec v25)")
struct PinTests {
    /// A 1440 by 900 display without the menu bar: 12 by 12 steps of 120 by about 73 points.
    static let usable = CGRect(x: 0, y: 25, width: 1440, height: 875)
    static let steps = WindowSteps(across: 12, down: 12)

    func strip(_ pinned: [CGRect]) -> EdgeStrip.Result {
        EdgeStrip.area(usable: Self.usable, steps: Self.steps, pinned: pinned)
    }

    @Test("A window down the left side takes a strip rounded out to the next step")
    func left() {
        let result = strip([CGRect(x: 0, y: 25, width: 340, height: 875)])
        #expect(result.area == CGRect(x: 360, y: 25, width: 1080, height: 875))
        #expect(result.strips == [0] && result.floating.isEmpty)
    }

    @Test("Within one step of the side and of each end still counts; further doesn't")
    func tolerance() {
        #expect(strip([CGRect(x: 100, y: 80, width: 300, height: 760)]).area.minX == 480)
        #expect(strip([CGRect(x: 130, y: 25, width: 300, height: 875)]).floating == [0])
        #expect(strip([CGRect(x: 0, y: 25, width: 300, height: 700)]).floating == [0])
    }

    @Test("A window along the bottom takes a strip there, and one in the middle floats")
    func bottomAndMiddle() {
        let bottom = strip([CGRect(x: 0, y: 700, width: 1440, height: 200)])
        #expect(bottom.area.minY == 25 && bottom.area.maxY < 700 && bottom.area.width == 1440)
        #expect(strip([CGRect(x: 400, y: 200, width: 600, height: 400)]).floating == [0])
    }

    @Test("Strips are taken one at a time: a pin on each side leaves the middle, and left then bottom leaves the top right")
    func several() {
        let sides = strip([CGRect(x: 0, y: 25, width: 340, height: 875), CGRect(x: 1100, y: 25, width: 340, height: 875)])
        #expect(sides.area == CGRect(x: 360, y: 25, width: 720, height: 875) && sides.strips == [0, 1])
        // The bottom window only needs to cover what the left strip leaves.
        let corner = strip([CGRect(x: 0, y: 25, width: 340, height: 875), CGRect(x: 360, y: 700, width: 1080, height: 200)])
        #expect(corner.area.minX == 360 && corner.area.maxY < 700 && corner.strips == [0, 1])
    }

    @Test("A strip that would leave less than a step floats")
    func tooBig() {
        #expect(strip([CGRect(x: 0, y: 25, width: 1400, height: 875)]).floating == [0])
    }

    @Test("The toggle: every part named comes off, otherwise the parts go on")
    func toggle() {
        let none: PinParts = []
        #expect(none.toggled(.both) == [.space, .position])
        #expect(PinParts.position.toggled(.both) == [.space, .position])
        #expect(PinParts([.space, .position]).toggled(.both) == [])
        #expect(PinParts([.space, .position]).toggled(.position) == .space)
        #expect(PinParts.space.toggled(.space) == [])
    }

    @Test("window.pin reads, writes and plans, and has four built-in names")
    func action() throws {
        let config = try ConfigLoader.load(Data(json(entries: #"{ "keys": "Meh+P", "title": "Pin", "action": "p" }, { "keys": "Meh+S", "title": "Space", "action": "window-pin-space" }"#,
                                                     actions: #"{ "p": { "type": "window.pin", "pin": "position" } }"#).utf8)).get().config
        let action = try #require(config.action(named: "p"))
        #expect(ConfigWriter.action(action, contexts: []) == #"{ "type": "window.pin", "pin": "position" }"#)
        #expect(try ActionPlanner.plan(action, home: URL(filePath: "/tmp")) == .custom(AnyActionStep(WindowCommand.pin(.position))))
        #expect(BuiltInAction.entries().map(\.name).filter { $0.hasPrefix("window-pin") }
                == ["window-pin", "window-pin-space", "window-pin-position", "window-pin-both"])
        #expect(ConfigWriter.action(.family(AnyActionValue(PinAction())), contexts: []) == #"{ "type": "window.pin" }"#)
    }

    @Test("Colors are # and six or eight hex digits")
    func colors() {
        #expect(Config.Windows.Border.components("#FF9500") == [1, 149.0 / 255, 0, 1])
        #expect(Config.Windows.Border.components("#ff950080")?.last == 128.0 / 255)
        for bad in ["orange", "#F90", "FF9500", "#FF95001", "#GG9500"] { #expect(Config.Windows.Border.components(bad) == nil) }
    }

    @Test("Borders, dimming and an app's border rule read and write, defaults left out")
    func settings() throws {
        let windows = ##""windows": { "apps": { "com.example.Video": { "focus": true, "swap": true, "arrange": true, "quit": true, "border": false } }, "border": { "width": 3, "radius": 12, "pinned": "#FF000080" }, "dim": 0.15 }"##
        let text = [#"{ "version": 1, "#, windows, #", "entries": [{ "keys": "Meh+A", "title": "A", "action": "window-pin" }] }"#].joined()
        let document = try ConfigDocument(data: Data(text.utf8))
        #expect(document.config.windows.border == .init(width: 3, radius: 12, pinned: "#FF000080"))
        #expect(!document.config.windows.showsBorder(for: "com.example.Video") && document.config.windows.showsBorder(for: "com.example.Other"))
        #expect(String(decoding: document.data(), as: UTF8.self).contains(windows))
        #expect(Config.Windows().border.isOn == false && Config.Windows().dim == 0)
    }

    @Test("A bad color, a dim outside 0 to 1 and a negative width are rejected under their rules")
    func rules() {
        func rule(_ windows: String) -> ConfigRule? {
            let text = #"{ "version": 1, "windows": "# + windows + #", "entries": [{ "keys": "Meh+A", "title": "A", "action": "window-pin" }] }"#
            if case let .failure(failure) = load(text) { return failure.issues.first?.rule }
            return nil
        }
        #expect(rule(#"{ "border": { "pinned": "orange" } }"#) == .badColor)
        #expect(rule(#"{ "dim": 1.5 }"#) == .badDim)
        #expect(rule(#"{ "dim": -0.1 }"#) == .badDim)
        #expect(rule(#"{ "border": { "width": -1 } }"#) == .negativeWindowDistance)
        #expect(rule(##"{ "border": { "color": "#FF9500" } }"##) == .unknownField)
        #expect(rule(#"{ "border": { "width": 4 }, "dim": 1 }"#) == nil)
    }

    @Test("A border's place reads and writes, below is left out, and another value is bad-border-value (S-104, spec v26)")
    func place() throws {
        let windows = #""windows": { "border": { "width": 4, "place": "above" } }"#
        let text = [#"{ "version": 1, "#, windows, #", "entries": [{ "keys": "Meh+A", "title": "A", "action": "window-pin" }] }"#].joined()
        let document = try ConfigDocument(data: Data(text.utf8))
        #expect(document.config.windows.border.isAbove)
        #expect(String(decoding: document.data(), as: UTF8.self).contains(windows))
        #expect(!Config.Windows.Border().isAbove && Config.Windows.Border().place == "below")
        func rule(_ border: String) -> ConfigRule? {
            let text = #"{ "version": 1, "windows": { "border": "# + border + #" }, "entries": [{ "keys": "Meh+A", "title": "A", "action": "window-pin" }] }"#
            if case let .failure(failure) = load(text) { return failure.issues.first?.rule }
            return nil
        }
        #expect(rule(#"{ "place": "under" }"#) == .badBorderValue)
        #expect(rule(#"{ "place": "below" }"#) == nil)
    }
}
