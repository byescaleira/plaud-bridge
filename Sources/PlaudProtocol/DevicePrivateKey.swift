import Foundation
import Security

public struct DevicePrivateKey: Equatable, Sendable {
    private let pkcs1: Data

    public init(pem: String) throws {
        let body =
            pem
            .components(separatedBy: .newlines)
            .filter { !$0.hasPrefix("-----") }
            .joined()
        guard let der = Data(base64Encoded: body, options: .ignoreUnknownCharacters) else {
            throw ProtocolError.invalidPrivateKey
        }
        pkcs1 = pem.contains("BEGIN RSA PRIVATE KEY") ? der : try Self.unwrapPKCS8(der)
        _ = try makeKey()
    }

    public func decrypt(_ cipher: Data) throws -> Data {
        guard
            let plain = SecKeyCreateDecryptedData(
                try makeKey(), .rsaEncryptionPKCS1, cipher as CFData, nil)
        else { throw ProtocolError.decryptionFailed }
        return plain as Data
    }

    private func makeKey() throws -> SecKey {
        let attributes: [CFString: Any] = [
            kSecAttrKeyType: kSecAttrKeyTypeRSA,
            kSecAttrKeyClass: kSecAttrKeyClassPrivate,
        ]
        guard let key = SecKeyCreateWithData(pkcs1 as CFData, attributes as CFDictionary, nil)
        else { throw ProtocolError.invalidPrivateKey }
        return key
    }

    private static func unwrapPKCS8(_ der: Data) throws -> Data {
        var outer = DERReader(der)
        var inner = DERReader(try outer.read(tag: 0x30))
        _ = try inner.read(tag: 0x02)
        _ = try inner.read(tag: 0x30)
        return try inner.read(tag: 0x04)
    }
}

private struct DERReader {
    private let data: Data
    private var offset = 0

    init(_ data: Data) {
        self.data = data
    }

    mutating func read(tag: UInt8) throws -> Data {
        guard data.byte(at: offset) == tag, let first = data.byte(at: offset + 1) else {
            throw ProtocolError.invalidPrivateKey
        }
        offset += 2
        var length = Int(first)
        if first >= 0x80 {
            let size = Int(first & 0x7F)
            guard (1...4).contains(size), let field = data.slice(at: offset, count: size) else {
                throw ProtocolError.invalidPrivateKey
            }
            length = field.reduce(0) { $0 << 8 | Int($1) }
            offset += size
        }
        guard let value = data.slice(at: offset, count: length) else {
            throw ProtocolError.invalidPrivateKey
        }
        offset += length
        return value
    }
}
