import Foundation

struct Download: Equatable {
    let position: Int
    let total: Int
    var startedAt: Date?
    var fraction = 0.0
}

enum RecorderState: Equatable {
    case searching(since: Date)
    case bluetoothOff
    case connected
    case downloading(Download)
    case released
    case stopped
}

enum Notice: Equatable {
    case note(Date)
    case recordingWithoutNote(Date)
    case problem(Problem)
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
        case transcribing
        case bluetoothOff
        case searching
        case connected
    }

    enum Action: Equatable {
        case release
        case reconnect
        case retry
        case openOpenWhispr
        case turnOnBluetooth
        case allowBluetooth

        var title: MenuText {
            switch self {
            case .release: .release
            case .reconnect: .reconnect
            case .retry: .tryAgain
            case .openOpenWhispr: .openOpenWhispr
            case .turnOnBluetooth, .allowBluetooth: .openSystemSettings
            }
        }
    }

    static let patience: TimeInterval = 120

    let appearance: Appearance
    let title: String
    let hint: String?
    let action: Action?

    init(
        recorder: RecorderState, problem: Problem?, failedNotes: Int, isTranscribing: Bool = false,
        isWaitingForOpenWhispr: Bool = false, now: Date
    ) {
        let canRelease = recorder != .released && recorder != .stopped
        if let problem {
            appearance = .attention
            title = problem.title.localized
            hint = problem.hint
            switch problem.remedy {
            case .retry: action = .retry
            case .bluetoothSettings: action = .allowBluetooth
            case nil: action = canRelease ? .release : nil
            }
            return
        }
        if failedNotes > 0 {
            appearance = .attention
            title = MenuText.recordingWithoutNote.localized
            hint = MenuText.recordingsStillSaved.localized
            action = .retry
            return
        }
        appearance = Self.appearance(of: recorder, isTranscribing: isTranscribing)
        title = Self.title(of: appearance)
        let isIdle = appearance == .connected || appearance == .searching
        if isWaitingForOpenWhispr, isIdle || appearance == .released {
            hint = MenuText.waitingForOpenWhispr.localized
            action = appearance == .released ? .reconnect : .openOpenWhispr
        } else {
            hint = Self.hint(of: appearance, recorder: recorder, now: now)
            action = Self.action(of: appearance)
        }
    }

    private static func appearance(
        of recorder: RecorderState, isTranscribing: Bool
    ) -> Appearance {
        switch recorder {
        case .released: .released
        case .stopped: .attention
        case .downloading: .downloading
        case _ where isTranscribing: .transcribing
        case .bluetoothOff: .bluetoothOff
        case .searching: .searching
        case .connected: .connected
        }
    }

    private static func title(of appearance: Appearance) -> String {
        let text: MenuText =
            switch appearance {
            case .attention: .stopped
            case .released: .released
            case .downloading: .recordingArrived
            case .transcribing: .turningIntoText
            case .bluetoothOff: .bluetoothOff
            case .searching: .searching
            case .connected: .readyToListen
            }
        return text.localized
    }

    private static func hint(
        of appearance: Appearance, recorder: RecorderState, now: Date
    ) -> String? {
        switch appearance {
        case .attention: return nil
        case .released: return MenuText.plaudAppCanUseIt.localized
        case .transcribing: return MenuText.allOnThisMac.localized
        case .bluetoothOff: return MenuText.turnOnBluetooth.localized
        case .connected: return MenuText.connected.localized
        case .downloading:
            guard case .downloading(let download) = recorder else { return nil }
            let percent = download.fraction.formatted(.percent.precision(.fractionLength(0)))
            guard download.total > 1 else {
                return String(format: MenuText.downloadingPercent.localized, percent)
            }
            return String(
                format: MenuText.downloadingMany.localized, download.position, download.total,
                percent)
        case .searching:
            guard case .searching(let since) = recorder,
                now.timeIntervalSince(since) >= patience
            else { return MenuText.keepItNearby.localized }
            return MenuText.phoneMayHoldIt.localized
        }
    }

    private static func action(of appearance: Appearance) -> Action? {
        switch appearance {
        case .attention: .retry
        case .released: .reconnect
        case .bluetoothOff: .turnOnBluetooth
        case .downloading, .transcribing, .searching, .connected: .release
        }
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
