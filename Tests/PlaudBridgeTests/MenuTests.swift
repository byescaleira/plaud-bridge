import AppKit
import Fixtures
import Foundation
import PlaudProtocol
import ServiceManagement
import Testing

@testable import plaud_bridge

private nonisolated let start = Date(timeIntervalSince1970: 1_000)

private nonisolated func percent(_ fraction: Double) -> String {
    fraction.formatted(.percent.precision(.fractionLength(0)))
}

struct MenuStatusTests {
    private func status(
        _ recorder: RecorderState, problem: Problem? = nil, failedNotes: Int = 0,
        isTranscribing: Bool = false, isWaiting: Bool = false, after seconds: TimeInterval = 0
    ) -> MenuStatus {
        MenuStatus(
            recorder: recorder, problem: problem, failedNotes: failedNotes,
            isTranscribing: isTranscribing, isWaitingForOpenWhispr: isWaiting,
            now: start + seconds)
    }

    @Test(arguments: [
        (
            RecorderState.connected, MenuStatus.Appearance.connected, "Ready to listen",
            "Recorder connected", MenuStatus.Action.release
        ),
        (
            .searching(since: start), .searching, "Looking for the recorder",
            "Keep your Plaud nearby", .release
        ),
        (
            .bluetoothOff, .bluetoothOff, "Bluetooth is off", "Turn on Bluetooth to continue",
            .turnOnBluetooth
        ),
        (
            .downloading(Download(position: 1, total: 1, fraction: 0.63)), .downloading,
            "A recording arrived", "Downloading, \(percent(0.63))", .release
        ),
        (
            .downloading(Download(position: 1, total: 2)), .downloading, "A recording arrived",
            "Downloading 1 of 2, \(percent(0))", .release
        ),
        (
            .released, .released, "Recorder released", "The Plaud app can use it now",
            .reconnect
        ),
    ])
    func showsEachRecorderState(
        _ recorder: RecorderState, _ appearance: MenuStatus.Appearance, _ title: String,
        _ hint: String, _ action: MenuStatus.Action
    ) {
        let status = status(recorder)
        #expect(status.appearance == appearance)
        #expect(status.title == title)
        #expect(status.hint == hint)
        #expect(status.action == action)
    }

    @Test func suggestsThePhoneAfterTwoMinutesOfSearching() {
        let searching = RecorderState.searching(since: start)
        #expect(status(searching, after: 119).hint == "Keep your Plaud nearby")
        #expect(
            status(searching, after: 120).hint == "The Plaud app on your phone may be using it")
        #expect(status(.connected, after: 120).hint == "Recorder connected")
    }

    @Test func transcribingComesAfterDownloadingAndReleased() {
        let download = RecorderState.downloading(Download(position: 1, total: 1))
        #expect(status(download, isTranscribing: true).appearance == .downloading)
        #expect(status(.released, isTranscribing: true).appearance == .released)
        for recorder in [RecorderState.bluetoothOff, .searching(since: start), .connected] {
            let status = status(recorder, isTranscribing: true)
            #expect(status.appearance == .transcribing)
            #expect(status.title == "Turning into text")
        }
    }

    @Test func offersOpenWhisprWhileARecordingWaitsForIt() {
        let waiting = status(.connected, isWaiting: true)
        #expect(waiting.appearance == .connected)
        #expect(waiting.hint == "Waiting for OpenWhispr")
        #expect(waiting.action == .openOpenWhispr)
        #expect(status(.released, isWaiting: true).action == .reconnect)
        #expect(status(.bluetoothOff, isWaiting: true).action == .turnOnBluetooth)
    }

    @Test(arguments: [
        RecorderState.connected, .released, .downloading(Download(position: 1, total: 1)),
        .bluetoothOff,
    ])
    func attentionComesFirst(_ recorder: RecorderState) {
        let failed = status(recorder, failedNotes: 1)
        #expect(failed.appearance == .attention)
        #expect(failed.title == "A recording has no note yet")
        #expect(failed.action == .retry)
        let problem = status(recorder, problem: Problem(BridgeError.noIdentity), failedNotes: 1)
        #expect(problem.appearance == .attention)
        #expect(problem.title == "Sign in to Plaud is missing")
        #expect(problem.hint?.contains("scripts/run.sh identity --synced") == true)
    }

    @Test func aProblemWithoutRemedyOnlyOffersTheRelease() {
        let problem = Problem(title: .notesUnreadable, remedy: nil)
        #expect(status(.connected, problem: problem).action == .release)
        #expect(status(.stopped, problem: problem).action == nil)
        #expect(
            status(.stopped, problem: Problem(BridgeError.bluetoothDenied)).action
                == .allowBluetooth)
    }

    @Test(arguments: [
        (BridgeError.bluetoothDenied, MenuText.allowBluetooth),
        (.accountRefused(1), .accountRefused), (.recorderNotBound, .accountRefused),
        (.unsupportedProtocol(30), .recorderNotSupported), (.newerSession, .recorderNotSupported),
        (.keychain(-128), .keychainRefused), (.unreadableAudio("x"), .recordingRefused),
        (.openWhisprNotSupported, .openWhisprNotSupported), (.usage, .unexpected),
    ])
    func explainsEachProblem(_ error: BridgeError, _ title: MenuText) {
        let problem = Problem(error)
        #expect(problem.title == title)
        #expect(
            problem.remedy == (error == .bluetoothDenied ? .bluetoothSettings : .retry))
    }

    @Test func everyStateHasItsOwnIcon() {
        let all = MenuStatus.Appearance.allCases.map(BridgeIcon.dots)
        for (index, dots) in all.enumerated() {
            #expect(dots.count >= 12)
            #expect(
                dots.allSatisfy { abs($0.x) + $0.radius <= 9.6 && abs($0.y) + $0.radius <= 9.6 })
            #expect(!all[..<index].contains(dots))
        }
        let image = BridgeIcon.image(.attention, description: "Something went wrong")
        #expect(image.isTemplate)
        #expect(image.accessibilityDescription == "Something went wrong")
    }
}

struct MenuTextTests {
    private func strings(_ language: String) throws -> [String: String] {
        let file = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../../App/\(language).lproj/Localizable.strings").standardized
        let content = try PropertyListSerialization.propertyList(
            from: Data(contentsOf: file), format: nil)
        return try #require(content as? [String: String])
    }

    @Test func bothLanguagesHaveEveryText() throws {
        let used = Set(MenuText.allCases.map(\.rawValue))
        let english = try strings("en")
        let portuguese = try strings("pt-BR")
        #expect(Set(english.keys) == used)
        #expect(Set(portuguese.keys) == used)
        #expect(english.allSatisfy { $0.key == $0.value })
        #expect(portuguese.values.allSatisfy { !$0.isEmpty })
    }

    @Test func numbersFitBothLanguages() throws {
        let key = MenuText.downloadingMany.rawValue
        let format = try #require(try strings("pt-BR")[key])
        #expect(String(format: format, 1, 2, "63%") == "Baixando 1 de 2, 63%")
        #expect(String(format: key, 1, 2, "63%") == "Downloading 1 of 2, 63%")
    }
}

struct LaunchModeTests {
    @Test func opensTheMenuOnlyWithoutACommandOrATerminal() {
        #expect(LaunchMode(arguments: [], environment: [:], isTerminal: false) == .menuBar)
        #expect(LaunchMode(arguments: [], environment: [:], isTerminal: true) == .command([]))
        #expect(
            LaunchMode(
                arguments: [], environment: ["PLAUD_BRIDGE_EXIT_FILE": "/x"], isTerminal: false)
                == .command([]))
        #expect(
            LaunchMode(arguments: ["watch"], environment: [:], isTerminal: false)
                == .command(["watch"]))
    }
}

private final class FakeLoginService: LoginService {
    var status = SMAppService.Status.notRegistered
    var registeredStatus = SMAppService.Status.enabled
    var registrations = 0

    func register() throws {
        registrations += 1
        status = registeredStatus
        if registeredStatus != .enabled { throw CocoaError(.featureUnsupported) }
    }

    func unregister() throws { status = .notRegistered }
}

final class LoginItemTests {
    private let service = FakeLoginService()
    private let suite = "plaud-bridge-tests-\(UUID().uuidString)"
    private let defaults: UserDefaults

    init() throws {
        defaults = try #require(UserDefaults(suiteName: suite))
    }

    deinit {
        UserDefaults.standard.removePersistentDomain(forName: suite)
    }

    private func item(_ path: String = "/Applications/plaud-bridge.app") -> LoginItem {
        LoginItem(service: service, defaults: defaults, path: path)
    }

    @Test func registersOnceAndRespectsTurningItOff() {
        let first = item()
        first.registerOnce()
        #expect(first.isEnabled)
        first.setEnabled(false)
        let second = item()
        second.registerOnce()
        #expect(!second.isEnabled)
        #expect(service.registrations == 1)
    }

    @Test func respectsTurningItOffInSystemSettings() {
        item().registerOnce()
        service.status = .requiresApproval
        let next = item()
        next.registerOnce()
        #expect(service.registrations == 1)
        #expect(next.needsApproval)
        #expect(!next.isEnabled)
    }

    @Test func triesAgainNextTimeWhenTheRegistrationFails() {
        service.registeredStatus = .notFound
        item().registerOnce()
        service.registeredStatus = .enabled
        let next = item()
        next.registerOnce()
        #expect(next.isEnabled)
    }

    @Test func onlyTheInstalledCopyRegisters() {
        let copy = item("/tmp/plaud-bridge.app")
        copy.registerOnce()
        #expect(!copy.isAvailable)
        #expect(service.registrations == 0)
    }
}

final class BridgeStationTests {
    private let root = FileManager.default.temporaryDirectory
        .appending(path: UUID().uuidString, directoryHint: .isDirectory)
    private let app = FakeOpenWhispr()
    private let name = "2026-01-02 03.04.05.ogg"
    private var events: [String] = []
    private var awake: [Bool] = []
    private var watches = 0
    private var notices: [Notice] = []
    private var send: @MainActor (WatchEvent) -> Void = { _ in }
    private var watchErrors: [any Error] = []
    private var current = start

    init() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: root)
    }

    private var folder: URL { root.appending(path: "Plaud", directoryHint: .isDirectory) }

    private func save(_ name: String) throws -> URL {
        let file = folder.appending(path: name, directoryHint: .notDirectory)
        try oggFixture().write(to: file)
        return file
    }

    private func station(
        interval: Duration = .milliseconds(2)
    ) throws -> (BridgeStation, DeliveryQueue, DeliveryLog) {
        let log = try DeliveryLog(folder: root.appending(path: "support"))
        let files = try RecordingFiles(support: root.appending(path: "parts"), music: root)
        let queue = DeliveryQueue(
            client: app.client, log: log, interval: interval, retryDelay: .zero)
        let station = BridgeStation(
            queue: queue, recordings: RecentRecordings(files: files, log: log, queue: queue),
            keepAwake: { self.awake.append($0) }, now: { self.current },
            disconnect: { self.events.append("disconnect") },
            watch: { send in
                self.watches += 1
                self.send = send
                self.events.append("watch")
                if !self.watchErrors.isEmpty { throw self.watchErrors.removeFirst() }
                send(.searching)
                defer { self.events.append("stopped") }
                try await Task.sleep(for: .seconds(60))
            })
        queue.report = { [weak station] in station?.handle($0) }
        station.notify = { self.notices.append($0) }
        return (station, queue, log)
    }

    private func settle(until condition: () -> Bool) async throws {
        for _ in 0..<2_000 where !condition() { try await Task.sleep(for: .milliseconds(1)) }
        #expect(condition())
    }

    @Test func followsTheRecorder() async throws {
        let (station, _, _) = try station()
        await station.start()
        try await settle { watches == 1 }
        #expect(station.recorder == .searching(since: start))
        send(.connected)
        #expect(station.status.appearance == .connected)
        send(.downloading(position: 1, total: 2))
        #expect(station.download == Download(position: 1, total: 2))
        let recording = Recording(sessionID: 1_700_000_000, byteCount: 10)
        send(.downloadProgress(recording, 0.5))
        #expect(station.download?.fraction == 0.5)
        #expect(station.download?.startedAt == RecordingFiles.startedAt(recording))
        send(.downloadsFinished)
        #expect(station.recorder == .connected)
        send(.downloadProgress(recording, 0.6))
        #expect(station.download == nil)
        send(.bluetoothOff)
        #expect(station.recorder == .bluetoothOff)
        current = start + 10
        station.searchStarted()
        #expect(station.recorder == .searching(since: start + 10))
        await station.release()
    }

    @Test func releasesAndReconnects() async throws {
        let (station, _, _) = try station()
        await station.start()
        try await settle { watches == 1 }
        send(.connected)
        events = []
        await station.release()
        #expect(events == ["stopped", "disconnect"])
        #expect(station.isReleased)
        send(.connected)
        #expect(station.isReleased)
        station.reconnect()
        #expect(!station.isReleased)
        try await settle { watches == 2 }
        send(.connected)
        #expect(station.recorder == .connected)
        await station.release()
    }

    @Test func releasingWhileItReconnectsNeverStartsAnotherSearch() async throws {
        let (station, _, _) = try station()
        await station.start()
        try await settle { watches == 1 }
        await station.release()
        station.reconnect()
        await station.release()
        try await Task.sleep(for: .milliseconds(20))
        #expect(watches == 1)
        #expect(station.isReleased)
    }

    @Test func anErrorStaysVisibleAndCanBeRetried() async throws {
        watchErrors = [BridgeError.accountRefused(1)]
        let (station, _, _) = try station()
        await station.start()
        try await settle { station.recorder == .stopped }
        #expect(station.status.appearance == .attention)
        #expect(station.status.title == "The recorder refused this account")
        #expect(!station.canRelease)
        station.retry()
        try await settle { watches == 2 }
        #expect(station.problem == nil)
        #expect(station.status.appearance == .searching)
        await station.release()
    }

    @Test func aRefusedRecordingCanBeTriedAgain() async throws {
        let (station, _, _) = try station()
        await station.start()
        try await settle { watches == 1 }
        send(.connected)
        send(.recordingRefused(.unreadableAudio("x")))
        #expect(station.status.title == "A recording could not be downloaded")
        #expect(station.recorder == .connected)
        station.retry()
        try await settle { watches == 2 }
        #expect(station.problem == nil)
        await station.release()
    }

    @Test func keepsTheMacAwakeOnlyWhileWorking() async throws {
        let (station, queue, _) = try station()
        await station.start()
        try await settle { watches == 1 }
        send(.connected)
        #expect(awake.isEmpty)
        send(.downloading(position: 1, total: 1))
        send(.downloadsFinished)
        #expect(awake == [true, false])
        queue.add(try save(name))
        try await settle { app.notes.count == 1 && awake.count == 4 }
        #expect(awake == [true, false, true, false])
        app.transcripts = [refusal(400, "Choose one.")]
        queue.add(try save("2026-01-03 03.04.05.ogg"))
        try await settle { app.notes.count == 2 && awake.count == 8 }
        #expect(awake.last == false)
        await station.release()
        #expect(awake.last == false)
    }

    @Test func releasingDuringADownloadLetsTheMacSleep() async throws {
        let (station, _, _) = try station()
        await station.start()
        try await settle { watches == 1 }
        send(.downloading(position: 1, total: 1))
        await station.release()
        #expect(awake == [true, false])
    }

    @Test func waitsForOpenWhisprWithoutAskingForAttention() async throws {
        app.isOpen = false
        let (station, queue, _) = try station()
        queue.add(try save(name))
        await station.start()
        try await settle { station.isWaitingForOpenWhispr && station.recent.count == 1 }
        #expect(station.recent.first?.note == .waitingForOpenWhispr)
        #expect(station.status.appearance == .searching)
        app.isOpen = true
        try await settle { station.recent.first?.note == .created }
        #expect(!station.isWaitingForOpenWhispr)
        await station.release()
    }

    @Test func repeatsTheAdviceOfOpenWhisprUntilItIsSolved() async throws {
        app.transcripts = Array(repeating: refusal(400, "Choose one."), count: 400)
        let (station, queue, _) = try station()
        queue.add(try save(name))
        await station.start()
        try await settle { station.problem?.hint == "Choose one." }
        let before = app.transcribedFiles.count
        try await settle { app.transcribedFiles.count > before + 2 }
        #expect(station.problem?.title == .openWhisprNeedsYou)
        station.retry()
        #expect(station.problem?.hint == "Choose one.")
        #expect(notices == [.problem(Problem(BridgeError.openWhisprRefused("Choose one.")))])
        app.transcripts = []
        try await settle { station.problem == nil && app.notes.count == 1 }
        await station.release()
    }

    @Test func aRecordingWithoutNoteCanBeTriedAgain() async throws {
        app.transcripts = Array(repeating: refusal(500, "broken"), count: 3)
        let (station, queue, _) = try station()
        queue.add(try save(name))
        await station.start()
        try await settle { station.recent.first?.note == .missing }
        #expect(station.status.appearance == .attention)
        #expect(station.status.title == "A recording has no note yet")
        let startedAt = try #require(RecordingFiles.startedAt(folder.appending(path: name)))
        #expect(notices == [.recordingWithoutNote(startedAt)])
        let recording = try #require(station.recent.first)
        await station.retry(recording)
        try await settle { station.recent.first?.note == .created }
        #expect(station.status.appearance == .searching)
        #expect(app.notes.count == 1)
        #expect(notices.last == .note(startedAt))
        await station.release()
    }

    @Test func tryAgainDoesNotWaitForTheNextRound() async throws {
        app.transcripts = [refusal(400, "Choose one.")]
        let (station, queue, _) = try station(interval: .seconds(60))
        queue.add(try save(name))
        await station.start()
        try await settle { station.problem != nil }
        station.retry()
        try await settle { app.notes.count == 1 && station.problem == nil }
        await station.release()
    }

    @Test func tryAgainCoversEveryRecordingWithoutNote() async throws {
        app.transcripts = Array(repeating: refusal(500, "broken"), count: 6)
        let (station, queue, _) = try station()
        queue.add(try save(name))
        queue.add(try save("2026-01-03 03.04.05.ogg"))
        await station.start()
        try await settle { queue.abandoned.count == 2 && station.status.action == .retry }
        station.retry()
        try await settle { app.notes.count == 2 && station.status.appearance == .searching }
        await station.release()
    }

    @Test func tryingOneRecordingAgainRestartsAStoppedQueue() async throws {
        app.rawAnswer = Data("[]".utf8)
        let (station, queue, _) = try station()
        queue.add(try save(name))
        await station.start()
        try await settle { station.problem?.title == .openWhisprNotSupported }
        app.rawAnswer = nil
        await station.refresh()
        await station.retry(try #require(station.recent.first))
        try await settle { app.notes.count == 1 && station.problem == nil }
        await station.release()
    }

    @Test func theLastReadingRequestedWins() async throws {
        let files = try RecordingFiles(support: root.appending(path: "parts"), music: root)
        let old = try save(name)
        var slow: CheckedContinuation<Void, Never>?
        let recordings = RecentRecordings(files: files, log: nil, queue: nil) { file in
            if file.lastPathComponent == self.name {
                await withCheckedContinuation { slow = $0 }
            }
            return 1
        }
        let station = BridgeStation(
            queue: nil, recordings: recordings, keepAwake: { _ in }, disconnect: {},
            watch: { _ in })
        let first = Task { await station.refresh() }
        try await settle { slow != nil }
        try FileManager.default.removeItem(at: old)
        let new = try save("2026-01-03 03.04.05.ogg")
        await station.refresh()
        slow?.resume()
        await first.value
        #expect(station.recent.map(\.file.lastPathComponent) == [new.lastPathComponent])
    }

    @Test func keepsOneWaitForTheHintAndReleasingEndsIt() async throws {
        var waits = 0
        var started = 0
        let station = BridgeStation(
            queue: nil, recordings: nil, keepAwake: { _ in },
            wait: { _ in
                started += 1
                waits += 1
                defer { waits -= 1 }
                try await Task.sleep(for: .seconds(60))
            }, disconnect: {},
            watch: { send in
                for _ in 0..<5 { send(.connectionLost) }
                try await Task.sleep(for: .seconds(60))
            })
        await station.start()
        try await settle { started == 6 && waits == 1 }
        await station.release()
        try await settle { waits == 0 }
    }

    @Test func aBlockedProgramNeverWatches() async throws {
        let (station, _, _) = try station()
        station.block(Problem(title: .notStarted, remedy: nil))
        _ = try save(name)
        await station.refresh()
        await station.retry(try #require(station.recent.first))
        station.retry()
        station.reconnect()
        try await Task.sleep(for: .milliseconds(20))
        #expect(watches == 0)
        #expect(app.notes.isEmpty)
        #expect(app.transcribedFiles.isEmpty)
        #expect(!station.canRetryNotes)
        #expect(station.status.appearance == .attention)
        #expect(station.status.action == nil)
        #expect(!station.canRelease)
    }

    @Test func deliveriesContinueWhileTheRecorderIsReleased() async throws {
        let (station, queue, _) = try station()
        await station.start()
        await station.release()
        queue.add(try save(name))
        try await settle { app.notes.count == 1 }
        #expect(station.isReleased)
    }

    @Test func listsTheFiveNewestRecordings() async throws {
        let (station, _, log) = try station()
        for day in 1...6 { _ = try save("2026-01-0\(day) 03.04.05.ogg") }
        _ = try save("notes.ogg")
        try log.markDelivered("2026-01-06 03.04.05.ogg", noteID: 1)
        try log.markWithoutSpeech("2026-01-05 03.04.05.ogg")
        await station.refresh()
        #expect(
            station.recent.map { $0.file.lastPathComponent.prefix(10) } == [
                "2026-01-06", "2026-01-05", "2026-01-04", "2026-01-03", "2026-01-02",
            ])
        #expect(
            station.recent.map(\.note) == [
                .created, .withoutSpeech, .missing, .missing, .missing,
            ])
        #expect(station.recent.first?.length == 3)
        #expect(station.status.appearance == .searching)
        #expect(station.recent.first?.detail == "\(RecordingText.duration(3)) · Note created")
    }

    @Test func saysWhenTheFolderIsEmptyOrUnreadable() async throws {
        let (station, _, _) = try station()
        await station.refresh()
        #expect(station.recent.isEmpty)
        #expect(!station.folderIsUnreadable)
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: folder.path)
        await station.refresh()
        #expect(station.folderIsUnreadable)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o700], ofItemAtPath: folder.path)
        await station.refresh()
        #expect(!station.folderIsUnreadable)
    }
}
