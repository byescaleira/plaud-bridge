import Fixtures
import Foundation
import Testing

@testable import PlaudProtocol
@testable import plaud_bridge

private final class MemoryVault: Vault {
    var items: [String: Data] = [:]

    func read(_ name: String) throws -> Data? { items[name] }

    func add(_ value: Data, to name: String) throws -> Bool {
        guard items[name] == nil else { return false }
        items[name] = value
        return true
    }

    func replace(_ value: Data, in name: String) throws { items[name] = value }

    func remove(_ name: String) throws { items[name] = nil }
}

private final class FakeAccount: AccountService {
    let userID = "user"
    var keyRequests = 0
    var signatureFailure: BridgeError?
    var keys: Result<Data, BridgeError>

    init(keys: Result<Data, BridgeError>) { self.keys = keys }

    func serialSignature(_ serial: String) async throws -> Data {
        if let signatureFailure { throw signatureFailure }
        return Data(count: 256)
    }

    func requestKeys() async throws -> Data {
        keyRequests += 1
        return try keys.get()
    }
}

struct IdentitySetupTests {
    private let vault = MemoryVault()
    private var store: IdentityStore { IdentityStore(vault: vault) }

    private func keysResponse() throws -> Data {
        let pem = Data(try RSAFixture().pkcs8PEM.utf8).base64EncodedString()
        return try JSONSerialization.data(
            withJSONObject: ["status": 0, "data": ["private_key_base64": pem]])
    }

    private func setup(_ account: FakeAccount, protocolVersion: Int = 20) -> IdentitySetup {
        IdentitySetup(store: store) {
            Advertisement(
                model: 883, firmware: "1.0.4", serial: "883X", protocolVersion: protocolVersion)
        } signIn: {
            account
        }
    }

    @Test func savesOnceAndNeverAsksAgain() async throws {
        let account = FakeAccount(keys: .success(try keysResponse()))
        #expect(try await setup(account).run() == .saved)
        #expect(try await setup(account).run() == .alreadySaved)
        #expect(account.keyRequests == 1)
        #expect(try store.load()?.serial == "883X")
    }

    @Test func finishesFromTheSavedResponse() async throws {
        let account = FakeAccount(keys: .success(try keysResponse()))
        _ = try await setup(account).run()
        vault.items["identity"] = nil
        #expect(try await setup(account).run() == .saved)
        #expect(account.keyRequests == 1)
    }

    @Test func keepsAnUnreadableResponseAndDoesNotAskAgain() async throws {
        let account = FakeAccount(keys: .success(Data("{\"status\":5}".utf8)))
        for _ in 0..<2 {
            await #expect(throws: BridgeError.accountRequest("status 5")) {
                try await setup(account).run()
            }
        }
        #expect(account.keyRequests == 1)
        #expect(vault.items["raw-key-response"] == Data("{\"status\":5}".utf8))
    }

    @Test func doesNotAskAgainAfterALostAnswer() async throws {
        let account = FakeAccount(keys: .failure(.timedOut))
        await #expect(throws: BridgeError.timedOut) { try await setup(account).run() }
        await #expect(throws: BridgeError.keysAlreadyRequested) {
            try await setup(account).run()
        }
        #expect(account.keyRequests == 1)
    }

    @Test func mayAskAgainWhenNothingLeftTheMac() async throws {
        let account = FakeAccount(keys: .failure(.offline))
        await #expect(throws: BridgeError.offline) { try await setup(account).run() }
        account.keys = .success(try keysResponse())
        #expect(try await setup(account).run() == .saved)
    }

    @Test func asksForNoKeysWithoutASignature() async {
        let account = FakeAccount(keys: .failure(.timedOut))
        account.signatureFailure = .accountRequest("HTTP 500")
        await #expect(throws: BridgeError.accountRequest("HTTP 500")) {
            try await setup(account).run()
        }
        await #expect(throws: BridgeError.unsupportedProtocol(30)) {
            try await setup(account, protocolVersion: 30).run()
        }
        #expect(account.keyRequests == 0)
        #expect(vault.items.isEmpty)
    }

    @Test func savesNothingWhenSignInIsCancelled() async {
        let setup = IdentitySetup(store: store) {
            Advertisement(model: 883, firmware: "1.0.4", serial: "883X", protocolVersion: 20)
        } signIn: {
            throw BridgeError.signInCancelled
        }
        await #expect(throws: BridgeError.signInCancelled) { try await setup.run() }
        #expect(vault.items.isEmpty)
    }
}

struct ResumingTransferTests {
    private final class Log {
        var positions: [Int] = []
        var received = Data()
    }

    private let log = Log()

    @Test func continuesFromTheLastByte() async throws {
        let transfer = ResumingTransfer(byteCount: 10, pause: .zero) {
        } download: { position, receive in
            log.positions.append(position)
            try receive(Data(repeating: UInt8(position), count: 4))
            if position < 6 { throw BridgeError.disconnected }
        }
        try await transfer.run(from: 2) { log.received += $0 }
        #expect(log.positions == [2, 6])
        #expect(log.received.count == 8)
    }

    @Test func givesUpAfterThreeAttemptsWithoutProgress() async {
        let transfer = ResumingTransfer(byteCount: 10, pause: .zero) {
        } download: { position, receive in
            log.positions.append(position)
            if position < 3 { try receive(Data([1])) }
            throw BridgeError.interrupted
        }
        await #expect(throws: BridgeError.downloadIncomplete) {
            try await transfer.run(from: 0) { log.received += $0 }
        }
        #expect(log.positions == [0, 1, 2, 3, 3, 3])
    }

    @Test func doesNotRetryARefusal() async {
        let transfer = ResumingTransfer(byteCount: 10, pause: .zero) {
            log.positions.append(0)
            throw BridgeError.accountRefused(1)
        } download: { _, _ in
        }
        await #expect(throws: BridgeError.accountRefused(1)) {
            try await transfer.run(from: 0) { _ in }
        }
        #expect(log.positions.count == 1)
    }
}

struct InstanceLockTests {
    @Test func allowsOneInstance() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let first = try InstanceLock(folder: folder)
        #expect(throws: BridgeError.alreadyRunning) { try InstanceLock(folder: folder) }
        first.release()
        try InstanceLock(folder: folder).release()
    }
}

struct RecorderChoiceTests {
    private let mine = UUID()
    private let other = UUID()

    private func advertisement(_ serial: String, version: Int = 20) -> Advertisement {
        Advertisement(model: 883, firmware: "1.0.4", serial: serial, protocolVersion: version)
    }

    @Test func acceptsTheSavedSerialAndIgnoresOthers() throws {
        var choice = RecorderChoice(serial: "883A", known: nil)
        #expect(try choice.accept(.announced(advertisement("883B"), other)) == nil)
        #expect(choice.sawAnother)
        #expect(try choice.accept(.announced(advertisement("883A"), mine)) == mine)
    }

    @Test func refusesAnotherProtocolBeforeConnecting() {
        var choice = RecorderChoice(serial: "883A", known: mine)
        #expect(throws: BridgeError.unsupportedProtocol(30)) {
            try choice.accept(.announced(advertisement("883A", version: 30), mine))
        }
    }

    @Test func acceptsTheKnownRecorderWithoutAFullAnnouncement() throws {
        var choice = RecorderChoice(serial: "883A", known: mine)
        #expect(try choice.accept(.quiet(other)) == nil)
        #expect(choice.onlyCandidate == nil)
        #expect(try choice.accept(.quiet(mine)) == mine)
    }

    @Test func acceptsAnUnknownQuietRecorderOnlyWhenAlone() throws {
        var choice = RecorderChoice(serial: "883A", known: nil)
        #expect(try choice.accept(.quiet(mine)) == nil)
        #expect(choice.onlyCandidate == mine)
        #expect(try choice.accept(.quiet(other)) == nil)
        #expect(choice.onlyCandidate == nil)
    }
}
