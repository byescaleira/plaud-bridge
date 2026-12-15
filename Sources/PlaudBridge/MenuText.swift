import Foundation

enum MenuText: String, CaseIterable {
    case connected = "Recorder connected"
    case searching = "Looking for the recorder"
    case phoneMayHoldIt = "The Plaud app on your phone may be using it"
    case bluetoothOff = "Bluetooth is off. Waiting."
    case downloading = "Downloading"
    case downloadingMany = "Downloading %1$lld of %2$lld"
    case released = "Recorder released"
    case stopped = "Stopped"

    case allowBluetooth = "Allow Bluetooth in System Settings"
    case signInMissing = "Sign in to Plaud is missing"
    case signInCommand = "Quit, then run in Terminal: scripts/run.sh identity --synced"
    case accountRefused = "The recorder refused this account"
    case recorderNotSupported = "This recorder version is not supported"
    case keychainRefused = "The Keychain refused access"
    case recordingRefused = "A recording could not be downloaded"
    case openWhisprNotSupported = "This version of OpenWhispr is not supported"
    case openWhisprNeedsYou = "OpenWhispr needs your attention"
    case recordingsStillSaved = "Recordings are still saved"
    case notesUnreadable = "The list of notes could not be read"
    case unexpected = "Something went wrong"
    case recordingWithoutNote = "A recording has no note yet"

    case recentRecordings = "Latest recordings"
    case noRecordings = "No recordings yet"
    case folderUnreadable = "The recordings folder could not be read"
    case waitingForOpenWhispr = "Waiting for OpenWhispr"
    case transcribing = "Transcribing"
    case noteCreated = "Note created"
    case withoutSpeech = "No speech"
    case noteMissing = "No note yet"

    case release = "Release recorder"
    case reconnect = "Reconnect"
    case tryAgain = "Try again"
    case showInFinder = "Show in Finder"
    case openOpenWhispr = "Open OpenWhispr"
    case openBluetoothSettings = "Open Bluetooth settings"
    case openAtLogin = "Open at login"
    case approveLogin = "Approve in System Settings"
    case quit = "Quit plaud-bridge"

    var localized: String {
        Bundle.main.localizedString(forKey: rawValue, value: rawValue, table: nil)
    }
}
