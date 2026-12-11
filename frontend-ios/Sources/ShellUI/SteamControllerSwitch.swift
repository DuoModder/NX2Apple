import Foundation

/// The Controllers-page switch for the 2026 Steam Controller.
///
/// The key and the notification are the ones `SteamControllerKit` listens for
/// (`SteamControllerPreferences`). The view lives in this module, which does
/// not import the kit, so the strings are repeated here and checked by a test.
public enum SteamControllerSwitch {
    public static let enabledKey = "SteamControllerKit.enabled"
    public static let changedNotification = Notification.Name("SteamControllerKit.enabledChanged")

    public static var isOn: Bool {
        if UserDefaults.standard.object(forKey: enabledKey) == nil { return true }
        return UserDefaults.standard.bool(forKey: enabledKey)
    }

    public static func setOn(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: enabledKey)
        NotificationCenter.default.post(name: changedNotification, object: nil)
    }
}

/// While this is true, shell keyboard shortcuts do nothing. The Steam Controller
/// driver sets it when the pad's lizard-mode keyboard would otherwise type into
/// the menus at the same time as the gamepad.
public enum SteamLizardKeyboardGate {
    nonisolated(unsafe) public static var dropShellKeys = false
}
