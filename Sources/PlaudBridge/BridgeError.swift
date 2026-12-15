enum BridgeError: Error, Equatable {
    case usage
    case recorderNotFound
    case unsupportedProtocol(Int)
    case syncFirst
    case signInCancelled
    case accountRefused(Int)
    case downloadIncomplete
    case bluetoothUnavailable
    case bluetoothDenied
    case timedOut
    case connectionTimedOut
    case unlockTimedOut
    case disconnected
    case interrupted
    case recorderNotBound
    case newerSession
    case noIdentity
    case anotherRecorder
    case severalRecorders
    case alreadyRunning
    case offline
    case noSuchRecording
    case downloadRefused(Int)
    case keychain(Int)
    case keysAlreadyRequested
    case accountRequest(String)
    case unreadableAudio(String)
    case openWhisprNotOpen
    case openWhisprNotSupported
    case openWhisprRefused(String)
    case deliveryFailed

    var exitCode: Int32 {
        switch self {
        case .recorderNotFound: 2
        case .unsupportedProtocol: 3
        case .syncFirst: 4
        case .signInCancelled: 5
        case .accountRefused: 6
        case .downloadIncomplete: 7
        case .openWhisprNotOpen: 8
        case .usage: 64
        default: 1
        }
    }

    var message: String {
        switch self {
        case .usage:
            "Usage: plaud-bridge scan | identity --synced | list | download <number> | watch | deliver"
        case .recorderNotFound:
            "No Plaud recorder found. Close the Plaud apps and wake the recorder."
        case .unsupportedProtocol(let version): "Unsupported protocol \(version)."
        case .syncFirst:
            "Sync every recording in the Plaud app first, then run identity --synced."
        case .signInCancelled: "Sign-in cancelled."
        case .accountRefused(let status): "The recorder refused this account (status \(status))."
        case .downloadIncomplete:
            "The download did not finish. Run the same command to continue from where it stopped."
        case .bluetoothUnavailable: "Bluetooth is off or unavailable on this Mac."
        case .bluetoothDenied:
            "Allow plaud-bridge in System Settings > Privacy & Security > Bluetooth."
        case .timedOut: "The recorder did not answer in time."
        case .connectionTimedOut: "The recorder is nearby but did not accept the connection."
        case .unlockTimedOut: "The recorder did not answer the account signature in time."
        case .disconnected: "The recorder disconnected."
        case .interrupted: "The transfer was interrupted."
        case .recorderNotBound:
            "The recorder asked for a new key, so it is not bound to this account. Nothing was sent."
        case .newerSession: "The recorder uses a newer session type that is not supported."
        case .noIdentity: "No identity saved. Run identity --synced first."
        case .anotherRecorder: "This is not the recorder the saved identity belongs to."
        case .severalRecorders:
            "More than one Plaud recorder is nearby. Keep only yours close and try again."
        case .alreadyRunning: "plaud-bridge is already running."
        case .offline: "Plaud could not be reached. Nothing was requested."
        case .noSuchRecording: "There is no recording with that number. Run list to see them."
        case .downloadRefused(let status):
            "The recorder refused the download (status \(status))."
        case .keychain(let status): "The Keychain refused access (status \(status))."
        case .keysAlreadyRequested:
            "The keys were already requested once and the answer was lost. Not asking again."
        case .accountRequest(let reason): "Plaud did not complete the request: \(reason)."
        case .unreadableAudio(let reason): "The audio failed the integrity check: \(reason)."
        case .openWhisprNotOpen: "OpenWhispr is not open. Open it and try again."
        case .openWhisprNotSupported:
            "This version of OpenWhispr is not supported. Recordings are still saved."
        case .openWhisprRefused(let reason): reason
        case .deliveryFailed: "Some recordings have no note yet. Run deliver to try again."
        }
    }

    var concernsOneRecording: Bool {
        switch self {
        case .unreadableAudio, .downloadRefused: true
        default: false
        }
    }

    var isRetryable: Bool {
        switch self {
        case .timedOut, .connectionTimedOut, .unlockTimedOut, .disconnected, .interrupted,
            .recorderNotFound:
            true
        default: false
        }
    }
}
