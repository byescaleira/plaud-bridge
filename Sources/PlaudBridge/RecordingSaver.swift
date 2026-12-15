import Foundation
import PlaudProtocol

struct RecordingSaver {
    let link: RecorderLink
    let files: RecordingFiles
    let report: @MainActor (String) -> Void

    func save(
        _ recording: Recording, identity: DeviceIdentity,
        progress: @MainActor (Double) -> Void = { _ in }
    ) async throws {
        try await receive(recording, identity: identity, progress: progress)
        let duration = try files.finish(
            recording, privateKey: DevicePrivateKey(pem: identity.privateKeyPEM))
        let seconds = duration.formatted(.number.precision(.fractionLength(1)))
        report("Saved \(files.finalFile(for: recording).path) (\(seconds) s)")
    }

    static func percent(_ received: Int, of total: Int) -> Int {
        total > 0 ? received * 100 / total : 0
    }

    private func receive(
        _ recording: Recording, identity: DeviceIdentity, progress: @MainActor (Double) -> Void
    ) async throws {
        let partial = try files.openPartial(for: recording)
        defer { try? partial.handle.close() }
        let transfer = ResumingTransfer(byteCount: recording.byteCount) {
            if !link.isReady { try await link.connect(identity) }
        } download: { position, receive in
            try await link.download(recording, from: position, receive: receive)
        }
        let start = ContinuousClock.now
        var received = 0
        var reported = 0
        var percent = Self.percent(partial.position, of: recording.byteCount)
        progress(Double(percent) / 100)
        try await transfer.run(from: partial.position) { chunk in
            try partial.handle.write(contentsOf: chunk)
            received += chunk.count
            let current = Self.percent(
                partial.position + received, of: recording.byteCount)
            if current > percent {
                percent = current
                progress(Double(percent) / 100)
            }
            let tenth = current / 10
            if tenth > reported {
                reported = tenth
                report("\(tenth * 10)%")
            }
        }
        let elapsed = start.duration(to: .now) / .seconds(1)
        if received > 0, elapsed > 0 {
            let rate = Int(Double(received) / elapsed)
            report("Received at \(rate.formatted(.byteCount(style: .file))) per second")
        }
    }
}

extension RecordingWatch {
    init(
        link: RecorderLink, identity: DeviceIdentity, files: RecordingFiles,
        saver: RecordingSaver, queue: DeliveryQueue?,
        report: @escaping @MainActor (WatchEvent) -> Void
    ) {
        self.init {
            link.isReady
        } connect: {
            try await link.connect(identity)
        } disconnect: {
            await link.disconnect()
        } list: {
            try await link.list()
        } isSaved: {
            FileManager.default.fileExists(atPath: files.finalFile(for: $0).path)
        } download: {
            try await saver.save($0, identity: identity, progress: $1)
            queue?.add(files.finalFile(for: $0))
        } report: {
            report($0)
        }
    }
}
