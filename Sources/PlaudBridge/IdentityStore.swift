import Foundation
import PlaudProtocol
import Security

struct AccountSignature: Codable {
    let userID: String
    let serial: String
    let signature: Data
}

struct DeviceIdentity: Codable {
    let userID: String
    let serial: String
    let serialSignature: Data
    let privateKeyPEM: String
}

struct IdentityStore {
    private enum Item: String {
        case identity
        case signature
        case keyRequest = "key-request"
        case rawKeyResponse = "raw-key-response"
    }

    private let service = "com.byescaleira.plaud-bridge"

    func load() throws -> DeviceIdentity? {
        try read(.identity).map { try JSONDecoder().decode(DeviceIdentity.self, from: $0) }
    }

    func save(_ identity: DeviceIdentity) throws {
        try write(JSONEncoder().encode(identity), to: .identity)
    }

    func loadSignature() throws -> AccountSignature? {
        try read(.signature).map { try JSONDecoder().decode(AccountSignature.self, from: $0) }
    }

    func saveSignature(_ signature: AccountSignature) throws {
        try write(JSONEncoder().encode(signature), to: .signature)
    }

    func keysWereRequested() throws -> Bool {
        try read(.keyRequest) != nil
    }

    func markKeysRequested() throws {
        try write(Data([1]), to: .keyRequest)
    }

    func clearUnsentKeyRequest() throws {
        let status = SecItemDelete(query(.keyRequest) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw BridgeError.keychain(Int(status))
        }
    }

    func loadRawKeyResponse() throws -> Data? {
        try read(.rawKeyResponse)
    }

    func saveRawKeyResponse(_ response: Data) throws {
        try write(response, to: .rawKeyResponse)
    }

    private func query(_ item: Item) -> [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: item.rawValue,
            kSecAttrSynchronizable: false,
        ]
    }

    private func read(_ item: Item) throws -> Data? {
        var request = query(item)
        request[kSecReturnData] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &result)
        switch status {
        case errSecSuccess: return result as? Data
        case errSecItemNotFound: return nil
        default: throw BridgeError.keychain(Int(status))
        }
    }

    private func write(_ value: Data, to item: Item) throws {
        var attributes = query(item)
        attributes[kSecValueData] = value
        attributes[kSecAttrLabel] = "plaud-bridge \(item.rawValue)"
        var status = SecItemAdd(attributes as CFDictionary, nil)
        if status == errSecDuplicateItem {
            status = SecItemUpdate(
                query(item) as CFDictionary, [kSecValueData: value] as CFDictionary)
        }
        guard status == errSecSuccess else { throw BridgeError.keychain(Int(status)) }
    }
}
