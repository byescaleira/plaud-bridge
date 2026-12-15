import Foundation
import PlaudProtocol

struct PlaudAccount: AccountService {
    let userID: String
    private let token: String
    private let host: URL
    private let session: URLSession
    private let regions = Regions()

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

    func serialSignature(_ serial: String) async throws -> Data {
        let path = "/device-app/device/sn-sign"
        let body = try JSONSerialization.data(withJSONObject: ["sns": [serial]])
        var json = try parse(await accepted(post(path, body: body, to: host)))
        if let region = Self.redirect(in: json) {
            regions.current = region
            json = try parse(await accepted(post(path, body: body, to: region)))
        }
        let data = try Self.payload(of: json)
        guard let signatures = data["signature"] as? [String: Any],
            let match = signatures.first(where: {
                $0.key.caseInsensitiveCompare(serial) == .orderedSame
            }),
            let text = match.value as? String, let signature = Data(base64Encoded: text),
            signature.count == 256
        else { throw BridgeError.accountRequest("no signature for this recorder") }
        return signature
    }

    func requestKeys() async throws -> Data {
        do {
            return try await post(
                "/device-app/e2ee/gen_key", body: Data("{}".utf8), to: regions.current ?? host
            ).body
        } catch let error as URLError where Self.neverLeft(error) {
            throw BridgeError.offline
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

    private func post(
        _ path: String, body: Data, to host: URL
    ) async throws -> (status: Int, body: Data) {
        var request = URLRequest(url: host.appending(path: path))
        request.httpMethod = "POST"
        request.httpBody = body
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("web", forHTTPHeaderField: "app-platform")
        request.setValue("web", forHTTPHeaderField: "edit-from")
        request.setValue("1", forHTTPHeaderField: "X-Encrypt-Response")
        let (data, response) = try await session.data(for: request)
        return ((response as? HTTPURLResponse)?.statusCode ?? 0, data)
    }

    private func accepted(_ reply: (status: Int, body: Data)) throws -> Data {
        guard reply.status == 200 else {
            throw BridgeError.accountRequest("HTTP \(reply.status)")
        }
        return reply.body
    }

    private func parse(_ raw: Data) throws -> [String: Any] {
        guard
            let json = try JSONSerialization.jsonObject(with: AccountResponse.open(raw))
                as? [String: Any]
        else { throw BridgeError.accountRequest("the answer is not readable") }
        return json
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
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789.-")
        guard let parts = URLComponents(string: address), parts.scheme == "https",
            let host = parts.percentEncodedHost?.lowercased(),
            host.unicodeScalars.allSatisfy(allowed.contains),
            host == "plaud.ai" || host.hasSuffix(".plaud.ai"),
            parts.user == nil, parts.port == nil,
            let url = URL(string: "https://\(host)"), url.host() == host
        else { return nil }
        return url
    }

    private static func neverLeft(_ error: URLError) -> Bool {
        [.notConnectedToInternet, .cannotFindHost, .dnsLookupFailed].contains(error.code)
    }
}

private final class Regions {
    var current: URL?
}

private final class RedirectRefusal: NSObject, URLSessionTaskDelegate {
    nonisolated func urlSession(
        _ session: URLSession, task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest
    ) async -> URLRequest? {
        nil
    }
}
