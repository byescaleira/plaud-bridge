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
    private let wait: @MainActor (Duration) async throws -> Void

    private(set) var recorder: RecorderState
    private(set) var recent: [RecentRecording] = []
    private(set) var folderIsUnreadable = false
    private(set) var isWaitingForOpenWhispr = false
    private(set) var isTranscribing = false
    private var watchProblem: Problem?
    private var deliveryProblem: Problem?
    private var failedNotes = 0
    private var isBlocked = false
    private var currentTime: Date

    @ObservationIgnored private var watching: Task<Void, Never>?
    @ObservationIgnored private var delivering: Task<Void, Never>?
    @ObservationIgnored private var round = 0
    @ObservationIgnored private var isAwake = false
    @ObservationIgnored private var reading = 0
    @ObservationIgnored private var patience: Task<Void, Never>?
    @ObservationIgnored private var announced: Problem?

    @ObservationIgnored var notify: @MainActor (Notice) -> Void = { _ in }

    init(
        queue: DeliveryQueue?, recordings: RecentRecordings?, deliveryProblem: Problem? = nil,
        keepAwake: @escaping @MainActor (Bool) -> Void,
        now: @escaping @MainActor () -> Date = { .now },
        wait: @escaping @MainActor (Duration) async throws -> Void = {
            try await Task.sleep(for: $0)
        },
        disconnect: @escaping @MainActor () async -> Void, watch: @escaping Watch
    ) {
        self.queue = queue
        self.recordings = recordings
        self.deliveryProblem = deliveryProblem
        self.keepAwake = keepAwake
        self.now = now
        self.wait = wait
        self.disconnect = disconnect
        self.watch = watch
        recorder = .searching(since: now())
        currentTime = now()
    }

    var problem: Problem? { watchProblem ?? deliveryProblem }

    var status: MenuStatus {
        MenuStatus(
            recorder: recorder, problem: problem, failedNotes: failedNotes,
            isTranscribing: isTranscribing, isWaitingForOpenWhispr: isWaitingForOpenWhispr,
            now: currentTime)
    }

    var isReleased: Bool { recorder == .released }
    var canRelease: Bool { recorder != .released && recorder != .stopped }
    var canRetryNotes: Bool { queue != nil && !isBlocked }
    var folder: URL? { recordings?.folder }

    var download: Download? {
        guard case .downloading(let download) = recorder else { return nil }
        return download
    }

    func start() async {
        startWatching()
        startDelivering()
        await refresh()
    }

    func block(_ problem: Problem) {
        isBlocked = true
        watchProblem = problem
        recorder = .stopped
    }

    func release() async {
        round += 1
        patience?.cancel()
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
        guard !isBlocked, isReleased || recorder == .stopped else { return }
        startWatching()
    }

    func retry() {
        guard !isBlocked else { return }
        if watchProblem != nil { startWatching() }
        guard let queue else { return }
        if deliveryProblem != nil {
            if queue.isEmpty { deliveryProblem = nil }
            queue.repeatNotices()
        }
        queue.retryAbandoned()
        resumeDelivering()
        Task { await refresh() }
    }

    func retry(_ recording: RecentRecording) async {
        guard !isBlocked else { return }
        queue?.retry(recording.file)
        resumeDelivering()
        await refresh()
    }

    func refresh() async {
        reading += 1
        let current = reading
        currentTime = now()
        do {
            guard let recordings else { throw CocoaError(.fileReadUnknown) }
            let latest = try await recordings.latest()
            guard current == reading else { return }
            recent = latest
            folderIsUnreadable = false
        } catch {
            guard current == reading else { return }
            recent = []
            folderIsUnreadable = true
        }
        failedNotes = queue?.abandoned.count ?? 0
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
        isTranscribing = queue?.transcribing != nil
        switch event {
        case .created(let name): Self.startedAt(name).map { notify(.note($0)) }
        case .gaveUp(let name): Self.startedAt(name).map { notify(.recordingWithoutNote($0)) }
        default: break
        }
        announceProblem()
        updateSleep()
        Task { await refresh() }
    }

    private func startWatching() {
        round += 1
        let current = round
        watchProblem = nil
        announceProblem()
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
                announceProblem()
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
                announceProblem()
            }
        }
    }

    private func handle(_ event: WatchEvent) {
        switch event {
        case .searching, .connectionLost: search()
        case .connected: recorder = .connected
        case .bluetoothOff: recorder = .bluetoothOff
        case .downloading(let position, let total):
            recorder = .downloading(Download(position: position, total: total))
            if position > 1 { Task { await refresh() } }
        case .downloadProgress(let recording, let fraction):
            guard var download else { return }
            download.startedAt = RecordingFiles.startedAt(recording)
            download.fraction = fraction
            recorder = .downloading(download)
        case .downloadsFinished:
            recorder = .connected
            Task { await refresh() }
        case .recordingRefused(let error):
            watchProblem = Problem(error)
            announceProblem()
        }
        updateSleep()
    }

    private func search() {
        recorder = .searching(since: now())
        currentTime = now()
        patience?.cancel()
        patience = Task { [weak self] in
            guard let wait = self?.wait,
                (try? await wait(.seconds(MenuStatus.patience))) != nil, let self
            else { return }
            currentTime = now()
        }
    }

    private func resumeDelivering() {
        if delivering == nil { startDelivering() } else { queue?.wake() }
    }

    private func announceProblem() {
        guard problem != announced else { return }
        announced = problem
        if let problem { notify(.problem(problem)) }
    }

    private static func startedAt(_ name: String) -> Date? {
        RecordingFiles.startedAt(URL(filePath: name))
    }

    private func updateSleep() {
        var isBusy = queue?.transcribing != nil
        if case .downloading = recorder { isBusy = true }
        guard isBusy != isAwake else { return }
        isAwake = isBusy
        keepAwake(isBusy)
    }
}
