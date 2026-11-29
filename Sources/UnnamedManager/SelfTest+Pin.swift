import Foundation
import UnnamedManagerKit

extension SelfTest {
    /// Pin Window and the edge strip (S-102, spec v25) on a 1440 by 900
    /// display, 12 by 12 steps of 120 points across, with a gap of 8.
    static func pinChecks() async {
        let fake = FakeWindowSystem()
        let chat = CGRect(x: 0, y: 25, width: 340, height: 875)
        fake.windows = ["chat": .init(frame: chat), "editor": .init(frame: CGRect(x: 400, y: 60, width: 500, height: 800)),
                        "browser": .init(frame: CGRect(x: 920, y: 40, width: 500, height: 840))]
        fake.stacking = ["chat", "editor", "browser"]
        fake.focused = "chat"
        let control = WindowControl(system: fake, settings: { Config.Windows(gap: 8) })
        let runner = ActionRunner(performer: SystemPerformer(context: StepContext(windows: control)))
        func frame(_ id: String) -> CGRect? { fake.windows[id]?.frame }
        func run(_ action: some ActionValue) async -> String? {
            do throws(PlanError) {
                try await runner.run(.family(AnyActionValue(action)), id: "pin")
                return nil
            } catch {
                return error.message
            }
        }
        let inPlace = "This window is pinned in place. Pin Window again to unpin it."
        let toSpace = "This window is pinned to its Space. Pin Window again to unpin it."

        _ = await run(PinAction())
        var failure = await run(PlaceAction.preset(.rightHalf))
        check("S-102 a window pinned in place doesn't move for Place Window, and it says so",
              failure == inPlace && frame("chat") == chat, failure ?? "no failure")
        failure = await run(SpaceSendAction(.number(2)))
        check("S-102 a window pinned to its Space isn't sent to another one, and it says so",
              failure == toSpace && fake.windows["chat"]?.space == 1 && fake.sends.isEmpty, failure ?? "no failure")

        fake.focused = "editor"
        fake.stacking = ["editor", "chat", "browser"]
        _ = await run(TidyAction())
        check("S-102 Tidy Windows leaves the pinned window where it is, and lays out the others beside its strip, which ends on a step",
              frame("chat") == chat && frame("editor")?.minX == 368 && frame("browser")?.maxX == 1432
                  && (frame("editor")?.maxX ?? 0) < (frame("browser")?.minX ?? 0),
              "\(["chat", "editor", "browser"].map { String(describing: frame($0)) })")
        _ = await run(ArrangeAction(count: .all))
        // The strip leaves 9 steps across, too few for two columns of 6, so the two are rows.
        check("S-102 Arrange Windows counts only the two others, in the area the strip leaves",
              frame("chat") == chat && frame("editor")?.minX == 368 && frame("browser")?.minX == 368
                  && frame("editor")?.maxX == 1432 && frame("browser")?.maxX == 1432,
              "\(["chat", "editor", "browser"].map { String(describing: frame($0)) })")
        failure = await run(SwapAction(.window(.left)))
        check("S-102 Swap Window doesn't trade places with a pinned window", failure == inPlace, failure ?? "no failure")

        // Pinned in place after the layout: Undo Layout leaves it alone.
        let editorNow = frame("editor"), browserNow = frame("browser")
        _ = await run(PinAction(pin: .position))
        _ = await run(UndoLayoutAction())
        check("S-102 Undo Layout leaves a window pinned since where it is, and puts back the other",
              frame("editor") == editorNow && frame("browser") != browserNow, "\(String(describing: frame("editor"))), \(String(describing: frame("browser")))")
        _ = await run(PinAction(pin: .position))

        // The toggle: a window with every part named loses them; otherwise it gains them.
        fake.focused = "chat"
        _ = await run(PinAction(pin: .position))
        failure = await run(PlaceAction.preset(.leftHalf))
        let stillSpace = await run(SpaceSendAction(.number(2)))
        check("S-102 Pin Window with position on a window pinned to both unpins its place only",
              failure == nil && frame("chat") != chat && stillSpace == toSpace, "\(failure ?? "moved"), \(stillSpace ?? "sent")")
        _ = await run(PinAction())
        let pinnedBoth = control.pinParts(of: WindowRef(id: "chat")) == [.space, .position]
        _ = await run(PinAction())
        failure = await run(SpaceSendAction(.number(2)))
        check("S-102 Pin Window pins both on a window with one part, and pressed again unpins both",
              pinnedBoth && failure == nil && fake.windows["chat"]?.space == 2, failure ?? "sent")

        fake.focused = nil
        failure = await run(PinAction())
        check("S-102 with no focused window, there's nothing to pin", failure == "TextEdit has no window to pin.", failure ?? "no failure")
    }
}
