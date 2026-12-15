import AppKit
import SwiftUI

struct BridgeApp: App {
    private static var lock: InstanceLock?

    @NSApplicationDelegateAdaptor(BridgeDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra {
            BridgeMenu(station: delegate.station, login: delegate.login)
        } label: {
            BridgeIcon(status: delegate.station.status)
        }
        .menuBarExtraStyle(.menu)
    }

    static func start() {
        do {
            lock = try InstanceLock()
        } catch BridgeError.alreadyRunning {
            exit(0)
        } catch {
            lock = nil
        }
        main()
    }
}

final class BridgeDelegate: NSObject, NSApplicationDelegate {
    let station = BridgeStation.live()
    let login = LoginItem()

    func applicationDidFinishLaunching(_ notification: Notification) {
        login.registerOnce()
        NotificationCenter.default.addObserver(
            self, selector: #selector(menuOpened),
            name: NSMenu.didBeginTrackingNotification, object: nil)
        Task { await station.start() }
    }

    @objc private func menuOpened() {
        login.refresh()
        Task { await station.refresh() }
    }
}

final class Wakefulness {
    private let running = ProcessInfo.processInfo.beginActivity(
        options: .userInitiatedAllowingIdleSystemSleep, reason: "Watching the recorder")
    private var working: (any NSObjectProtocol)?

    func keepAwake(_ isBusy: Bool) {
        if let working { ProcessInfo.processInfo.endActivity(working) }
        working =
            isBusy
            ? ProcessInfo.processInfo.beginActivity(
                options: .idleSystemSleepDisabled, reason: "Saving or transcribing a recording")
            : nil
    }
}

extension BridgeStation {
    static func live() -> BridgeStation {
        let link = RecorderLink()
        let wakefulness = Wakefulness()
        let log = try? DeliveryLog()
        let files = try? RecordingFiles()
        let queue = log.map { DeliveryQueue(client: OpenWhisprClient(), log: $0) }
        if let files { queue?.resume(from: files) }
        let station = BridgeStation(
            queue: queue,
            recordings: files.map { RecentRecordings(files: $0, log: log, queue: queue) },
            deliveryProblem: log == nil
                ? Problem(
                    title: .notesUnreadable, hint: MenuText.recordingsStillSaved.localized,
                    remedy: nil) : nil,
            keepAwake: wakefulness.keepAwake
        ) {
            await link.disconnect()
        } watch: { report in
            let files = try RecordingFiles()
            try await RecordingWatch(
                link: link, identity: IdentityStore().required(), files: files,
                saver: RecordingSaver(link: link, files: files) { _ in }, queue: queue,
                report: report
            ).run()
        }
        queue?.report = { [weak station] in station?.handle($0) }
        link.searchStarted = { [weak station] in station?.searchStarted() }
        return station
    }
}
