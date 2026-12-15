import Foundation
import PlaudProtocol

enum NoteState: Equatable {
    case waitingForOpenWhispr
    case transcribing
    case created
    case withoutSpeech
    case missing

    var text: MenuText {
        switch self {
        case .waitingForOpenWhispr: .waitingForOpenWhispr
        case .transcribing: .transcribing
        case .created: .noteCreated
        case .withoutSpeech: .withoutSpeech
        case .missing: .noteMissing
        }
    }
}

struct RecentRecording: Identifiable, Equatable {
    let file: URL
    let startedAt: Date
    let length: TimeInterval?
    let note: NoteState

    var id: URL { file }

    var duration: String? { length.map(RecordingText.duration) }

    var detail: String {
        [duration, note.text.localized].compactMap(\.self).joined(separator: " · ")
    }
}

final class RecentRecordings {
    private let files: RecordingFiles
    private let log: DeliveryLog?
    private let queue: DeliveryQueue?
    private let length: @MainActor (URL) async throws -> TimeInterval
    private var lengths: [URL: TimeInterval] = [:]

    var folder: URL { files.destination }

    init(
        files: RecordingFiles, log: DeliveryLog?, queue: DeliveryQueue?,
        length: @escaping @MainActor (URL) async throws -> TimeInterval = RecentRecordings.length
    ) {
        self.length = length
        self.files = files
        self.log = log
        self.queue = queue
    }

    func latest(_ limit: Int = 5) async throws -> [RecentRecording] {
        let newest = try files.savedFiles()
            .sorted { $0.lastPathComponent > $1.lastPathComponent }.prefix(limit)
        for file in newest where lengths[file] == nil {
            lengths[file] = try? await length(file)
        }
        return newest.compactMap { file in
            RecordingFiles.startedAt(file).map {
                RecentRecording(
                    file: file, startedAt: $0, length: lengths[file], note: note(for: file))
            }
        }
    }

    private func note(for file: URL) -> NoteState {
        let name = file.lastPathComponent
        if queue?.transcribing == name { return .transcribing }
        if queue?.abandoned.contains(name) == true { return .missing }
        switch log?.state(of: name) {
        case .delivered: return .created
        case .withoutSpeech: return .withoutSpeech
        case .pending: return .waitingForOpenWhispr
        case nil: return .missing
        }
    }

    @concurrent static func length(of file: URL) async throws -> TimeInterval {
        try OggValidator.duration(of: Data(contentsOf: file, options: .alwaysMapped))
    }
}
