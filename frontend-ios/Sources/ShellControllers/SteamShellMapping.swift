import CoreGraphics
import ShellUI
import SteamControllerKit

/// Turns a SteamControllerKit sample into the shell's pad state and the button-test snapshot.
enum SteamShellMapping {
    static func padState(from state: SteamGamepadState) -> PadState {
        let dx: Float = state.isPressed(.dpadLeft) ? -1 : (state.isPressed(.dpadRight) ? 1 : 0)
        let dy: Float = state.isPressed(.dpadUp) ? 1 : (state.isPressed(.dpadDown) ? -1 : 0)
        var buttons: Set<PadButton> = []
        if state.isPressed(.south) { buttons.insert(.a) }
        if state.isPressed(.east) { buttons.insert(.b) }
        if state.isPressed(.west) { buttons.insert(.x) }
        if state.isPressed(.north) { buttons.insert(.y) }
        if state.isPressed(.menu) { buttons.insert(.menu) }
        if state.isPressed(.view) { buttons.insert(.options) }
        if state.isPressed(.leftBumper) { buttons.insert(.leftShoulder) }
        if state.isPressed(.rightBumper) { buttons.insert(.rightShoulder) }
        return PadState(x: dx != 0 ? dx : state.leftStick.x, y: dy != 0 ? dy : state.leftStick.y, buttons: buttons)
    }

    static func snapshot(name: String, state: SteamGamepadState) -> PadSnapshot {
        var pressed: Set<PadElement> = []
        func hold(_ button: SteamGamepadButton, _ element: PadElement) {
            if state.isPressed(button) { pressed.insert(element) }
        }
        hold(.south, .a)
        hold(.east, .b)
        hold(.west, .x)
        hold(.north, .y)
        hold(.leftBumper, .leftBumper)
        hold(.rightBumper, .rightBumper)
        hold(.leftStick, .leftStick)
        hold(.rightStick, .rightStick)
        hold(.view, .view)
        hold(.menu, .menu)
        hold(.guide, .home)
        hold(.dpadUp, .up)
        hold(.dpadDown, .down)
        hold(.dpadLeft, .left)
        hold(.dpadRight, .right)
        return PadSnapshot(name: name, pressed: pressed,
                           leftStick: CGPoint(x: Double(state.leftStick.x), y: Double(state.leftStick.y)),
                           rightStick: CGPoint(x: Double(state.rightStick.x), y: Double(state.rightStick.y)),
                           leftTrigger: Double(state.leftTrigger), rightTrigger: Double(state.rightTrigger))
    }
}
