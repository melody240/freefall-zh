import Foundation

/// The macOS permission that lets Freefall press and type in other apps.
/// macOS 27.3 moved it from Accessibility to "System & App Protection
/// Override" (support.apple.com/149699), and the Accessibility link opens
/// that page. Freefall names the page the user lands on, and says that it can
/// be limited to chosen apps (public #1508). On macOS 27.0 to 27.2 the same
/// link opens "Device Control and Data Access" while the permission is still
/// called Accessibility (seen on 27.2.1, public #1582 by jb510).
public enum ControlPermission {
    public static let overrideName = "系统与 App 保护覆盖"
    public static let deviceControlName = "设备控制与数据访问"

    static func movesToOverride(_ v: OperatingSystemVersion) -> Bool {
        v.majorVersion > 27 || (v.majorVersion == 27 && v.minorVersion >= 3)
    }

    static func opensDeviceControl(_ v: OperatingSystemVersion) -> Bool {
        v.majorVersion == 27 && v.minorVersion < 3
    }

    /// The name System Settings shows for it on macOS `v`.
    public static func name(_ v: OperatingSystemVersion = ProcessInfo.processInfo.operatingSystemVersion) -> String {
        movesToOverride(v) ? overrideName : "辅助功能"
    }

    /// The page under Privacy & Security that holds the switch on macOS `v`:
    /// Device Control and Data Access on 27.0 to 27.2, its name otherwise.
    public static func page(_ v: OperatingSystemVersion = ProcessInfo.processInfo.operatingSystemVersion) -> String {
        opensDeviceControl(v) ? deviceControlName : name(v)
    }

    /// One line under the permission row, nil where the link opens the page its name says.
    public static func note(_ v: OperatingSystemVersion = ProcessInfo.processInfo.operatingSystemVersion) -> String? {
        if opensDeviceControl(v) {
            return "在当前 macOS 上，此权限位于「\(deviceControlName)」下，请在其中开启 Freefall。"
        }
        guard movesToOverride(v) else { return nil }
        return "在 macOS 27.3+ 上，原「辅助功能」已移至「\(overrideName)」。你可以只勾选允许 Freefall 控制的特定 App，或授予整机控制权限。"
    }

    /// The VoiceOver hint of the button that opens System Settings for it.
    public static func settingsHint(_ v: OperatingSystemVersion = ProcessInfo.processInfo.operatingSystemVersion) -> String {
        let page = opensDeviceControl(v) ? deviceControlName : "隐私与安全性 > \(name(v))"
        return "打开「\(page)」，在其中开启 Freefall。"
    }
}
