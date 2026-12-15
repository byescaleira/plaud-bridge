import Foundation
import PlaudProtocol

enum DeliveryEvent: Equatable {
    case waitingForApp
    case refused(String)
    case transcribing(String)
    case interrupted(String)
    case found(String)
    case created(String)
    case withoutSpeech(String)
    case gaveUp(String)
    case listNotSaved

    var terminalText: String? {
        switch self {
        case .waitingForApp: "OpenWhispr is not open. Recordings will wait."
        case .refused(let reason): reason
        case .transcribing, .interrupted, .found: nil
        case .created(let name): "Note created: \(name)."
        case .withoutSpeech(let name): "No speech found in \(name). No note created."
        case .gaveUp(let name):
            "Could not transcribe \(name). It will be tried again next time."
        case .listNotSaved: "The list of delivered recordings could not be saved."
        }
    }
}

final class DeliveryQueue {
    private static let attempts = 3

    private let client: OpenWhisprClient
    private let log: DeliveryLog
    private let interval: Duration
    private let retryDelay: Duration
    private let arrivals = AsyncStream.makeStream(
        of: Void.self, bufferingPolicy: .bufferingNewest(1))
    private var waiting: [URL] = []
    private var failures: [URL: Int] = [:]
    private var lastNotice: DeliveryEvent?
    private var abandonedFiles: Set<URL> = []
    private var pause: Task<Void, any Error>?
    private var isWoken = false

    var report: @MainActor (DeliveryEvent) -> Void
    private(set) var transcribing: String?

    var abandoned: Set<String> { Set(abandonedFiles.map(\.lastPathComponent)) }
    var isEmpty: Bool { waiting.isEmpty }

    init(
        client: OpenWhisprClient, log: DeliveryLog, interval: Duration = .seconds(30),
        retryDelay: Duration = .seconds(5),
        report: @escaping @MainActor (DeliveryEvent) -> Void = { _ in }
    ) {
        self.client = client
        self.log = log
        self.interval = interval
        self.retryDelay = retryDelay
        self.report = report
    }

    func add(_ file: URL) {
        let name = file.lastPathComponent
        let state = log.state(of: name)
        guard state == nil || state == .pending, !waiting.contains(file) else { return }
        if state == nil { record { try log.markPending(name) } }
        waiting.append(file)
        waiting.sort { $0.lastPathComponent < $1.lastPathComponent }
        arrivals.continuation.yield()
    }

    func retry(_ file: URL) {
        failures[file] = nil
        abandonedFiles.remove(file)
        add(file)
    }

    func retryAbandoned() {
        abandonedFiles.forEach(retry)
    }

    func wake() {
        isWoken = true
        pause?.cancel()
    }

    func repeatNotices() {
        lastNotice = nil
    }

    func resume(from files: RecordingFiles) {
        log.pending().map(files.savedFile)
            .filter { FileManager.default.fileExists(atPath: $0.path) }
            .forEach(add)
    }

    func run() async throws {
        arrivals.continuation.yield()
        for await _ in arrivals.stream {
            while !waiting.isEmpty {
                isWoken = false
                do {
                    try await deliverNext()
                } catch BridgeError.openWhisprNotOpen {
                    notice(.waitingForApp)
                    try await rest()
                } catch let error as BridgeError {
                    guard case .openWhisprRefused(let reason) = error else { throw error }
                    notice(.refused(reason))
                    try await rest()
                }
            }
        }
        try Task.checkCancellation()
    }

    func deliverAll() async throws {
        while !waiting.isEmpty { try await deliverNext() }
        if !abandoned.isEmpty { throw BridgeError.deliveryFailed }
    }

    private func rest() async throws {
        guard !isWoken else { return }
        let pause = Task { [interval] in try await Task.sleep(for: interval) }
        self.pause = pause
        defer { self.pause = nil }
        await withTaskCancellationHandler {
            _ = await pause.result
        } onCancel: {
            pause.cancel()
        }
        try Task.checkCancellation()
    }

    private func deliverNext() async throws {
        guard let file = waiting.first else { return }
        do {
            try await deliver(file)
            finish(file)
            failures[file] = nil
            lastNotice = nil
        } catch let error where Self.concernsOneFile(error) {
            failures[file, default: 0] += 1
            guard failures[file] == Self.attempts else {
                try await Task.sleep(for: retryDelay)
                return
            }
            finish(file)
            failures[file] = nil
            abandonedFiles.insert(file)
            report(.gaveUp(file.lastPathComponent))
        }
    }

    private func deliver(_ file: URL) async throws {
        let name = file.lastPathComponent
        guard let title = RecordingFiles.title(of: file) else { throw BridgeError.deliveryFailed }
        if let note = try await client.existingNote(for: file) {
            record { try log.markDelivered(name, noteID: note) }
            report(.found(name))
            return
        }
        let duration = try await Self.duration(of: file)
        transcribing = name
        report(.transcribing(name))
        let note: Int?
        do {
            note = try await createNote(title: title, duration: duration, file: file)
        } catch {
            transcribing = nil
            report(.interrupted(name))
            throw error
        }
        transcribing = nil
        if let note {
            record { try log.markDelivered(name, noteID: note) }
            report(.created(name))
        } else {
            record { try log.markWithoutSpeech(name) }
            report(.withoutSpeech(name))
        }
    }

    private func createNote(
        title: String, duration: TimeInterval, file: URL
    ) async throws -> Int? {
        let text = try await client.transcribe(file, duration: duration)
        guard !text.isEmpty else { return nil }
        return try await client.createNote(
            title: title, text: text, duration: duration, file: file,
            folder: try await client.folder())
    }

    private func finish(_ file: URL) {
        waiting.removeAll { $0 == file }
    }

    private func notice(_ event: DeliveryEvent) {
        guard event != lastNotice else { return }
        lastNotice = event
        report(event)
    }

    private func record(_ change: () throws -> Void) {
        do { try change() } catch { report(.listNotSaved) }
    }

    private static func concernsOneFile(_ error: any Error) -> Bool {
        if let error = error as? BridgeError { return error == .deliveryFailed }
        return !(error is CancellationError)
    }

    @concurrent private static func duration(of file: URL) async throws -> TimeInterval {
        try OggValidator.duration(of: Data(contentsOf: file, options: .alwaysMapped))
    }
}
