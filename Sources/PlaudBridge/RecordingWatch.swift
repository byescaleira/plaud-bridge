import Foundation
import PlaudProtocol

enum WatchEvent: Equatable {
    case searching
    case connected
    case connectionLost
    case bluetoothOff
    case downloading(position: Int, total: Int)
    case downloadProgress(Recording, Double)
    case downloadsFinished
    case recordingRefused(BridgeError)

    var terminalText: String? {
        switch self {
        case .searching: "Waiting for the recorder. Press Control-C to stop."
        case .connected: "Connected. New recordings will be saved as they appear."
        case .connectionLost: "Connection lost. Looking for the recorder again."
        case .bluetoothOff: "Bluetooth is off. Waiting for it to come back."
        case .downloading, .downloadProgress, .downloadsFinished: nil
        case .recordingRefused(let error): error.message
        }
    }
}

struct RecordingWatch {
    var interval = Duration.seconds(3)
    var silenceLimit = Duration.seconds(1_800)
    let isConnected: @MainActor () -> Bool
    let connect: @MainActor () async throws -> Void
    let disconnect: @MainActor () async -> Void
    let list: @MainActor () async throws -> [Recording]
    let isSaved: @MainActor (Recording) -> Bool
    let download:
        @MainActor (_ recording: Recording, _ progress: @MainActor (Double) -> Void) async throws ->
            Void
    let report: @MainActor (WatchEvent) -> Void

    func run() async throws {
        var previous: [Recording] = []
        var handled: Set<UInt32> = []
        var lastAnswer = ContinuousClock.now
        var wasConnected = false
        var isWaitingForBluetooth = false
        report(.searching)
        while true {
            try Task.checkCancellation()
            do {
                if !isConnected() {
                    previous = []
                    try await connect()
                    wasConnected = true
                    isWaitingForBluetooth = false
                    lastAnswer = .now
                    report(.connected)
                }
                let recordings = try await list()
                let ready = recordings.reversed().filter {
                    previous.contains($0) && !handled.contains($0.sessionID) && !isSaved($0)
                }
                previous = recordings
                for (index, recording) in ready.enumerated() {
                    report(.downloading(position: index + 1, total: ready.count))
                    do {
                        try await download(recording) {
                            report(.downloadProgress(recording, $0))
                        }
                        handled.insert(recording.sessionID)
                    } catch let error as BridgeError where error.concernsOneRecording {
                        handled.insert(recording.sessionID)
                        report(.recordingRefused(error))
                    }
                }
                if !ready.isEmpty { report(.downloadsFinished) }
                lastAnswer = .now
                try await Task.sleep(for: interval)
            } catch BridgeError.timedOut
                where isConnected() && lastAnswer.duration(to: .now) < silenceLimit
            {
                continue
            } catch BridgeError.recorderNotFound, BridgeError.anotherRecorder {
                continue
            } catch BridgeError.bluetoothUnavailable {
                await disconnect()
                if !isWaitingForBluetooth { report(.bluetoothOff) }
                isWaitingForBluetooth = true
                wasConnected = false
                try await Task.sleep(for: interval)
            } catch let error as BridgeError
                where error.isRetryable || error == .downloadIncomplete
            {
                await disconnect()
                if wasConnected { report(.connectionLost) }
                wasConnected = false
                try await Task.sleep(for: interval)
            }
        }
    }
}
