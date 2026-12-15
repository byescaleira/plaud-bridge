import ServiceManagement
import SwiftUI

struct BridgePanel: View {
    let model: PanelModel

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss

    private var station: BridgeStation { model.station }

    var body: some View {
        let header = model.header
        VStack(spacing: 0) {
            GlobeView(
                shape: header.shape, tone: header.tone, isMoving: model.isOpen && !reduceMotion)
            top(header)
            recordings
            Divider().padding(.horizontal, 14)
            footer
        }
        .frame(width: GlobeView.size.width)
        .background {
            Button(MenuText.close.localized) { dismiss() }
                .keyboardShortcut(.cancelAction)
                .opacity(0)
                .accessibilityHidden(true)
        }
        .background(WindowWatcher { open in Task { await model.setOpen(open) } })
        .onChange(of: header.title) { _, title in
            if model.isOpen { AccessibilityNotification.Announcement(title).post() }
        }
        .onChange(of: station.recent.map(\.file)) { _, files in
            if model.isOpen { model.waveforms.load(files) }
        }
    }

    private func top(_ header: PanelHeader) -> some View {
        VStack(spacing: 3) {
            Text(header.title)
                .font(.title2.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            Text(header.hint ?? " ")
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .accessibilityHidden(header.hint == nil)
            if let action = header.action {
                Button(action.title.localized) { model.perform(action) }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.capsule)
                    .padding(.top, 8)
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
    }

    @ViewBuilder private var recordings: some View {
        if let download = station.download, let startedAt = download.startedAt {
            ArrivingRow(startedAt: startedAt, fraction: download.fraction)
        }
        ForEach(model.recordings) { recording in
            RecordingRow(
                recording: recording, waveform: model.waveforms.ready[recording.file],
                player: model.player,
                retry: recording.note == .missing && station.canRetryNotes
                    ? { Task { await station.retry(recording) } } : nil)
        }
        if station.folderIsUnreadable {
            notice(.folderUnreadable)
        } else if station.recent.isEmpty, station.download == nil {
            notice(.noRecordings)
        }
    }

    private func notice(_ text: MenuText) -> some View {
        Text(text.localized).foregroundStyle(.secondary).padding(.vertical, 16)
    }

    private var footer: some View {
        HStack {
            if let folder = station.folder, !station.recent.isEmpty {
                Button(MenuText.seeAll.localized) { NSWorkspace.shared.open(folder) }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.capsule)
            }
            Spacer()
            settings
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    private var settings: some View {
        Menu {
            if station.isReleased {
                Button(MenuText.reconnect.localized) { station.reconnect() }
            } else if station.canRelease {
                Button(MenuText.release.localized) { Task { await station.release() } }
            }
            Button(MenuText.openOpenWhispr.localized) { SystemPlaces.openOpenWhispr() }
            Divider()
            if model.login.isAvailable {
                Toggle(
                    MenuText.openAtLogin.localized,
                    isOn: Binding {
                        model.login.isEnabled
                    } set: {
                        model.login.setEnabled($0)
                    })
                if model.login.needsApproval {
                    Button(MenuText.approveLogin.localized) {
                        SMAppService.openSystemSettingsLoginItems()
                    }
                }
            }
            if model.announcer.isDenied {
                Button(MenuText.noticesOff.localized) { SystemPlaces.openNotifications() }
            }
            Divider()
            Button(MenuText.quit.localized) { NSApplication.shared.terminate(nil) }
                .keyboardShortcut("q")
        } label: {
            Label(MenuText.settings.localized, systemImage: "ellipsis").labelStyle(.iconOnly)
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .fixedSize()
    }
}

private struct WindowWatcher: NSViewRepresentable {
    let changed: @MainActor (Bool) -> Void

    func makeNSView(context: Context) -> Watcher { Watcher(changed: changed) }
    func updateNSView(_ view: Watcher, context: Context) {}

    final class Watcher: NSView {
        private let changed: @MainActor (Bool) -> Void

        init(changed: @escaping @MainActor (Bool) -> Void) {
            self.changed = changed
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            NotificationCenter.default.removeObserver(self)
            guard let window else { return changed(false) }
            NotificationCenter.default.addObserver(
                self, selector: #selector(visibilityChanged),
                name: NSWindow.didChangeOcclusionStateNotification, object: window)
            visibilityChanged()
        }

        @objc private func visibilityChanged() {
            changed(window?.occlusionState.contains(.visible) == true)
        }
    }
}
