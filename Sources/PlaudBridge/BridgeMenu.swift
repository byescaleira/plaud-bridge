import AppKit
import ServiceManagement
import SwiftUI

struct BridgeMenu: View {
    let station: BridgeStation
    let login: LoginItem

    var body: some View {
        Text(station.status.title)
        if let hint = station.status.hint { Text(hint) }
        remedies
        Section(MenuText.recentRecordings.localized) { recordings }
        if station.isReleased {
            Button(MenuText.reconnect.localized) { station.reconnect() }
        } else if station.canRelease {
            Button(MenuText.release.localized) { Task { await station.release() } }
        }
        if station.isWaitingForOpenWhispr {
            Button(MenuText.openOpenWhispr.localized) { Self.openOpenWhispr() }
        }
        Divider()
        if login.isAvailable {
            Toggle(
                MenuText.openAtLogin.localized,
                isOn: Binding {
                    login.isEnabled
                } set: {
                    login.setEnabled($0)
                })
            if login.needsApproval {
                Button(MenuText.approveLogin.localized) {
                    SMAppService.openSystemSettingsLoginItems()
                }
            }
        }
        Button(MenuText.quit.localized) { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }

    @ViewBuilder private var remedies: some View {
        if let remedy = station.problem?.remedy {
            if remedy == .bluetoothSettings {
                Button(MenuText.openBluetoothSettings.localized) { Self.openBluetoothSettings() }
            }
            Button(MenuText.tryAgain.localized) { station.retry() }
        }
    }

    @ViewBuilder private var recordings: some View {
        if station.folderIsUnreadable {
            Text(MenuText.folderUnreadable.localized)
        } else if station.recent.isEmpty {
            Text(MenuText.noRecordings.localized)
        }
        ForEach(station.recent) { recording in
            Menu(recording.summary) {
                Button(MenuText.showInFinder.localized) {
                    NSWorkspace.shared.activateFileViewerSelecting([recording.file])
                }
                if recording.note == .missing, station.canRetryNotes {
                    Button(MenuText.tryAgain.localized) {
                        Task { await station.retry(recording) }
                    }
                }
            }
        }
    }

    private static func openOpenWhispr() {
        let workspace = NSWorkspace.shared
        guard
            let app = workspace.urlForApplication(
                withBundleIdentifier: "com.gizmolabs.openwhispr")
        else { return }
        workspace.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
    }

    private static func openBluetoothSettings() {
        let pane = "x-apple.systempreferences:com.apple.preference.security?Privacy_Bluetooth"
        if let url = URL(string: pane) { NSWorkspace.shared.open(url) }
    }
}

struct BridgeIcon: View {
    let status: MenuStatus

    var body: some View {
        if let image = NSImage(
            systemSymbolName: status.appearance.symbol, accessibilityDescription: status.title)
        {
            Image(nsImage: image)
        } else {
            Text(status.title)
        }
    }
}
