import Foundation
import PlaudProtocol

struct PlaudAccount {
    private struct Reply {
        let raw: Data
        let json: [String: Any]
    }

    let userID: String
    private let token: String
    private var host: URL
    private let session: URLSession

    init(token: String) throws {
        guard let claims = AccountResponse.claims(ofToken: token),
            let userID = claims["sub"] as? String, !userID.isEmpty
        else { throw BridgeError.accountRequest("the sign-in is not readable") }
        self.token = token
        self.userID = userID
        guard let host = Self.trustedHost("api.plaud.ai") else {
            throw BridgeError.accountRequest("unknown host")
        }
        self.host = host
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30
        session = URLSession(
            configuration: configuration, delegate: RedirectRefusal(), delegateQueue: nil)
    }

    mutating func serialSignature(_ serial: String) async throws -> Data {
        let body = try JSONSerialization.data(withJSONObject: ["sns": [serial]])
        var reply = try parse(await post("/device-app/device/sn-sign", body: body))
        if let region = Self.redirect(in: reply.json) {
            host = region
            reply = try parse(await post("/device-app/device/sn-sign", body: body))
        }
        let data = try Self.payload(of: reply.json)
        guard let signatures = data["signature"] as? [String: Any],
            let match = signatures.first(where: {
                $0.key.caseInsensitiveCompare(serial) == .orderedSame
            }),
            let text = match.value as? String, let signature = Data(base64Encoded: text),
            signature.count == 256
        else { throw BridgeError.accountRequest("no signature for this recorder") }
        return signature
    }

    func requestKeysOnce(store: IdentityStore) async throws -> Data {
        guard try !store.keysWereRequested() else { throw BridgeError.keysAlreadyRequested }
        try store.markKeysRequested()
        do {
            let response = try await post("/device-app/e2ee/gen_key", body: Data("{}".utf8))
            try store.saveRawKeyResponse(response)
            return response
        } catch let error as URLError where Self.neverLeft(error) {
            try store.clearUnsentKeyRequest()
            throw BridgeError.accountRequest("this Mac is offline")
        }
    }

    static func privateKeyPEM(from response: Data) throws -> String {
        guard
            let json = try JSONSerialization.jsonObject(with: AccountResponse.open(response))
                as? [String: Any],
            let text = try payload(of: json)["private_key_base64"] as? String,
            let data = Data(base64Encoded: text, options: .ignoreUnknownCharacters),
            let pem = String(data: data, encoding: .utf8)
        else { throw BridgeError.accountRequest("the keys are not readable") }
        _ = try DevicePrivateKey(pem: pem)
        return pem
    }

    private func post(_ path: String, body: Data) async throws -> Data {
        var request = URLRequest(url: host.appending(path: path))
        request.httpMethod = "POST"
        request.httpBody = body
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("web", forHTTPHeaderField: "app-platform")
        request.setValue("web", forHTTPHeaderField: "edit-from")
        request.setValue("1", forHTTPHeaderField: "X-Encrypt-Response")
        let (data, response) = try await session.data(for: request)
        guard let status = (response as? HTTPURLResponse)?.statusCode, status == 200 else {
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            throw BridgeError.accountRequest("HTTP \(code)")
        }
        return data
    }

    private func parse(_ raw: Data) throws -> Reply {
        guard
            let json = try JSONSerialization.jsonObject(with: AccountResponse.open(raw))
                as? [String: Any]
        else { throw BridgeError.accountRequest("the answer is not readable") }
        return Reply(raw: raw, json: json)
    }

    private static func statusCode(of json: [String: Any]) -> Int? {
        json["status"] as? Int ?? json["code"] as? Int
    }

    private static func payload(of json: [String: Any]) throws -> [String: Any] {
        guard statusCode(of: json) == 0, let data = json["data"] as? [String: Any] else {
            let status = statusCode(of: json).map(String.init) ?? "unknown"
            throw BridgeError.accountRequest("status \(status)")
        }
        return data
    }

    private static func redirect(in json: [String: Any]) -> URL? {
        guard statusCode(of: json) == -302, let data = json["data"] as? [String: Any],
            let domains = data["domains"] as? [String: Any], let api = domains["api"] as? String
        else { return nil }
        return trustedHost(api)
    }

    static func trustedHost(_ text: String) -> URL? {
        let address = text.contains("://") ? text : "https://\(text)"
        guard let parts = URLComponents(string: address), parts.scheme == "https",
            let host = parts.host?.lowercased(), host == "plaud.ai" || host.hasSuffix(".plaud.ai"),
            parts.user == nil, parts.port == nil
        else { return nil }
        return URL(string: "https://\(host)")
    }

    private static func neverLeft(_ error: URLError) -> Bool {
        [
            .notConnectedToInternet, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed,
            .secureConnectionFailed, .serverCertificateUntrusted,
        ].contains(error.code)
    }
}

private final class RedirectRefusal: NSObject, URLSessionTaskDelegate {
    nonisolated func urlSession(
        _ session: URLSession, task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest
    ) async -> URLRequest? {
        nil
    }
}
