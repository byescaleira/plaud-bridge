import Foundation
import PlaudProtocol

struct Commands {
    private static let attemptsWithoutProgress = 3

    private let store = IdentityStore()
    private let link = RecorderLink()

    func run(_ arguments: [String]) async -> Int32 {
        defer { link.disconnect() }
        do {
            switch arguments {
            case ["scan"]: try await scan()
            case ["identity"]: throw BridgeError.syncFirst
            case ["identity", "--synced"]: try await identity()
            case ["list"]: try await list()
            default:
                guard arguments.count == 2, arguments[0] == "download",
                    let number = Int(arguments[1]), number > 0
                else { throw BridgeError.usage }
                try await download(number)
            }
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

    private func scan() async throws {
        let found = try await link.scan()
        print("Model \(found.model), firmware \(found.firmware), protocol \(found.protocolVersion)")
        guard found.isSupported else {
            throw BridgeError.unsupportedProtocol(found.protocolVersion)
        }
    }

    private func identity() async throws {
        if try store.load() != nil {
            print("Identity already saved.")
            return
        }
        let signature: AccountSignature
        let response: Data
        if let saved = try store.loadSignature(), let raw = try store.loadRawKeyResponse() {
            signature = saved
            response = raw
        } else {
            guard try !store.keysWereRequested() else { throw BridgeError.keysAlreadyRequested }
            let found = try await link.scan()
            guard found.isSupported else {
                throw BridgeError.unsupportedProtocol(found.protocolVersion)
            }
            print("Sign in to Plaud in the window that just opened.")
            var account = try PlaudAccount(token: await LoginWindow().signIn())
            signature = AccountSignature(
                userID: account.userID, serial: found.serial,
                signature: try await account.serialSignature(found.serial))
            try store.saveSignature(signature)
            response = try await account.requestKeysOnce(store: store)
        }
        try store.save(
            DeviceIdentity(
                userID: signature.userID, serial: signature.serial,
                serialSignature: signature.signature,
                privateKeyPEM: PlaudAccount.privateKeyPEM(from: response)))
        print("Identity saved.")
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
        let start = ContinuousClock.now
        let first = partial.position
        var position = first
        var reported = 0
        var failures = 0
        while position < recording.byteCount {
            let before = position
            do {
                if !link.isReady { try await link.connect(identity) }
                try await link.download(recording, from: position) { chunk in
                    try partial.handle.write(contentsOf: chunk)
                    position += chunk.count
                    let tenth = position * 10 / recording.byteCount
                    if tenth > reported {
                        reported = tenth
                        print("\(tenth * 10)%")
                    }
                }
            } catch let error as BridgeError where error.isRetryable {
                failures = position > before ? 0 : failures + 1
                guard failures < Self.attemptsWithoutProgress else {
                    throw BridgeError.downloadIncomplete
                }
                try await Task.sleep(for: .seconds(1.5))
            }
        }
        let elapsed = start.duration(to: .now) / .seconds(1)
        if position > first, elapsed > 0 {
            let rate = Int(Double(position - first) / elapsed)
            print("Received at \(rate.formatted(.byteCount(style: .file))) per second")
        }
    }

    private func savedIdentity() throws -> DeviceIdentity {
        guard let identity = try store.load() else { throw BridgeError.noIdentity }
        return identity
    }
}
