import Foundation

struct OpenWhisprClient {
    enum Endpoint: CaseIterable {
        case transcribe
        case listFolders
        case createFolder
        case listNotes
        case createNote

        var method: String {
            switch self {
            case .transcribe, .createFolder, .createNote: "POST"
            case .listFolders, .listNotes: "GET"
            }
        }

        var path: String {
            switch self {
            case .transcribe: "/v1/transcribe"
            case .listFolders: "/v1/folders/list"
            case .createFolder: "/v1/folders/create"
            case .listNotes: "/v1/notes/list"
            case .createNote: "/v1/notes/create"
            }
        }
    }

    private struct Answer<Content: Decodable>: Decodable {
        let data: Content
    }

    private struct Refusal: Decodable {
        struct Reason: Decodable {
            let message: String
        }
        let error: Reason
    }

    private struct Transcript: Decodable {
        let text: String
    }

    private struct Folder: Decodable {
        let id: Int
        let name: String
        let isDefault: Int
        let spaceID: Int?

        enum CodingKeys: String, CodingKey {
            case id, name
            case isDefault = "is_default"
            case spaceID = "space_id"
        }
    }

    private struct Note: Decodable {
        let id: Int
        let sourceFile: String?

        enum CodingKeys: String, CodingKey {
            case id
            case sourceFile = "source_file"
        }
    }

    static let folderName = "Plaud"
    static let personalFolderName = "Personal"
    static let noteLimit = 100_000

    var address: @MainActor () throws -> BridgeAddress? = { try BridgeAddress.read() }
    var send: @MainActor (URLRequest) async throws -> (Data, URLResponse) = Self.localSend()

    func transcribe(_ file: URL, duration: TimeInterval) async throws -> String {
        let transcript: Transcript = try await call(
            .transcribe, body: ["path": file.path], timeout: Self.timeLimit(for: duration))
        return transcript.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func existingNote(for file: URL) async throws -> Int? {
        guard let folder = try await personalFolders().existing else { return nil }
        let notes: [Note] = try await call(
            .listNotes,
            query: [
                URLQueryItem(name: "folder_id", value: "\(folder)"),
                URLQueryItem(name: "limit", value: "\(Self.noteLimit)"),
            ])
        return notes.first { $0.sourceFile == file.path }?.id
    }

    func folder() async throws -> Int {
        let personal = try await personalFolders()
        if let existing = personal.existing { return existing }
        let created: Folder = try await call(.createFolder, body: ["name": Self.folderName])
        guard let space = created.spaceID, personal.spaces.contains(space) else {
            throw BridgeError.openWhisprNotSupported
        }
        return created.id
    }

    func createNote(
        title: String, text: String, duration: TimeInterval, file: URL, folder: Int
    ) async throws -> Int {
        let note: Note = try await call(
            .createNote,
            body: [
                "title": title, "content": text, "source_file": file.path,
                "audio_duration_seconds": duration, "folder_id": folder,
            ])
        return note.id
    }

    static func timeLimit(for duration: TimeInterval) -> TimeInterval {
        600 + 2 * duration
    }

    private func personalFolders() async throws -> (existing: Int?, spaces: Set<Int>) {
        let folders: [Folder] = try await call(.listFolders)
        let spaces = Set(
            folders.filter { $0.isDefault == 1 && $0.name == Self.personalFolderName }
                .compactMap(\.spaceID))
        guard !spaces.isEmpty else { throw BridgeError.openWhisprNotSupported }
        let existing = folders.first { folder in
            folder.name == Self.folderName && folder.spaceID.map(spaces.contains) == true
        }
        return (existing?.id, spaces)
    }

    private func call<Content: Decodable>(
        _ endpoint: Endpoint, query: [URLQueryItem] = [], body: [String: Any]? = nil,
        timeout: TimeInterval = 15
    ) async throws -> Content {
        guard let address = try address() else { throw BridgeError.openWhisprNotOpen }
        var parts = URLComponents()
        parts.scheme = "http"
        parts.host = "127.0.0.1"
        parts.port = address.port
        parts.path = endpoint.path
        if !query.isEmpty { parts.queryItems = query }
        guard let url = parts.url else { throw BridgeError.openWhisprNotSupported }
        var request = URLRequest(
            url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        request.httpMethod = endpoint.method
        request.setValue("Bearer \(address.token)", forHTTPHeaderField: "Authorization")
        if let body {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (data, response) = try await answer(to: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 200 || status == 201 {
            guard let answer = try? JSONDecoder().decode(Answer<Content>.self, from: data) else {
                throw BridgeError.openWhisprNotSupported
            }
            return answer.data
        }
        throw Self.failure(status: status, data: data, endpoint: endpoint)
    }

    private func answer(to request: URLRequest) async throws -> (Data, URLResponse) {
        do {
            return try await send(request)
        } catch let error as URLError {
            switch error.code {
            case .cancelled: throw CancellationError()
            case .cannotConnectToHost: throw BridgeError.openWhisprNotOpen
            default: throw BridgeError.deliveryFailed
            }
        }
    }

    private static func failure(status: Int, data: Data, endpoint: Endpoint) -> BridgeError {
        if status == 401 { return .openWhisprNotOpen }
        guard let reason = try? JSONDecoder().decode(Refusal.self, from: data).error.message,
            !(status == 404 && reason == "Not found")
        else { return .openWhisprNotSupported }
        guard endpoint == .transcribe, status == 400 || status == 403 else {
            return .deliveryFailed
        }
        let printable = reason.components(separatedBy: .controlCharacters).joined(separator: " ")
        return .openWhisprRefused(String(printable.prefix(300)))
    }

    private static func localSend() -> @MainActor (URLRequest) async throws -> (Data, URLResponse) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.connectionProxyDictionary = [:]
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        configuration.urlCredentialStorage = nil
        let session = URLSession(
            configuration: configuration, delegate: RedirectRefusal(), delegateQueue: nil)
        return { try await session.data(for: $0) }
    }
}
