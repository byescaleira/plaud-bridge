import CommonCrypto
import CryptoKit
import Foundation

public enum AccountResponse {
    private static let transportKey = "8rRmMCskL3NaUiGr-UsmEEeI8NKH-ZfeGbpRGqSLpuI="

    public static func open(_ body: Data) throws -> Data {
        guard let text = String(data: body, encoding: .utf8) else {
            throw ProtocolError.unreadableResponse
        }
        let trimmed = text.trimmingCharacters(in: CharacterSet(charactersIn: "\" \r\n\t"))
        if trimmed.hasPrefix("{") { return Data(trimmed.utf8) }
        guard let key = base64URL(transportKey), let token = base64URL(trimmed) else {
            throw ProtocolError.unreadableResponse
        }
        return try openFernet(token, key: key)
    }

    public static func claims(ofToken token: String) -> [String: Any]? {
        let parts = token.split(separator: ".")
        guard parts.count == 3, let payload = base64URL(String(parts[1])) else { return nil }
        return try? JSONSerialization.jsonObject(with: payload) as? [String: Any]
    }

    static func openFernet(_ token: Data, key: Data) throws -> Data {
        guard key.count == 32, token.byte(at: 0) == 0x80,
            let signed = token.slice(at: 0, count: token.count - 32),
            let mac = token.slice(at: token.count - 32, count: 32),
            let vector = signed.slice(at: 9, count: 16),
            let cipher = signed.slice(at: 25, count: signed.count - 25),
            HMAC<SHA256>.isValidAuthenticationCode(
                mac, authenticating: signed, using: SymmetricKey(data: key.prefix(16)))
        else { throw ProtocolError.unreadableResponse }
        return try decryptCBC(cipher, key: Data(key.suffix(16)), vector: vector)
    }

    static func base64URL(_ text: String) -> Data? {
        var standard = text.replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
            .replacingOccurrences(of: "=", with: "")
        standard += String(repeating: "=", count: (4 - standard.count % 4) % 4)
        return Data(base64Encoded: standard)
    }

    private static func decryptCBC(_ cipher: Data, key: Data, vector: Data) throws -> Data {
        var output = [UInt8](repeating: 0, count: cipher.count + kCCBlockSizeAES128)
        var length = 0
        let status = CCCrypt(
            CCOperation(kCCDecrypt), CCAlgorithm(kCCAlgorithmAES), CCOptions(kCCOptionPKCS7Padding),
            [UInt8](key), key.count, [UInt8](vector), [UInt8](cipher), cipher.count,
            &output, output.count, &length)
        guard status == kCCSuccess else { throw ProtocolError.unreadableResponse }
        return Data(output.prefix(length))
    }
}
