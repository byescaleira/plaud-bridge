import Fixtures
import Foundation
import Testing

@testable import PlaudProtocol

struct RecordingFileTests {
    private func hex(_ text: String) -> Data {
        let digits = text.filter(\.isHexDigit)
        return Data(
            stride(from: 0, to: digits.count, by: 2).compactMap { offset in
                let start = digits.index(digits.startIndex, offsetBy: offset)
                return UInt8(digits[start..<digits.index(start, offsetBy: 2)], radix: 16)
            })
    }

    @Test func matchesTheRFC8439Vector() throws {
        let nonce = hex("000000000000004a00000000")
        var cipher = try #require(
            ChaCha20(key: Data((0..<32).map { UInt8($0) }), counter: 1, nonce: nonce))
        let plain = Data(
            ("Ladies and Gentlemen of the class of '99: If I could offer you only one tip for "
                + "the future, sunscreen would be it.").utf8)
        #expect(
            cipher.process(plain)
                == hex(
                    """
                    6e2e359a2568f98041ba0728dd0d6981 e97e7aec1d4360c20a27afccfd9fae0b
                    f91b65c5524733ab8f593dabcd62b357 1639d624e65152ab8f530c359f0861d8
                    07ca0dbf500d6a6156a38e088a22b65e 52bc514d16ccf806818ce91ab7793736
                    5af90bbf74a35be6b40b8eedf2785e42 874d
                    """))
    }

    @Test func decryptsAcrossChunks() throws {
        let rsa = try RSAFixture()
        let plain = Data((0..<(1 << 20) + 777).map { UInt8(truncatingIfNeeded: $0 &* 31) })
        var output = Data()
        try RecordingDecryptor.decrypt(
            encryptedRecording(plain, rsa: rsa), privateKey: rsa.privateKey
        ) { output += $0 }
        #expect(output == plain)
    }

    @Test func passesOggThrough() throws {
        let rsa = try RSAFixture()
        var output = Data()
        try RecordingDecryptor.decrypt(oggFixture(), privateKey: rsa.privateKey) { output += $0 }
        #expect(output == oggFixture())
    }

    @Test func refusesUnknownRecordings() throws {
        let rsa = try RSAFixture()
        #expect(throws: ProtocolError.unreadableRecording) {
            try RecordingDecryptor.decrypt(Data(count: 900), privateKey: rsa.privateKey) { _ in }
        }
        #expect(throws: ProtocolError.unsupportedRecordingVersion(2)) {
            try RecordingDecryptor.decrypt(
                encryptedRecording(Data([1]), rsa: rsa, version: 2), privateKey: rsa.privateKey
            ) { _ in }
        }
        #expect(throws: ProtocolError.unsupportedSegmentSize(80)) {
            try RecordingDecryptor.decrypt(
                encryptedRecording(Data([1]), rsa: rsa, segmentSize: 80), privateKey: rsa.privateKey
            ) { _ in }
        }
    }

    @Test func measuresAValidFile() throws {
        #expect(OggValidator.checksum(Data("123456789".utf8)) == 0x89A1_897F)
        #expect(try OggValidator.duration(of: oggFixture(pages: 3)) == 3)
    }

    @Test func measuresOnlyTheAudioStream() throws {
        let file = oggFixture(pages: 3, companionSample: 480_000)
        #expect(try OggValidator.duration(of: file) == 3)
    }

    @Test func rejectsCorruptedAndTruncatedFiles() {
        var corrupted = oggFixture()
        corrupted[corrupted.count - 1] ^= 1
        #expect(throws: ProtocolError.corruptedAudio(page: 4)) {
            try OggValidator.duration(of: corrupted)
        }
        #expect(throws: ProtocolError.self) {
            try OggValidator.duration(of: oggFixture().dropLast(10))
        }
        #expect(throws: ProtocolError.self) { try OggValidator.duration(of: Data()) }
    }
}
