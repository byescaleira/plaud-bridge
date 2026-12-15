import Foundation
import PlaudProtocol

struct Commands {
    enum Command: Equatable {
        case scan
        case identity
        case list
        case download(Int)

        init(_ arguments: [String]) throws {
            switch arguments {
            case ["scan"]: self = .scan
            case ["identity"]: throw BridgeError.syncFirst
            case ["identity", "--synced"]: self = .identity
            case ["list"]: self = .list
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
        try await connect(savedIdentity())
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
        try await connect(identity)
        let recordings = try await link.list()
        guard number <= recordings.count else { throw BridgeError.noSuchRecording }
        let recording = recordings[number - 1]
        let final = files.finalFile(for: recording)
        guard !FileManager.default.fileExists(atPath: final.path) else {
            print("Already downloaded: \(final.path)")
            return
        }
        try await receive(recording, identity: identity, files: files)
        let duration = try files.finish(
            recording, privateKey: DevicePrivateKey(pem: identity.privateKeyPEM))
        let seconds = duration.formatted(.number.precision(.fractionLength(1)))
        print("Saved \(final.path) (\(seconds) s)")
    }

    private func receive(
        _ recording: Recording, identity: DeviceIdentity, files: RecordingFiles
    ) async throws {
        let partial = try files.openPartial(for: recording)
        defer { try? partial.handle.close() }
        let transfer = ResumingTransfer(byteCount: recording.byteCount) {
            if !link.isReady { try await connect(identity) }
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

    private func connect(_ identity: DeviceIdentity) async throws {
        let known = try store.loadRecorder()
        let opened = try await link.connect(identity, known: known)
        if opened != known { try store.saveRecorder(opened) }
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
