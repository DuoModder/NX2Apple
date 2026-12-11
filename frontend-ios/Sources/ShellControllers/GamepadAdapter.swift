import Foundation
import GameController
import ShellUI
@preconcurrency import SteamControllerKit

/// A connected controller as the adapter sees it. The host turns it into a `ControllerInfo` with its own words.
public struct ConnectedController: Equatable, Sendable {
    public var id: String
    public var name: String
    /// 1 for the first controller connected.
    public var player: Int
    public var family: ControllerFamily
    /// 0 to 100, nil when the controller does not report it.
    public var batteryPercent: Int?
    public var charging: Bool
}

/// Real controllers for the shell, on top of GameController: every controller GameController lists, wired or wireless,
/// drives the views through `ShellInput` actions. The D-pad and the left stick move (held, they repeat), A activates,
/// B goes back, X and Menu open the game's settings, Y opens Controllers. The device family goes with each action, so the
/// hints draw that controller's own glyphs. Not part of the views: the host owns it and passes the actions on.
@MainActor public final class GamepadAdapter {
    public var onInput: (ShellInput.Action, InputDevice) -> Void = { _, _ in }
    /// A button or direction let go. The shell restarts its window for the system's echo of a controller button here,
    /// since iPadOS sends that echo as the button comes up.
    public var onRelease: (ShellInput.Action, InputDevice) -> Void = { _, _ in }
    public var onControllersChange: ([ConnectedController]) -> Void = { _ in }
    /// Every state of any controller, for the button test. Nil (the default) reports none. Set, it reports the state of
    /// the first controller at once, then each change of whichever controller moved, and again the first controller's
    /// (nil with none left) when one connects or disconnects, so a controller that went away leaves nothing held.
    public var onSnapshot: ((PadSnapshot?) -> Void)? {
        didSet { reportFirstSnapshot() }
    }
    private func reportFirstSnapshot() {
        guard let onSnapshot else { return }
        if let pad = physicalControllers().first {
            onSnapshot(Self.snapshot(of: pad.physicalInputProfile, name: Self.name(of: pad)))
        } else if let controller = steam.controllers.first {
            onSnapshot(steamSnapshots[controller.id.uuidString])
        } else {
            onSnapshot(nil)
        }
    }

    private let steam = SteamControllerCenter()
    private var shellListening = false
    private var steamSnapshots: [String: PadSnapshot] = [:]
    private var mapper = PadMapper()
    private var observers: [NSObjectProtocol] = []
    private var repeatTask: Task<Void, Never>?
    private var repeating: (action: ShellInput.Action, controller: String)?
    private var batteryTask: Task<Void, Never>?

    public init() {}

    public func start() {
        stop()
        let center = NotificationCenter.default
        for name in [Notification.Name.GCControllerDidConnect, .GCControllerDidDisconnect] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let disconnected = note.name == .GCControllerDidDisconnect
                let gone = disconnected ? (note.object as? GCController) : nil
                gone?.physicalInputProfile.valueDidChangeHandler = nil
                let id = gone.map(Self.id(of:))
                MainActor.assumeIsolated {
                    if let id {
                        self?.mapper.reset(controller: id)
                        if self?.repeating?.controller == id { self?.stopRepeat() }
                    }
                    self?.attach()
                }
            })
        }
        attach()
        // The shell's menus read Steam input through onGamepadState below. Games read GCController
        // directly, so they need the hidden GCVirtualController bridge (sticks, A/B/X/Y, bumpers, triggers;
        // Apple's virtual pad cannot carry Menu, View, stick clicks or a separate D-pad).
        shellListening = true
        steam.publishExtendedGamepad = true
        // The kit leaves grips and trackpads alone, matching SDL. This app maps
        // the grips onto a normal gamepad and lets an idle stick use its trackpad.
        steam.inputOptions = SteamInputOptions(backButtons: .normalGamepad,
                                               rightTrackpadIsRightStick: true,
                                               leftTrackpadClickIsDpad: true)
        steam.onGamepadState = { [weak self] controller in
            Task { @MainActor in self?.applySteam(controller) }
        }
        steam.onControllersChange = { [weak self] list in
            Task { @MainActor in self?.steamControllersChanged(list) }
        }
        steam.onSystemKeyboardSuppressionChange = { drop in
            Task { @MainActor in SteamLizardKeyboardGate.dropShellKeys = drop }
        }
        steam.onExtendedControllerChange = { [weak self] in
            Task { @MainActor in self?.attach() }
        }
        steam.start()
        // Battery levels change slowly and GameController does not announce them: a look every 30 seconds.
        batteryTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                self?.publish()
            }
        }
    }

    public func stop() {
        // The Steam driver keeps running while a game has the screen (the shell view disappears then):
        // games read its hidden extended gamepad, and stopping it showed "Controller Disconnected".
        shellListening = false
        observers.forEach(NotificationCenter.default.removeObserver)
        observers.removeAll()
        for pad in GCController.controllers() { pad.physicalInputProfile.valueDidChangeHandler = nil }
        stopRepeat()
        batteryTask?.cancel()
        batteryTask = nil
    }

    /// GameController pads, without the hidden extended gamepad this driver publishes.
    private func physicalControllers() -> [GCController] {
        #if os(iOS)
        let bridge = steam.extendedController
        return GCController.controllers().filter { $0 !== bridge }
        #else
        return GCController.controllers()
        #endif
    }

    private nonisolated static func id(of controller: GCController) -> String {
        String(UInt(bitPattern: ObjectIdentifier(controller).hashValue), radix: 16)
    }

    private func attach() {
        #if os(iOS)
        // The bridge is fed from Steam Controller samples. A second handler here would press every shell button twice.
        steam.extendedController?.physicalInputProfile.valueDidChangeHandler = nil
        #endif
        for pad in physicalControllers() {
            let id = Self.id(of: pad)
            let family = ControllerFamily(productCategory: pad.productCategory)
            let name = Self.name(of: pad)
            pad.physicalInputProfile.valueDidChangeHandler = { [weak self] profile, _ in
                let state = Self.state(of: profile)
                let snapshot = Self.snapshot(of: profile, name: name)
                MainActor.assumeIsolated {
                    self?.onSnapshot?(snapshot)
                    self?.read(state, controller: id, family: family)
                }
            }
        }
        publish()
        reportFirstSnapshot()
    }

    private nonisolated static func state(of pad: GCPhysicalInputProfile) -> PadState {
        func pressed(_ name: String) -> Bool { pad.buttons[name]?.isPressed ?? false }
        let dpad = pad.dpads[GCInputDirectionPad], stick = pad.dpads[GCInputLeftThumbstick]
        let dx = dpad?.xAxis.value ?? 0, dy = dpad?.yAxis.value ?? 0
        let x = dx != 0 ? dx : (stick?.xAxis.value ?? 0)
        let y = dy != 0 ? dy : (stick?.yAxis.value ?? 0)
        var buttons: Set<PadButton> = []
        let names: [(String, PadButton)] = [(GCInputButtonA, .a), (GCInputButtonB, .b), (GCInputButtonX, .x), (GCInputButtonY, .y),
                                            (GCInputButtonMenu, .menu), (GCInputButtonOptions, .options),
                                            (GCInputLeftShoulder, .leftShoulder), (GCInputRightShoulder, .rightShoulder)]
        for (name, button) in names where pressed(name) { buttons.insert(button) }
        return PadState(x: x, y: y, buttons: buttons)
    }

    private nonisolated static func name(of pad: GCController) -> String { pad.vendorName ?? pad.productCategory }

    /// Everything the button test draws, by GameController's names: buttonA is the bottom face button on the drawing.
    private nonisolated static func snapshot(of pad: GCPhysicalInputProfile, name: String) -> PadSnapshot {
        func pressed(_ name: String) -> Bool { pad.buttons[name]?.isPressed ?? false }
        let names: [(String, PadElement)] = [(GCInputButtonA, .a), (GCInputButtonB, .b), (GCInputButtonX, .x), (GCInputButtonY, .y),
                                             (GCInputLeftShoulder, .leftBumper), (GCInputRightShoulder, .rightBumper),
                                             (GCInputLeftTrigger, .leftTrigger), (GCInputRightTrigger, .rightTrigger),
                                             (GCInputLeftThumbstickButton, .leftStick), (GCInputRightThumbstickButton, .rightStick),
                                             (GCInputButtonOptions, .view), (GCInputButtonMenu, .menu), (GCInputButtonHome, .home)]
        var held = Set(names.filter { pressed($0.0) }.map(\.1))
        if let dpad = pad.dpads[GCInputDirectionPad] {
            if dpad.up.isPressed { held.insert(.up) }
            if dpad.down.isPressed { held.insert(.down) }
            if dpad.left.isPressed { held.insert(.left) }
            if dpad.right.isPressed { held.insert(.right) }
        }
        func stick(_ name: String) -> CGPoint {
            guard let s = pad.dpads[name] else { return .zero }
            return CGPoint(x: Double(s.xAxis.value), y: Double(s.yAxis.value))
        }
        return PadSnapshot(name: name, pressed: held, leftStick: stick(GCInputLeftThumbstick), rightStick: stick(GCInputRightThumbstick),
                           leftTrigger: Double(pad.buttons[GCInputLeftTrigger]?.value ?? 0),
                           rightTrigger: Double(pad.buttons[GCInputRightTrigger]?.value ?? 0))
    }

    private func read(_ state: PadState, controller: String, family: ControllerFamily) {
        let (pressed, released) = mapper.changes(controller: controller, state: state)
        for action in released {
            if repeating?.action == action && repeating?.controller == controller { stopRepeat() }
            onRelease(action, .controller(family))
        }
        for action in pressed {
            onInput(action, .controller(family))
            if PadMapper.isDirection(action) { startRepeat(action, controller: controller, family: family) }
        }
    }

    private func startRepeat(_ action: ShellInput.Action, controller: String, family: ControllerFamily) {
        stopRepeat()
        repeating = (action, controller)
        repeatTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(RepeatTiming.delay))
            while !Task.isCancelled {
                self?.onInput(action, .controller(family))
                try? await Task.sleep(for: .seconds(RepeatTiming.interval))
            }
        }
    }

    private func stopRepeat() {
        repeatTask?.cancel()
        repeatTask = nil
        repeating = nil
    }

    private func applySteam(_ controller: SteamController) {
        guard shellListening else { return }
        let id = controller.id.uuidString
        let snapshot = SteamShellMapping.snapshot(name: controller.name, state: controller.state)
        steamSnapshots[id] = snapshot
        onSnapshot?(snapshot)
        read(SteamShellMapping.padState(from: controller.state), controller: id, family: .neutral)
    }

    private func steamControllersChanged(_ list: [SteamController]) {
        let ids = Set(list.map { $0.id.uuidString })
        for id in steamSnapshots.keys where !ids.contains(id) {
            read(PadState(), controller: id, family: .neutral)
            mapper.reset(controller: id)
            if repeating?.controller == id { stopRepeat() }
            steamSnapshots[id] = nil
        }
        publish()
        reportFirstSnapshot()
    }

    private func publish() {
        let pads = physicalControllers()
        var rows = pads.enumerated().map { index, pad in
            let battery = pad.battery
            let category = pad.productCategory
            // Same rule as ConsolePadSnapshot.batteryReading: unknown, or a paired Joy-Con stuck at the default 0 + discharging.
            let pairedJoyCon: Bool = {
                let c = category.lowercased().replacingOccurrences(of: "-", with: "")
                return c.contains("joycon") && c.contains("l/r")
            }()
            let level: Int? = {
                guard let battery else { return nil }
                if battery.batteryState == .unknown { return nil }
                if battery.batteryState == .discharging, battery.batteryLevel == 0, pairedJoyCon { return nil }
                return Int((battery.batteryLevel * 100).rounded())
            }()
            return ConnectedController(id: Self.id(of: pad), name: pad.vendorName ?? pad.productCategory,
                                       player: index + 1, family: ControllerFamily(productCategory: category),
                                       batteryPercent: level,
                                       charging: battery?.batteryState == .charging)
        }
        rows += steam.controllers.enumerated().map { offset, controller in
            ConnectedController(id: controller.id.uuidString, name: controller.name, player: pads.count + offset + 1,
                                family: .neutral, batteryPercent: controller.battery?.percent,
                                charging: controller.battery?.charging ?? false)
        }
        onControllersChange(rows)
    }
}
