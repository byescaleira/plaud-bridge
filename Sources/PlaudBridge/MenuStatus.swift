import Foundation

enum RecorderState: Equatable {
    case searching(since: Date)
    case bluetoothOff
    case connected
    case downloading(position: Int, total: Int)
    case released
    case stopped
}

struct Problem: Equatable {
    enum Remedy {
        case retry
        case bluetoothSettings
    }

    let title: MenuText
    var hint: String?
    var remedy: Remedy? = .retry
}

struct MenuStatus: Equatable {
    enum Appearance: CaseIterable {
        case attention
        case released
        case downloading
        case searching
        case connected

        var symbol: String {
            switch self {
            case .attention: "waveform.badge.exclamationmark"
            case .released: "waveform.slash"
            case .downloading: "arrow.down.circle"
            case .searching: "waveform.badge.magnifyingglass"
            case .connected: "waveform"
            }
        }
    }

    static let patience: TimeInterval = 120

    let appearance: Appearance
    let title: String
    let hint: String?

    init(recorder: RecorderState, problem: Problem?, failedNotes: Int, now: Date) {
        let title = Self.title(of: recorder)
        if let problem {
            appearance = .attention
            self.title = problem.title.localized
            hint = problem.hint
        } else if failedNotes > 0 {
            appearance = .attention
            self.title = MenuText.recordingWithoutNote.localized
            hint = title
        } else {
            appearance = Self.appearance(of: recorder)
            self.title = title
            hint = Self.hint(for: recorder, now: now)
        }
    }

    private static func appearance(of recorder: RecorderState) -> Appearance {
        switch recorder {
        case .released: .released
        case .downloading: .downloading
        case .searching, .bluetoothOff: .searching
        case .connected: .connected
        case .stopped: .attention
        }
    }

    private static func title(of recorder: RecorderState) -> String {
        switch recorder {
        case .searching: MenuText.searching.localized
        case .bluetoothOff: MenuText.bluetoothOff.localized
        case .connected: MenuText.connected.localized
        case .downloading(let position, let total) where total > 1:
            String(format: MenuText.downloadingMany.localized, position, total)
        case .downloading: MenuText.downloading.localized
        case .released: MenuText.released.localized
        case .stopped: MenuText.stopped.localized
        }
    }

    private static func hint(for recorder: RecorderState, now: Date) -> String? {
        guard case .searching(let since) = recorder,
            now.timeIntervalSince(since) >= patience
        else { return nil }
        return MenuText.phoneMayHoldIt.localized
    }
}

extension Problem {
    init(_ error: any Error) {
        guard let error = error as? BridgeError else {
            self.init(title: .unexpected)
            return
        }
        switch error {
        case .bluetoothDenied:
            self.init(title: .allowBluetooth, remedy: .bluetoothSettings)
        case .noIdentity:
            self.init(title: .signInMissing, hint: MenuText.signInCommand.localized)
        case .accountRefused, .recorderNotBound: self.init(title: .accountRefused)
        case .unsupportedProtocol, .newerSession: self.init(title: .recorderNotSupported)
        case .keychain: self.init(title: .keychainRefused)
        case .unreadableAudio, .downloadRefused: self.init(title: .recordingRefused)
        case .openWhisprNotSupported:
            self.init(
                title: .openWhisprNotSupported, hint: MenuText.recordingsStillSaved.localized)
        case .openWhisprRefused(let reason): self.init(title: .openWhisprNeedsYou, hint: reason)
        default: self.init(title: .unexpected)
        }
    }
}
