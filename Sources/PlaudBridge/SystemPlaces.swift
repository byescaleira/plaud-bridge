import AppKit

enum SystemPlaces {
    private static let settings = "x-apple.systempreferences:"

    static func openOpenWhispr() {
        let workspace = NSWorkspace.shared
        guard
            let app = workspace.urlForApplication(
                withBundleIdentifier: "com.gizmolabs.openwhispr")
        else { return }
        workspace.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
    }

    static func openBluetooth() {
        open("com.apple.BluetoothSettings")
    }

    static func openBluetoothPrivacy() {
        open("com.apple.preference.security?Privacy_Bluetooth")
    }

    static func openNotifications() {
        open("com.apple.Notifications-Settings.extension")
    }

    private static func open(_ pane: String) {
        if let url = URL(string: settings + pane) { NSWorkspace.shared.open(url) }
    }
}
