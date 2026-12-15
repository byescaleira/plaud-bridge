import Foundation
import PlaudProtocol

final class DeliveryQueue {
    private static let attempts = 3

    private let client: OpenWhisprClient
    private let log: DeliveryLog
    private let interval: Duration
    private let retryDelay: Duration
    private let report: @MainActor (String) -> Void
    private let arrivals = AsyncStream.makeStream(
        of: Void.self, bufferingPolicy: .bufferingNewest(1))
    private var waiting: [URL] = []
    private var failures: [URL: Int] = [:]
    private var hasGivenUp = false
    private var lastNotice: String?

    init(
        client: OpenWhisprClient, log: DeliveryLog, interval: Duration = .seconds(30),
        retryDelay: Duration = .seconds(5), report: @escaping @MainActor (String) -> Void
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

    func resume(from files: RecordingFiles) {
        log.pending().map(files.savedFile)
            .filter { FileManager.default.fileExists(atPath: $0.path) }
            .forEach(add)
    }

    func run() async throws {
        for await _ in arrivals.stream {
            while !waiting.isEmpty {
                do {
                    try await deliverNext()
                } catch BridgeError.openWhisprNotOpen {
                    notice("OpenWhispr is not open. Recordings will wait.")
                    try await Task.sleep(for: interval)
                } catch let error as BridgeError {
                    guard case .openWhisprRefused(let reason) = error else { throw error }
                    notice(reason)
                    try await Task.sleep(for: interval)
                }
            }
        }
        try Task.checkCancellation()
    }

    func deliverAll() async throws {
        while !waiting.isEmpty { try await deliverNext() }
        if hasGivenUp { throw BridgeError.deliveryFailed }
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
            hasGivenUp = true
            report(
                "Could not transcribe \(file.lastPathComponent). It will be tried again next time.")
        }
    }

    private func deliver(_ file: URL) async throws {
        let name = file.lastPathComponent
        guard let title = RecordingFiles.title(of: file) else { throw BridgeError.deliveryFailed }
        if let note = try await client.existingNote(for: file) {
            record { try log.markDelivered(name, noteID: note) }
            return
        }
        let duration = try await Self.duration(of: file)
        let text = try await client.transcribe(file, duration: duration)
        guard !text.isEmpty else {
            record { try log.markWithoutSpeech(name) }
            report("No speech found in \(name). No note created.")
            return
        }
        let note = try await client.createNote(
            title: title, text: text, duration: duration, file: file,
            folder: try await client.folder())
        record { try log.markDelivered(name, noteID: note) }
        report("Note created: \(name).")
    }

    private func finish(_ file: URL) {
        waiting.removeAll { $0 == file }
    }

    private func notice(_ text: String) {
        guard text != lastNotice else { return }
        lastNotice = text
        report(text)
    }

    private func record(_ change: () throws -> Void) {
        do { try change() } catch { report("The list of delivered recordings could not be saved.") }
    }

    private static func concernsOneFile(_ error: any Error) -> Bool {
        if let error = error as? BridgeError { return error == .deliveryFailed }
        return !(error is CancellationError)
    }

    @concurrent private static func duration(of file: URL) async throws -> TimeInterval {
        try OggValidator.duration(of: Data(contentsOf: file, options: .alwaysMapped))
    }
}
