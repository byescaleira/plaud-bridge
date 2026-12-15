import Fixtures
import Foundation
import Testing

@testable import PlaudProtocol
@testable import plaud_bridge

struct BridgeTests {
    @Test(arguments: [
        "https://api-euc1.plaud.ai", "api.plaud.ai", "https://plaud.ai/path",
    ])
    func trustsOnlyPlaudHosts(_ address: String) {
        #expect(PlaudAccount.trustedHost(address)?.host()?.hasSuffix("plaud.ai") == true)
    }

    @Test(arguments: [
        "http://api.plaud.ai", "https://plaud.ai.example.com", "https://notplaud.ai",
        "https://plaud.ai@example.com", "https://example.com%2F.plaud.ai",
        "https://example.com%23.plaud.ai", "https://user@plaud.ai", "https://api.plaud.ai:8443", "",
    ])
    func refusesOtherHosts(_ address: String) {
        #expect(PlaudAccount.trustedHost(address) == nil)
    }

    @Test func refusesAnUnreadableSignIn() {
        #expect(throws: BridgeError.self) { try PlaudAccount(token: "nope") }
    }

    @Test func usesTheDocumentedExitCodesAndMessages() async {
        #expect(await Commands().run(["identity"]) == 4)
        #expect(await Commands().run([]) == 64)
        #expect(await Commands().run(["download", "0"]) == 64)
        #expect(await Commands().run(["delete", "1"]) == 64)
        #expect(BridgeError.recorderNotFound.exitCode == 2)
        #expect(BridgeError.unsupportedProtocol(30).exitCode == 3)
        #expect(BridgeError.unsupportedProtocol(30).message == "Unsupported protocol 30.")
        #expect(BridgeError.signInCancelled.exitCode == 5)
        #expect(BridgeError.accountRefused(1).exitCode == 6)
        #expect(
            BridgeError.accountRefused(1).message == "The recorder refused this account (status 1)."
        )
        #expect(BridgeError.downloadIncomplete.exitCode == 7)
        #expect(!BridgeError.accountRefused(1).isRetryable)
    }

    @Test func startingOverKeepsWhoeverIsWaiting() async throws {
        let mailbox = Mailbox<Int>()
        mailbox.send(1)
        mailbox.reset()
        let waiting = Task { try await mailbox.next(within: .seconds(5)) }
        try await Task.sleep(for: .milliseconds(20))
        mailbox.reset()
        mailbox.send(2)
        #expect(try await waiting.value == 2)
    }

    @Test func mailboxDeliversTimesOutAndFails() async throws {
        let mailbox = Mailbox<Int>()
        mailbox.send(1)
        #expect(try await mailbox.next(within: .seconds(1)) == 1)
        await #expect(throws: BridgeError.timedOut) {
            try await mailbox.next(within: .milliseconds(20))
        }
        mailbox.send(2)
        mailbox.fail(.disconnected)
        #expect(try await mailbox.next(within: .seconds(1)) == 2)
        await #expect(throws: BridgeError.disconnected) {
            try await mailbox.next(within: .seconds(1))
        }
    }

    @Test func stopsWaitingWhenCancelled() async throws {
        let mailbox = Mailbox<Int>()
        let start = ContinuousClock.now
        let waiting = Task { try await mailbox.next(within: .seconds(60)) }
        try await Task.sleep(for: .milliseconds(10))
        waiting.cancel()
        await #expect(throws: CancellationError.self) { try await waiting.value }
        #expect(start.duration(to: .now) < .seconds(3))
        mailbox.send(1)
        #expect(try await mailbox.next(within: .seconds(1)) == 1)
    }
}

struct RecordingFilesTests {
    private let root = FileManager.default.temporaryDirectory
        .appending(path: UUID().uuidString, directoryHint: .isDirectory)
    private let rsa: RSAFixture

    init() throws {
        rsa = try RSAFixture()
    }

    private func prepared(_ content: Data) throws -> (RecordingFiles, Recording) {
        let files = try RecordingFiles(
            support: root.appending(path: "support"), music: root.appending(path: "music"))
        let recording = Recording(sessionID: 1_700_000_000, byteCount: content.count)
        let partial = try files.openPartial(for: recording)
        try partial.handle.write(contentsOf: content)
        try partial.handle.close()
        return (files, recording)
    }

    @Test func deliversACheckedRecording() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let (files, recording) = try prepared(encryptedRecording(oggFixture(), rsa: rsa))
        #expect(try files.openPartial(for: recording).position == recording.byteCount)
        #expect(try files.finish(recording, privateKey: rsa.privateKey) == 3)
        #expect(try Data(contentsOf: files.finalFile(for: recording)) == oggFixture())
        #expect(!FileManager.default.fileExists(atPath: files.partialFile(for: recording).path))
    }

    @Test func deliversNothingWhenTheAudioIsCorrupted() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var content = try encryptedRecording(oggFixture(), rsa: rsa)
        content[content.count - 3] ^= 1
        let (files, recording) = try prepared(content)
        #expect(throws: BridgeError.self) {
            try files.finish(recording, privateKey: rsa.privateKey)
        }
        #expect(!FileManager.default.fileExists(atPath: files.finalFile(for: recording).path))
        #expect(try files.openPartial(for: recording).position == 0)
    }

    @Test func neverOverwritesAFile() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let (files, recording) = try prepared(encryptedRecording(oggFixture(), rsa: rsa))
        let final = files.finalFile(for: recording)
        try FileManager.default.createDirectory(
            at: final.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("mine".utf8).write(to: final)
        #expect(throws: (any Error).self) {
            try files.finish(recording, privateKey: rsa.privateKey)
        }
        #expect(try Data(contentsOf: final) == Data("mine".utf8))
    }
}
