import Foundation
import Observation

@Observable
final class BridgeStation {
    typealias Watch = @MainActor (@escaping @MainActor (WatchEvent) -> Void) async throws -> Void

    private let watch: Watch
    private let disconnect: @MainActor () async -> Void
    private let queue: DeliveryQueue?
    private let recordings: RecentRecordings?
    private let keepAwake: @MainActor (Bool) -> Void
    private let now: @MainActor () -> Date

    private(set) var recorder: RecorderState
    private(set) var recent: [RecentRecording] = []
    private(set) var folderIsUnreadable = false
    private(set) var isWaitingForOpenWhispr = false
    private var watchProblem: Problem?
    private var deliveryProblem: Problem?
    private var failedNotes = 0
    private var currentTime: Date

    @ObservationIgnored private var watching: Task<Void, Never>?
    @ObservationIgnored private var delivering: Task<Void, Never>?
    @ObservationIgnored private var round = 0
    @ObservationIgnored private var isAwake = false

    init(
        queue: DeliveryQueue?, recordings: RecentRecordings?, deliveryProblem: Problem? = nil,
        keepAwake: @escaping @MainActor (Bool) -> Void,
        now: @escaping @MainActor () -> Date = { .now },
        disconnect: @escaping @MainActor () async -> Void, watch: @escaping Watch
    ) {
        self.queue = queue
        self.recordings = recordings
        self.deliveryProblem = deliveryProblem
        self.keepAwake = keepAwake
        self.now = now
        self.disconnect = disconnect
        self.watch = watch
        recorder = .searching(since: now())
        currentTime = now()
    }

    var problem: Problem? { watchProblem ?? deliveryProblem }

    var status: MenuStatus {
        MenuStatus(
            recorder: recorder, problem: problem, failedNotes: failedNotes, now: currentTime)
    }

    var isReleased: Bool { recorder == .released }
    var canRelease: Bool { recorder != .released && recorder != .stopped }
    var canRetryNotes: Bool { queue != nil }

    func start() async {
        startWatching()
        startDelivering()
        await refresh()
    }

    func release() async {
        round += 1
        watchProblem = nil
        recorder = .released
        updateSleep()
        let previous = watching
        previous?.cancel()
        let closing = Task {
            await previous?.value
            await disconnect()
        }
        watching = closing
        await closing.value
    }

    func reconnect() {
        guard isReleased || recorder == .stopped else { return }
        startWatching()
    }

    func retry() {
        if watchProblem != nil { startWatching() }
        if let queue, deliveryProblem != nil {
            deliveryProblem = nil
            queue.repeatNotices()
            if delivering == nil { startDelivering() }
        }
    }

    func retry(_ recording: RecentRecording) async {
        queue?.retry(recording.file)
        await refresh()
    }

    func refresh() async {
        currentTime = now()
        failedNotes = queue?.abandoned.count ?? 0
        do {
            guard let recordings else { throw CocoaError(.fileReadUnknown) }
            recent = try await recordings.latest()
            folderIsUnreadable = false
        } catch {
            recent = []
            folderIsUnreadable = true
        }
    }

    func searchStarted() {
        if recorder == .bluetoothOff { search() }
    }

    func handle(_ event: DeliveryEvent) {
        switch event {
        case .waitingForApp:
            isWaitingForOpenWhispr = true
            deliveryProblem = nil
        case .refused(let reason):
            isWaitingForOpenWhispr = false
            deliveryProblem = Problem(BridgeError.openWhisprRefused(reason))
        case .transcribing: isWaitingForOpenWhispr = false
        case .interrupted: break
        case .found, .created, .withoutSpeech, .gaveUp:
            isWaitingForOpenWhispr = false
            deliveryProblem = nil
        case .listNotSaved:
            deliveryProblem = Problem(
                title: .unexpected, hint: MenuText.recordingsStillSaved.localized)
        }
        updateSleep()
        Task { await refresh() }
    }

    private func startWatching() {
        round += 1
        let current = round
        watchProblem = nil
        search()
        updateSleep()
        let previous = watching
        previous?.cancel()
        watching = Task {
            await previous?.value
            guard current == round else { return }
            await disconnect()
            guard current == round else { return }
            do {
                try await watch { event in
                    if current == self.round { self.handle(event) }
                }
            } catch is CancellationError {
                return
            } catch {
                await disconnect()
                guard current == round else { return }
                watchProblem = Problem(error)
                recorder = .stopped
                updateSleep()
            }
        }
    }

    private func startDelivering() {
        guard let queue else { return }
        delivering = Task {
            do {
                try await queue.run()
            } catch is CancellationError {
                return
            } catch {
                deliveryProblem = Problem(error)
                delivering = nil
            }
        }
    }

    private func handle(_ event: WatchEvent) {
        switch event {
        case .searching, .connectionLost: search()
        case .connected: recorder = .connected
        case .bluetoothOff: recorder = .bluetoothOff
        case .downloading(let position, let total):
            recorder = .downloading(position: position, total: total)
        case .downloadsFinished:
            recorder = .connected
            Task { await refresh() }
        case .recordingRefused(let error): watchProblem = Problem(error)
        }
        updateSleep()
    }

    private func search() {
        recorder = .searching(since: now())
        currentTime = now()
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(MenuStatus.patience))
            guard let self else { return }
            currentTime = now()
        }
    }

    private func updateSleep() {
        var isBusy = queue?.transcribing != nil
        if case .downloading = recorder { isBusy = true }
        guard isBusy != isAwake else { return }
        isAwake = isBusy
        keepAwake(isBusy)
    }
}
