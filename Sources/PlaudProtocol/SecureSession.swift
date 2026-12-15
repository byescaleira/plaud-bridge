import CryptoKit
import Foundation

public struct SecureSession: Sendable {
    private static let proof = Data("PLAUD.AI".utf8)

    private let key: SymmetricKey
    private let nonce: ChaChaPoly.Nonce
    private let additionalData: Data
    private var lastSent: UInt32 = 1
    private var lastReceived: UInt32?

    public init(secret: Data, privateKey: DevicePrivateKey) throws {
        let plain = try privateKey.decrypt(secret)
        guard let keyBytes = plain.slice(at: 0, count: 32),
            let nonceBytes = plain.slice(at: 32, count: 12),
            let additionalData = plain.slice(at: 44, count: 12),
            let sealedProof = plain.slice(at: 56, count: plain.count - 56),
            let nonce = try? ChaChaPoly.Nonce(data: nonceBytes)
        else { throw ProtocolError.invalidSessionSecret }
        key = SymmetricKey(data: keyBytes)
        self.nonce = nonce
        self.additionalData = additionalData
        guard openBox(sealedProof) == Self.proof else {
            throw ProtocolError.invalidSessionSecret
        }
    }

    public mutating func seal(_ packet: OutboundPacket) throws -> OutboundFrame {
        lastSent += 1
        var plain = Data()
        plain.appendLittleEndian(lastSent)
        plain.append(packet.bytes)
        let box = try ChaChaPoly.seal(
            plain, using: key, nonce: nonce, authenticating: additionalData)
        return OutboundFrame(sealed: box.ciphertext + box.tag)
    }

    public mutating func unseal(_ data: Data) -> InboundPacket? {
        guard let plain = openBox(data), let sequence = plain.uint32(at: 0) else { return nil }
        if let lastReceived, sequence <= lastReceived { return nil }
        lastReceived = sequence
        return plain.slice(at: 4, count: plain.count - 4).map(InboundPacket.init)
    }

    private func openBox(_ data: Data) -> Data? {
        guard let cipher = data.slice(at: 0, count: data.count - 16),
            let tag = data.slice(at: data.count - 16, count: 16),
            let box = try? ChaChaPoly.SealedBox(nonce: nonce, ciphertext: cipher, tag: tag)
        else { return nil }
        return try? ChaChaPoly.open(box, using: key, authenticating: additionalData)
    }
}
