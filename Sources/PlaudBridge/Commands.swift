import Foundation
import PlaudProtocol

struct Commands {
    enum Command: Equatable {
        case scan
        case identity
        case list
        case download(Int)
        case watch
        case deliver

        init(_ arguments: [String]) throws {
            switch arguments {
            case ["scan"]: self = .scan
            case ["identity"]: throw BridgeError.syncFirst
            case ["identity", "--synced"]: self = .identity
            case ["list"]: self = .list
            case ["watch"]: self = .watch
            case ["deliver"]: self = .deliver
            default:
                guard arguments.count == 2, arguments[0] == "download",
                    let number = Int(arguments[1]), number > 0
                else { throw BridgeError.usage }
                self = .download(number)
            }
        }
    }

    private let store = IdentityStore()
    private let link = RecorderLink()

    func run(_ arguments: [String]) async -> Int32 {
        do {
            let command = try Command(arguments)
            let lock = try InstanceLock()
            defer { lock.release() }
            let result = await Result { try await perform(command) }
            await link.disconnect()
            try result.get()
            return 0
        } catch let error as BridgeError {
            print(error.message)
            return error.exitCode
        } catch let error as ProtocolError {
            print("The answer could not be used: \(error).")
            return 1
        } catch let error as URLError {
            print("The network request failed (code \(error.errorCode)).")
            return 1
        } catch {
            let failure = error as NSError
            print("Unexpected failure (\(failure.domain) \(failure.code)).")
            return 1
        }
    }

    private func perform(_ command: Command) async throws {
        switch command {
        case .scan: try await scan()
        case .identity: try await identity()
        case .list: try await list()
        case .download(let number): try await download(number)
        case .watch: try await watch()
        case .deliver: try await deliver()
        }
    }

    private func scan() async throws {
        let found = try await link.scan()
        print("Model \(found.model), firmware \(found.firmware), protocol \(found.protocolVersion)")
        guard found.isSupported else {
            throw BridgeError.unsupportedProtocol(found.protocolVersion)
        }
    }

    private func identity() async throws {
        let setup = IdentitySetup(store: store, findRecorder: link.scanForOnlyRecorder) {
            print("Sign in to Plaud in the window that just opened.")
            return try PlaudAccount(token: await LoginWindow().signIn())
        }
        switch try await setup.run() {
        case .saved: print("Identity saved.")
        case .alreadySaved: print("Identity already saved.")
        }
    }

    private func list() async throws {
        try await link.connect(savedIdentity())
        let recordings = try await link.list()
        if recordings.isEmpty { print("The recorder has no recordings.") }
        for (index, recording) in recordings.enumerated() {
            let size = recording.byteCount.formatted(.byteCount(style: .file))
            print("\(index + 1)  \(RecordingFiles.name(of: recording))  \(size)")
        }
    }

    private func download(_ number: Int) async throws {
        let identity = try savedIdentity()
        let files = try RecordingFiles()
        try await link.connect(identity)
        let recordings = try await link.list()
        guard number <= recordings.count else { throw BridgeError.noSuchRecording }
        let recording = recordings[number - 1]
        let final = files.finalFile(for: recording)
        guard !FileManager.default.fileExists(atPath: final.path) else {
            print("Already downloaded: \(final.path)")
            return
        }
        try await save(recording, identity: identity, files: files)
    }

    private func watch() async throws {
        let identity = try savedIdentity()
        let files = try RecordingFiles()
        let queue = resumedQueue(files)
        let deliveries = Task {
            do {
                try await queue?.run()
            } catch let error as BridgeError {
                print(error.message)
            }
        }
        defer { deliveries.cancel() }
        try await RecordingWatch {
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
            try await save($0, identity: identity, files: files)
            queue?.add(files.finalFile(for: $0))
        } report: {
            print($0)
        }.run()
    }

    private func deliver() async throws {
        let log = try DeliveryLog()
        let files = try RecordingFiles().savedFiles().filter {
            let state = log.state(of: $0.lastPathComponent)
            return state == nil || state == .pending
        }
        guard !files.isEmpty else {
            print("Every recording was already delivered.")
            return
        }
        let queue = DeliveryQueue(client: OpenWhisprClient(), log: log) { print($0) }
        files.forEach(queue.add)
        try await queue.deliverAll()
    }

    private func resumedQueue(_ files: RecordingFiles) -> DeliveryQueue? {
        guard let log = try? DeliveryLog() else {
            print("The list of delivered recordings could not be read. Recordings are still saved.")
            return nil
        }
        let queue = DeliveryQueue(client: OpenWhisprClient(), log: log) { print($0) }
        log.pending().map(files.savedFile)
            .filter { FileManager.default.fileExists(atPath: $0.path) }
            .forEach(queue.add)
        return queue
    }

    private func save(
        _ recording: Recording, identity: DeviceIdentity, files: RecordingFiles
    ) async throws {
        try await receive(recording, identity: identity, files: files)
        let duration = try files.finish(
            recording, privateKey: DevicePrivateKey(pem: identity.privateKeyPEM))
        let seconds = duration.formatted(.number.precision(.fractionLength(1)))
        print("Saved \(files.finalFile(for: recording).path) (\(seconds) s)")
    }

    private func receive(
        _ recording: Recording, identity: DeviceIdentity, files: RecordingFiles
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
        try await transfer.run(from: partial.position) { chunk in
            try partial.handle.write(contentsOf: chunk)
            received += chunk.count
            let tenth = (partial.position + received) * 10 / recording.byteCount
            if tenth > reported {
                reported = tenth
                print("\(tenth * 10)%")
            }
        }
        let elapsed = start.duration(to: .now) / .seconds(1)
        if received > 0, elapsed > 0 {
            let rate = Int(Double(received) / elapsed)
            print("Received at \(rate.formatted(.byteCount(style: .file))) per second")
        }
    }

    private func savedIdentity() throws -> DeviceIdentity {
        guard let identity = try store.load() else { throw BridgeError.noIdentity }
        return identity
    }
}

extension Result where Failure == any Error {
    fileprivate init(catching body: () async throws -> Success) async {
        do { self = .success(try await body()) } catch { self = .failure(error) }
    }
}
