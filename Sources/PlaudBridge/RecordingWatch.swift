import Foundation
import PlaudProtocol

struct RecordingWatch {
    var interval = Duration.seconds(3)
    var silenceLimit = Duration.seconds(120)
    let isConnected: @MainActor () -> Bool
    let connect: @MainActor () async throws -> Void
    let disconnect: @MainActor () async -> Void
    let list: @MainActor () async throws -> [Recording]
    let isSaved: @MainActor (Recording) -> Bool
    let download: @MainActor (Recording) async throws -> Void
    let report: @MainActor (String) -> Void

    func run() async throws {
        var previous: [Recording] = []
        var handled: Set<UInt32> = []
        var lastAnswer = ContinuousClock.now
        var wasConnected = false
        var isWaitingForBluetooth = false
        report("Waiting for the recorder. Press Control-C to stop.")
        while true {
            try Task.checkCancellation()
            do {
                if !isConnected() {
                    previous = []
                    try await connect()
                    wasConnected = true
                    isWaitingForBluetooth = false
                    lastAnswer = .now
                    report("Connected. New recordings will be saved as they appear.")
                }
                let recordings = try await list()
                let ready = recordings.reversed().filter {
                    previous.contains($0) && !handled.contains($0.sessionID) && !isSaved($0)
                }
                previous = recordings
                for recording in ready {
                    do {
                        try await download(recording)
                        handled.insert(recording.sessionID)
                    } catch let error as BridgeError where error.concernsOneRecording {
                        handled.insert(recording.sessionID)
                        report(error.message)
                    }
                }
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
                if !isWaitingForBluetooth {
                    report("Bluetooth is off. Waiting for it to come back.")
                }
                isWaitingForBluetooth = true
                wasConnected = false
                try await Task.sleep(for: interval)
            } catch let error as BridgeError
                where error.isRetryable || error == .downloadIncomplete
            {
                await disconnect()
                if wasConnected { report("Connection lost. Looking for the recorder again.") }
                wasConnected = false
                try await Task.sleep(for: interval)
            }
        }
    }
}
