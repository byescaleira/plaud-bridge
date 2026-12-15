import AppKit
import SwiftUI

struct BridgeApp: App {
    fileprivate static var lock: InstanceLock?

    @NSApplicationDelegateAdaptor(BridgeDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra {
            BridgePanel(model: delegate.model)
        } label: {
            BridgeIcon(status: delegate.model.station.status)
        }
        .menuBarExtraStyle(.window)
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
    let model = PanelModel(
        station: .live(), login: LoginItem(), player: RecordingPlayer(), waveforms: Waveforms(),
        announcer: NoteAnnouncer(center: SystemNotices()))

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.login.registerOnce()
        guard BridgeApp.lock != nil else {
            model.station.block(
                Problem(
                    title: .notStarted, hint: MenuText.openItAgain.localized, remedy: nil))
            return
        }
        Task { await model.station.start() }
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
