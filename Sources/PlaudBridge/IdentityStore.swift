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

protocol Vault {
    func read(_ name: String) throws -> Data?
    func add(_ value: Data, to name: String) throws -> Bool
    func replace(_ value: Data, in name: String) throws
    func remove(_ name: String) throws
}

struct IdentityStore {
    private enum Item: String {
        case identity
        case signature
        case keyRequest = "key-request"
        case rawKeyResponse = "raw-key-response"
        case recorder
    }

    private let vault: any Vault

    init(vault: any Vault = KeychainVault()) {
        self.vault = vault
    }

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

    func claimKeyRequest() throws {
        guard try vault.add(Data([1]), to: Item.keyRequest.rawValue) else {
            throw BridgeError.keysAlreadyRequested
        }
    }

    func releaseUnsentKeyRequest() throws {
        try vault.remove(Item.keyRequest.rawValue)
    }

    func loadRawKeyResponse() throws -> Data? {
        try read(.rawKeyResponse)
    }

    func saveRawKeyResponse(_ response: Data) throws {
        try write(response, to: .rawKeyResponse)
    }

    func loadRecorder() throws -> UUID? {
        try read(.recorder).flatMap { String(data: $0, encoding: .utf8) }.flatMap(UUID.init)
    }

    func saveRecorder(_ identifier: UUID) throws {
        try write(Data(identifier.uuidString.utf8), to: .recorder)
    }

    private func read(_ item: Item) throws -> Data? {
        try vault.read(item.rawValue)
    }

    private func write(_ value: Data, to item: Item) throws {
        guard try !vault.add(value, to: item.rawValue) else { return }
        try vault.replace(value, in: item.rawValue)
    }
}

struct KeychainVault: Vault {
    private let service = "com.byescaleira.plaud-bridge"

    func read(_ name: String) throws -> Data? {
        var request = query(name)
        request[kSecReturnData] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        try check(status)
        return result as? Data
    }

    func add(_ value: Data, to name: String) throws -> Bool {
        var attributes = query(name)
        attributes[kSecValueData] = value
        attributes[kSecAttrLabel] = "plaud-bridge \(name)"
        let status = SecItemAdd(attributes as CFDictionary, nil)
        if status == errSecDuplicateItem { return false }
        try check(status)
        return true
    }

    func replace(_ value: Data, in name: String) throws {
        try check(
            SecItemUpdate(query(name) as CFDictionary, [kSecValueData: value] as CFDictionary))
    }

    func remove(_ name: String) throws {
        let status = SecItemDelete(query(name) as CFDictionary)
        if status != errSecItemNotFound { try check(status) }
    }

    private func check(_ status: OSStatus) throws {
        guard status == errSecSuccess else { throw BridgeError.keychain(Int(status)) }
    }

    private func query(_ name: String) -> [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: name,
            kSecAttrSynchronizable: false,
        ]
    }
}
