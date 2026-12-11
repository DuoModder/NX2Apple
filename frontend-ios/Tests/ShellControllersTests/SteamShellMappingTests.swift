import XCTest
import ShellUI
@testable import ShellControllers
import SteamControllerKit

final class SteamShellMappingTests: XCTestCase {
    func testTheSwitchUsesTheKitPreference() {
        XCTAssertEqual(SteamControllerSwitch.enabledKey, SteamControllerPreferences.enabledKey)
        XCTAssertEqual(SteamControllerSwitch.changedNotification, SteamControllerPreferences.changedNotification)
    }

    func testFaceButtonsMenuAndViewMatchANormalPad() {
        var state = SteamGamepadState()
        state.pressed = [.south, .east, .west, .north, .menu, .view, .leftBumper]
        let pad = SteamShellMapping.padState(from: state)
        XCTAssertEqual(pad.buttons, [.a, .b, .x, .y, .menu, .options, .leftShoulder])
        var mapper = PadMapper()
        XCTAssertEqual(mapper.changes(controller: "steam", state: pad).pressed.sorted { "\($0)" < "\($1)" }.count, 6)
        XCTAssertTrue(mapper.changes(controller: "fresh", state: SteamShellMapping.padState(from: SteamGamepadState(pressed: [.south]))).pressed.contains(.activate))
        XCTAssertTrue(mapper.changes(controller: "back", state: SteamShellMapping.padState(from: SteamGamepadState(pressed: [.east]))).pressed.contains(.back))
        XCTAssertTrue(mapper.changes(controller: "view", state: SteamShellMapping.padState(from: SteamGamepadState(pressed: [.view]))).pressed.contains(.shellSettings))
    }

    func testDpadWinsOverTheLeftStickForMenus() {
        var state = SteamGamepadState(leftStick: SteamStick(x: 1, y: 0))
        state.pressed = [.dpadUp]
        let pad = SteamShellMapping.padState(from: state)
        XCTAssertEqual(pad.x, 1, "the D-pad's horizontal axis is idle, so the stick still counts")
        XCTAssertEqual(pad.y, 1)
        let aimed = SteamShellMapping.padState(from: SteamGamepadState(pressed: [.dpadLeft], leftStick: SteamStick(x: 1, y: -1)))
        XCTAssertEqual(aimed.x, -1)
        XCTAssertEqual(aimed.y, -1)
    }

    func testTheButtonTestSnapshotShowsSticksTriggersAndHome() {
        var state = SteamGamepadState(leftStick: SteamStick(x: 0.25, y: -0.5),
                                      rightStick: SteamStick(x: -1, y: 1),
                                      leftTrigger: 0.4, rightTrigger: 1)
        state.pressed = [.south, .rightBumper, .guide, .dpadRight]
        let shot = SteamShellMapping.snapshot(name: "Steam Controller", state: state)
        XCTAssertEqual(shot.name, "Steam Controller")
        XCTAssertEqual(shot.pressed, [.a, .rightBumper, .home, .right])
        XCTAssertEqual(shot.leftStick.x, 0.25, accuracy: 0.0001)
        XCTAssertEqual(shot.leftStick.y, -0.5, accuracy: 0.0001)
        XCTAssertEqual(shot.rightStick.x, -1, accuracy: 0.0001)
        XCTAssertEqual(shot.rightTrigger, 1, accuracy: 0.0001)
        XCTAssertEqual(shot.leftTrigger, 0.4, accuracy: 0.0001)
    }
}
