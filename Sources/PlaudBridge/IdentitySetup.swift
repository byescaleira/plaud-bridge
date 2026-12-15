import Foundation
import PlaudProtocol

protocol AccountService {
    var userID: String { get }
    func serialSignature(_ serial: String) async throws -> Data
    func requestKeys() async throws -> Data
}

struct IdentitySetup {
    enum Outcome {
        case saved
        case alreadySaved
    }

    let store: IdentityStore
    let findRecorder: () async throws -> Advertisement
    let signIn: () async throws -> any AccountService

    func run() async throws -> Outcome {
        if try store.load() != nil { return .alreadySaved }
        if let signature = try store.loadSignature(), let response = try store.loadRawKeyResponse()
        {
            try finish(signature, response)
            return .saved
        }
        guard try !store.keysWereRequested() else { throw BridgeError.keysAlreadyRequested }
        let found = try await findRecorder()
        guard found.isSupported else {
            throw BridgeError.unsupportedProtocol(found.protocolVersion)
        }
        let account = try await signIn()
        let signature = AccountSignature(
            userID: account.userID, serial: found.serial,
            signature: try await account.serialSignature(found.serial))
        try store.saveSignature(signature)
        try finish(signature, await requestKeysOnce(account))
        return .saved
    }

    private func requestKeysOnce(_ account: any AccountService) async throws -> Data {
        let previous = [SIGINT, SIGTERM, SIGHUP].map { ($0, signal($0, SIG_IGN)) }
        defer { for (number, handler) in previous { signal(number, handler) } }
        try store.claimKeyRequest()
        do {
            let response = try await account.requestKeys()
            try store.saveRawKeyResponse(response)
            return response
        } catch BridgeError.offline {
            try store.releaseUnsentKeyRequest()
            throw BridgeError.offline
        }
    }

    private func finish(_ signature: AccountSignature, _ response: Data) throws {
        try store.save(
            DeviceIdentity(
                userID: signature.userID, serial: signature.serial,
                serialSignature: signature.signature,
                privateKeyPEM: PlaudAccount.privateKeyPEM(from: response)))
    }
}
