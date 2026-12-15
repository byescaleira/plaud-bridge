import Fixtures
import Foundation
import Testing

@testable import PlaudProtocol

struct PacketTests {
    @Test func onlyReadOnlyCommandsExist() {
        #expect(OutboundCommand.allCases.map(\.rawValue) == [0xFE10, 1, 26, 28, 29])
    }

    @Test func buildsTheHandshake() throws {
        let packet = try OutboundPacket.handshake(userID: "abc", confirming: false)
        #expect(packet.bytes.prefix(6) == Data([1, 1, 0, 2, 0, 0]))
        #expect(packet.bytes.dropFirst(6) == Data(("abc" + String(repeating: "0", count: 29)).utf8))
        let second = try OutboundPacket.handshake(userID: "abc", confirming: true)
        #expect(second.bytes.byte(at: 5) == 1)
    }

    @Test(arguments: ["", String(repeating: "a", count: 33), "a b", "é"])
    func rejectsInvalidUserIDs(_ userID: String) {
        #expect(throws: ProtocolError.invalidUserID) {
            try OutboundPacket.handshake(userID: userID, confirming: false)
        }
    }

    @Test func buildsListDownloadAndStop() {
        let list = OutboundPacket.listRecordings(now: Date(timeIntervalSince1970: 0x0102_0304))
        #expect(list.bytes == Data([1, 26, 0, 4, 3, 2, 1, 0, 0, 0, 0, 0]))
        let recording = Recording(sessionID: 1, byteCount: 0x0400)
        #expect(
            OutboundPacket.startDownload(recording, from: 0x10).bytes
                == Data([1, 28, 0, 1, 0, 0, 0, 0x10, 0, 0, 0, 0, 4, 0, 0]))
        #expect(OutboundPacket.stopDownload.bytes == Data([1, 29, 0]))
    }

    @Test func splitsTheSignature() throws {
        let signature = Data((0..<256).map { UInt8($0) })
        let frames = try OutboundFrame.signature(signature)
        #expect(frames.map(\.bytes.count) == [104, 104, 60])
        #expect(frames[2].bytes.prefix(4) == Data([0x10, 0xFE, 3, 2]))
        #expect(frames.reduce(Data()) { $0 + $1.bytes.dropFirst(4) } == signature)
        #expect(throws: ProtocolError.invalidSignature) { try OutboundFrame.signature(Data([1])) }
    }

    @Test func joinsSecretPartsInAnyOrder() {
        var collector = UnlockCollector()
        #expect(collector.accept(Data([0x12, 0xFE, 2, 1, 7, 8])) == .waiting)
        #expect(collector.accept(Data([0x12, 0xFE, 2, 0, 5, 6])) == .secret(Data([5, 6, 7, 8])))
        #expect(collector.accept(Data([0x11, 0xFE, 1, 0])) == .wantsPublicKey)
        #expect(collector.accept(Data([0x30, 0xFE, 1, 0])) == .wantsNewerSession)
        #expect(collector.accept(Data([1])) == .waiting)
    }

    @Test func readsReplies() throws {
        let handshake = try #require(
            HandshakeReply(InboundPacket(Data([1, 1, 0, 0, 0x14, 0, 1, 0]))))
        #expect(handshake.status == 0)
        #expect(handshake.protocolVersion == 20)
        let recording = Recording(sessionID: 9, byteCount: 1)
        let accepted = InboundPacket(Data([1, 28, 0, 9, 0, 0, 0, 3]))
        #expect(DownloadReply(accepted, for: recording)?.status == 3)
        #expect(DownloadReply(accepted, for: Recording(sessionID: 8, byteCount: 1)) == nil)
    }
}
