import CryptoKit
import Foundation
import Security

@testable import PlaudProtocol

package enum FixtureError: Error { case keyGeneration }

package struct RSAFixture {
    package let publicKey: SecKey
    package let privateKey: DevicePrivateKey
    package let pkcs8PEM: String

    package init() throws {
        let attributes: [CFString: Any] = [
            kSecAttrKeyType: kSecAttrKeyTypeRSA, kSecAttrKeySizeInBits: 2048,
        ]
        guard let key = SecKeyCreateRandomKey(attributes as CFDictionary, nil),
            let publicKey = SecKeyCopyPublicKey(key),
            let pkcs1 = SecKeyCopyExternalRepresentation(key, nil) as Data?
        else { throw FixtureError.keyGeneration }
        self.publicKey = publicKey
        let algorithm = Data([
            0x30, 0x0D, 0x06, 0x09, 0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x01, 0x01, 0x05,
            0x00,
        ])
        let inner = Data([0x02, 0x01, 0x00]) + algorithm + Self.der(0x04, pkcs1)
        let body = Self.der(0x30, inner).base64EncodedString(options: .lineLength64Characters)
        let label = "PRIVATE KEY"
        pkcs8PEM = "-----BEGIN \(label)-----\n\(body)\n-----END \(label)-----\n"
        privateKey = try DevicePrivateKey(pem: pkcs8PEM)
    }

    package func encrypt(_ plain: Data) throws -> Data {
        guard
            let cipher = SecKeyCreateEncryptedData(
                publicKey, .rsaEncryptionPKCS1, plain as CFData, nil)
        else { throw FixtureError.keyGeneration }
        return cipher as Data
    }

    private static func der(_ tag: UInt8, _ value: Data) -> Data {
        Data([tag, 0x82, UInt8(value.count >> 8), UInt8(value.count & 0xFF)]) + value
    }
}

package struct DeviceFixture {
    package init() {}

    package let key = Data((0..<32).map { UInt8($0) })
    package let nonce = Data((100..<112).map { UInt8($0) })
    package let additionalData = Data((200..<212).map { UInt8($0) })

    package func secret(proof: String = "PLAUD.AI") throws -> Data {
        key + nonce + additionalData + (try seal(Data(proof.utf8)))
    }

    package func seal(_ plain: Data) throws -> Data {
        let box = try ChaChaPoly.seal(
            plain, using: SymmetricKey(data: key), nonce: .init(data: nonce),
            authenticating: additionalData)
        return Data([UInt8](box.ciphertext) + [UInt8](box.tag))
    }

    package func open(_ frame: Data) throws -> Data {
        let box = try ChaChaPoly.SealedBox(
            nonce: .init(data: nonce), ciphertext: frame.dropLast(16), tag: frame.suffix(16))
        return try ChaChaPoly.open(
            box, using: SymmetricKey(data: key), authenticating: additionalData)
    }

    package func send(_ packet: Data, sequence: UInt32) throws -> Data {
        try seal(littleEndian(sequence) + packet)
    }
}

package func littleEndian(_ value: UInt32) -> Data {
    var data = Data()
    data.appendLittleEndian(value)
    return data
}

package func littleEndian(_ value: UInt16) -> Data {
    var data = Data()
    data.appendLittleEndian(value)
    return data
}

package func audioPacket(_ recording: Recording, offset: UInt32, _ chunk: Data) -> InboundPacket {
    InboundPacket(
        Data([2]) + littleEndian(recording.sessionID) + littleEndian(offset)
            + Data([UInt8(chunk.count)]) + chunk)
}

package func oggFixture(pages: Int = 3, companionSample: UInt32? = nil) -> Data {
    let head =
        Data("OpusHead".utf8) + Data([1, 1]) + littleEndian(UInt16(312))
        + littleEndian(UInt32(16_000)) + Data([0, 0, 0])
    var file = oggPage(head, index: 0, sample: 0)
    file += oggPage(Data("OpusTags".utf8) + Data(repeating: 0, count: 8), index: 1, sample: 0)
    if let companionSample {
        file += oggPage(Data("PLAUD.AI".utf8), index: 0, sample: companionSample, stream: 8)
    }
    for page in 0..<pages {
        let body = Data((0..<500).map { UInt8(($0 + page) % 251) })
        file += oggPage(body, index: UInt32(page + 2), sample: UInt32(312 + 48_000 * (page + 1)))
    }
    return file
}

private func oggPage(_ body: Data, index: UInt32, sample: UInt32, stream: UInt32 = 7) -> Data {
    let lacing = [UInt8](repeating: 255, count: body.count / 255) + [UInt8(body.count % 255)]
    let start =
        Data("OggS".utf8) + Data([0, 0]) + littleEndian(sample) + littleEndian(UInt32(0))
        + littleEndian(stream) + littleEndian(index)
    let end = Data([UInt8(lacing.count)] + lacing) + body
    let checksum = OggValidator.checksum(start + Data(count: 4) + end)
    return start + littleEndian(checksum) + end
}

package func encryptedRecording(
    _ plain: Data, rsa: RSAFixture, version: UInt16 = 1, segmentSize: UInt32 = 0
) throws -> Data {
    let contentKey = Data((0..<32).map { UInt8(255 - $0) })
    let nonce = Data((10..<22).map { UInt8($0) })
    var header = Data("PLAUD.AI".utf8) + littleEndian(version) + littleEndian(UInt16(512))
    header += Data(count: 128 - header.count) + littleEndian(UInt32(5)) + nonce
    header += littleEndian(segmentSize) + Data(count: 108)
    header += try rsa.encrypt(contentKey)
    guard var cipher = ChaCha20(key: contentKey, counter: 5, nonce: nonce) else {
        throw FixtureError.keyGeneration
    }
    return header + cipher.process(plain)
}
