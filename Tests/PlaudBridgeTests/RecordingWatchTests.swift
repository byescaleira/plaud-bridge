import Foundation
import PlaudProtocol
import Testing

@testable import plaud_bridge

private final class FakeRecorder {
    var isConnected = false
    var connections: [Result<Void, BridgeError>] = []
    var lists: [Result<[Recording], BridgeError>] = []
    var downloads: [UInt32: BridgeError] = [:]
    var saved: Set<UInt32> = []
    var forgetsSavedFiles = false
    var events: [String] = []
    var seen: [WatchEvent] = []
    var progress: [String] = []
    var messages: [String] { seen.compactMap(\.terminalText) }

    func connect() throws {
        events.append("connect")
        if !connections.isEmpty { try connections.removeFirst().get() }
        isConnected = true
    }

    func list() throws -> [Recording] {
        guard !lists.isEmpty else { throw CancellationError() }
        return try lists.removeFirst().get()
    }

    func download(_ recording: Recording) throws {
        events.append("download \(recording.sessionID)")
        if let error = downloads[recording.sessionID] { throw error }
        if !forgetsSavedFiles { saved.insert(recording.sessionID) }
    }
}

struct RecordingWatchTests {
    private let recorder = FakeRecorder()
    private let older = Recording(sessionID: 1, byteCount: 10)
    private let newer = Recording(sessionID: 2, byteCount: 20)

    private func run(silenceLimit: Duration = .seconds(60)) async throws {
        try await RecordingWatch(interval: .zero, silenceLimit: silenceLimit) {
            recorder.isConnected
        } connect: {
            try recorder.connect()
        } disconnect: {
            recorder.events.append("disconnect")
            recorder.isConnected = false
        } list: {
            try recorder.list()
        } isSaved: {
            recorder.saved.contains($0.sessionID)
        } download: {
            $1(0.5)
            try recorder.download($0)
        } report: {
            if case .downloadProgress(let recording, let fraction) = $0 {
                recorder.progress.append("\(recording.sessionID) \(fraction)")
            } else {
                recorder.seen.append($0)
            }
        }.run()
    }

    @Test func savesEachNewRecordingOnceOldestFirst() async {
        recorder.lists = Array(repeating: .success([newer, older]), count: 4)
        await #expect(throws: CancellationError.self) { try await run() }
        #expect(recorder.events == ["connect", "download 1", "download 2"])
        #expect(recorder.progress == ["1 0.5", "2 0.5"])
    }

    @Test func leavesSavedRecordingsAlone() async {
        recorder.saved = [1]
        recorder.lists = Array(repeating: .success([older]), count: 3)
        await #expect(throws: CancellationError.self) { try await run() }
        #expect(recorder.events == ["connect"])
    }

    @Test func doesNotSaveAgainAFileThatWasMovedAway() async {
        recorder.forgetsSavedFiles = true
        recorder.lists = Array(repeating: .success([older]), count: 5)
        await #expect(throws: CancellationError.self) { try await run() }
        #expect(recorder.events == ["connect", "download 1"])
    }

    @Test func remembersABadRecordingAfterReconnecting() async {
        recorder.downloads = [1: .unreadableAudio("x")]
        recorder.lists = [
            .success([older]), .success([older]), .failure(.disconnected), .success([older]),
            .success([older]),
        ]
        await #expect(throws: CancellationError.self) { try await run() }
        #expect(recorder.events == ["connect", "download 1", "disconnect", "connect"])
    }

    @Test func waitsUntilTheSizeStopsChanging() async {
        let growing = Recording(sessionID: 1, byteCount: 5)
        recorder.lists = [.success([growing]), .success([older])]
        await #expect(throws: CancellationError.self) { try await run() }
        #expect(recorder.events == ["connect"])
    }

    @Test func staysConnectedWhileTheRecorderIsSilent() async {
        recorder.lists = [
            .success([]), .failure(.timedOut), .failure(.timedOut), .success([older]),
            .success([older]),
        ]
        await #expect(throws: CancellationError.self) { try await run() }
        #expect(recorder.events == ["connect", "download 1"])
    }

    @Test func reconnectsAfterTooMuchSilence() async {
        recorder.lists = [.success([]), .failure(.timedOut)]
        await #expect(throws: CancellationError.self) { try await run(silenceLimit: .zero) }
        #expect(recorder.events == ["connect", "disconnect", "connect"])
    }

    @Test func keepsLookingUntilTheRecorderAppears() async {
        recorder.connections = [
            .failure(.recorderNotFound), .failure(.anotherRecorder), .failure(.unlockTimedOut),
        ]
        recorder.lists = [.success([])]
        await #expect(throws: CancellationError.self) { try await run() }
        #expect(
            recorder.events == ["connect", "connect", "connect", "disconnect", "connect"])
    }

    @Test(arguments: [
        BridgeError.unsupportedProtocol(30), .accountRefused(1), .recorderNotBound,
        .bluetoothDenied,
    ])
    func stopsWhenWaitingCannotHelp(_ error: BridgeError) async {
        recorder.connections = [.failure(error)]
        await #expect(throws: error) { try await run() }
        #expect(recorder.events == ["connect"])
    }

    @Test func waitsWhileBluetoothIsOffAndSaysItOnce() async {
        recorder.connections = [
            .success(()), .failure(.bluetoothUnavailable), .failure(.bluetoothUnavailable),
            .failure(.recorderNotFound), .failure(.bluetoothUnavailable),
        ]
        recorder.lists = [
            .success([]), .failure(.bluetoothUnavailable), .success([older]), .success([older]),
        ]
        await #expect(throws: CancellationError.self) { try await run() }
        #expect(recorder.saved == [1])
        #expect(
            recorder.messages == [
                "Waiting for the recorder. Press Control-C to stop.",
                "Connected. New recordings will be saved as they appear.",
                "Bluetooth is off. Waiting for it to come back.",
                "Connected. New recordings will be saved as they appear.",
            ])
    }

    @Test func triesABadRecordingOnceAndSavesTheOthers() async {
        recorder.downloads = [1: .unreadableAudio("x")]
        recorder.lists = Array(repeating: .success([newer, older]), count: 4)
        await #expect(throws: CancellationError.self) { try await run() }
        #expect(recorder.events == ["connect", "download 1", "download 2"])
    }

    @Test func reconnectsAndContinuesAnIncompleteDownload() async {
        recorder.downloads = [1: .downloadIncomplete]
        recorder.lists = Array(repeating: .success([older]), count: 4)
        await #expect(throws: CancellationError.self) { try await run() }
        #expect(
            recorder.events == [
                "connect", "download 1", "disconnect", "connect", "download 1", "disconnect",
                "connect",
            ])
    }

    @Test func reportsTheProgressOfSeveralDownloads() async {
        recorder.downloads = [1: .unreadableAudio("x")]
        recorder.lists = Array(repeating: .success([newer, older]), count: 3)
        await #expect(throws: CancellationError.self) { try await run() }
        #expect(
            recorder.seen == [
                .searching, .connected, .downloading(position: 1, total: 2),
                .recordingRefused(.unreadableAudio("x")), .downloading(position: 2, total: 2),
                .downloadsFinished,
            ])
    }

    @Test func waitsThirtyMinutesBeforeGivingUpOnASilentRecorder() {
        let watch = RecordingWatch {
            true
        } connect: {
        } disconnect: {
        } list: {
            []
        } isSaved: { _ in
            true
        } download: { _, _ in
        } report: { _ in
        }
        #expect(watch.silenceLimit == .seconds(1_800))
        #expect(watch.interval == .seconds(3))
    }
}
