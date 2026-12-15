import Fixtures
import Foundation
import PlaudProtocol
import Testing

@testable import plaud_bridge

struct FakeNote {
    let id: Int
    let title: String
    let text: String
    let file: String
    let folder: Int
    let duration: Double
}

final class FakeOpenWhispr {
    var isOpen = true
    var opensAfterChecks: Int?
    var folders: [[String: Any]] = [
        ["id": 1, "name": "Personal", "is_default": 1, "space_id": 2]
    ]
    var notes: [FakeNote] = []
    var transcripts: [(status: Int, body: [String: Any])] = []
    var rawAnswer: Data?
    var sendError: URLError?
    var losesNoteAnswer = false
    var requests: [URLRequest] = []
    var duringTranscription: @MainActor () async -> Void = {}

    var transcribedFiles: [String] {
        requests.filter { $0.url?.path() == "/v1/transcribe" }
            .compactMap { Self.body(of: $0)["path"] as? String }
            .map { URL(filePath: $0).lastPathComponent }
    }

    var client: OpenWhisprClient {
        OpenWhisprClient {
            if let checks = self.opensAfterChecks {
                self.opensAfterChecks = checks - 1
                self.isOpen = checks <= 1
            }
            return self.isOpen ? BridgeAddress(port: 8200, token: "invented") : nil
        } send: {
            try await self.answer($0)
        }
    }

    static func body(of request: URLRequest) -> [String: Any] {
        let json = request.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) }
        return json as? [String: Any] ?? [:]
    }

    private func answer(_ request: URLRequest) async throws -> (Data, URLResponse) {
        requests.append(request)
        if let sendError { throw sendError }
        if let rawAnswer { return try reply(200, rawAnswer, to: request) }
        let body = Self.body(of: request)
        switch request.url?.path() {
        case "/v1/folders/list":
            return try reply(200, ["data": folders], to: request)
        case "/v1/folders/create":
            let folder: [String: Any] = [
                "id": 9, "name": body["name"] ?? "", "is_default": 0, "space_id": 2,
            ]
            folders.append(folder)
            return try reply(201, ["data": folder], to: request)
        case "/v1/notes/list":
            let items = URLComponents(string: request.url?.absoluteString ?? "")?.queryItems ?? []
            let limit = items.first { $0.name == "limit" }?.value.flatMap(Int.init) ?? 100
            let folder = items.first { $0.name == "folder_id" }?.value.flatMap(Int.init)
            let found = notes.reversed().filter { $0.folder == folder }.prefix(limit)
                .map { ["id": $0.id, "source_file": $0.file] as [String: Any] }
            return try reply(200, ["data": found], to: request)
        case "/v1/transcribe":
            await duringTranscription()
            let next =
                transcripts.isEmpty
                ? (status: 200, body: ["data": ["text": "invented words"]])
                : transcripts.removeFirst()
            return try reply(next.status, next.body, to: request)
        case "/v1/notes/create":
            let note = FakeNote(
                id: notes.count + 1, title: body["title"] as? String ?? "",
                text: body["content"] as? String ?? "",
                file: body["source_file"] as? String ?? "",
                folder: body["folder_id"] as? Int ?? 0,
                duration: body["audio_duration_seconds"] as? Double ?? 0)
            notes.append(note)
            if losesNoteAnswer {
                losesNoteAnswer = false
                throw URLError(.timedOut)
            }
            return try reply(201, ["data": ["id": note.id]], to: request)
        default:
            return try reply(
                404, ["error": ["code": "not_found", "message": "Not found"]], to: request)
        }
    }

    private func reply(
        _ status: Int, _ body: [String: Any], to request: URLRequest
    ) throws -> (Data, URLResponse) {
        try reply(status, JSONSerialization.data(withJSONObject: body), to: request)
    }

    private func reply(
        _ status: Int, _ body: Data, to request: URLRequest
    ) throws -> (Data, URLResponse) {
        let url = try #require(request.url)
        let response = try #require(
            HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil))
        return (body, response)
    }
}

func refusal(_ status: Int, _ message: String) -> (status: Int, body: [String: Any]) {
    (status, ["error": ["code": "any", "message": message]])
}

final class DeliveryQueueTests {
    private let root = FileManager.default.temporaryDirectory
        .appending(path: UUID().uuidString, directoryHint: .isDirectory)
    private let app = FakeOpenWhispr()
    private var messages: [String] = []
    private let first = "2026-01-02 03.04.05.ogg"
    private let second = "2026-01-03 03.04.05.ogg"

    init() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: root)
    }

    private func file(_ name: String) throws -> URL {
        let file = root.appending(path: name, directoryHint: .notDirectory)
        try oggFixture().write(to: file)
        return file
    }

    private func log() throws -> DeliveryLog {
        try DeliveryLog(folder: root.appending(path: "support"))
    }

    private func queue(_ log: DeliveryLog) -> DeliveryQueue {
        DeliveryQueue(client: app.client, log: log, interval: .zero, retryDelay: .zero) {
            if let text = $0.terminalText { self.messages.append(text) }
        }
    }

    private func settle(until condition: () -> Bool) async throws {
        for _ in 0..<2_000 where !condition() { try await Task.sleep(for: .milliseconds(1)) }
        #expect(condition())
    }

    @Test func createsOneNotePerRecordingOldestFirst() async throws {
        let log = try log()
        let queue = queue(log)
        queue.add(try file(second))
        queue.add(try file(first))
        try await queue.deliverAll()
        #expect(app.notes.map(\.title) == ["2026-01-02 03:04", "2026-01-03 03:04"])
        #expect(app.notes.map(\.text) == ["invented words", "invented words"])
        #expect(app.notes.map(\.folder) == [9, 9])
        #expect(app.notes.map(\.duration) == [3, 3])
        #expect(app.notes.first?.file == root.appending(path: first).path)
        #expect(messages == ["Note created: \(first).", "Note created: \(second)."])
        #expect(log.state(of: first) == .delivered)
        #expect(log.noteID(of: second) == 2)
        #expect(try Data(contentsOf: root.appending(path: first)) == oggFixture())
    }

    @Test func waitsForTheAppAndSaysItOnce() async throws {
        app.opensAfterChecks = 6
        let queue = queue(try log())
        queue.add(try file(first))
        let running = Task { try await queue.run() }
        try await settle { app.notes.count == 1 && messages.count == 2 }
        running.cancel()
        #expect(
            messages == [
                "OpenWhispr is not open. Recordings will wait.", "Note created: \(first).",
            ])
    }

    @Test func resumesPendingRecordingsAfterARestart() async throws {
        app.isOpen = false
        let name = first
        let recording = try file(name)
        queue(try log()).add(recording)
        let reopened = try log()
        #expect(reopened.pending() == [name])
        app.isOpen = true
        let queue = queue(reopened)
        queue.add(recording)
        try await queue.deliverAll()
        #expect(app.notes.count == 1)
        #expect(try log().pending().isEmpty)
    }

    @Test func resumesOnlyRecordingsThatWereAlreadyPending() async throws {
        let files = try RecordingFiles(support: root.appending(path: "parts"), music: root)
        let folder = root.appending(path: "Plaud")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for name in [first, second] {
            try oggFixture().write(to: folder.appending(path: name))
        }
        let log = try log()
        let untouched = queue(log)
        untouched.resume(from: files)
        try await untouched.deliverAll()
        #expect(app.requests.isEmpty)
        #expect(log.pending().isEmpty)
        try log.markPending(second)
        try log.markPending("2026-01-04 03.04.05.ogg")
        let resumed = queue(log)
        resumed.resume(from: files)
        try await resumed.deliverAll()
        #expect(app.transcribedFiles == [second])
    }

    @Test func recognizesANoteCreatedBeforeAnInterruption() async throws {
        let recording = try file(first)
        app.folders.append(["id": 9, "name": "Plaud", "is_default": 0, "space_id": 2])
        app.notes = [
            FakeNote(id: 1, title: "", text: "", file: recording.path, folder: 9, duration: 3)
        ]
        app.notes += (2...151).map {
            FakeNote(id: $0, title: "", text: "", file: "/other/\($0)", folder: 9, duration: 1)
        }
        let log = try log()
        let queue = queue(log)
        queue.add(recording)
        try await queue.deliverAll()
        #expect(app.notes.count == 151)
        #expect(app.transcribedFiles.isEmpty)
        #expect(log.noteID(of: first) == 1)
    }

    @Test func doesNotRepeatANoteWhoseAnswerWasLost() async throws {
        app.losesNoteAnswer = true
        let queue = queue(try log())
        queue.add(try file(first))
        try await queue.deliverAll()
        #expect(app.notes.count == 1)
    }

    @Test func createsNoNoteWithoutSpeech() async throws {
        app.transcripts = [(200, ["data": ["text": " \n", "warning": "No speech detected"]])]
        let log = try log()
        let queue = queue(log)
        let recording = try file(first)
        queue.add(recording)
        try await queue.deliverAll()
        queue.add(recording)
        try await queue.deliverAll()
        #expect(app.notes.isEmpty)
        #expect(app.folders.count == 1)
        #expect(app.transcribedFiles == [first])
        #expect(messages == ["No speech found in \(first). No note created."])
        #expect(log.state(of: first) == .withoutSpeech)
    }

    @Test func repeatsTheAppsAdviceWhenNoModelIsChosen() async throws {
        app.transcripts = Array(repeating: refusal(400, "Choose\none."), count: 4)
        let queue = queue(try log())
        queue.add(try file(first))
        let running = Task { try await queue.run() }
        try await settle { messages.count == 2 }
        running.cancel()
        #expect(messages == ["Choose one.", "Note created: \(first)."])
    }

    @Test func givesUpAfterThreeFailuresAndContinues() async throws {
        app.transcripts = Array(repeating: refusal(500, "broken"), count: 3)
        let log = try log()
        let queue = queue(log)
        queue.add(try file(first))
        queue.add(try file(second))
        await #expect(throws: BridgeError.deliveryFailed) { try await queue.deliverAll() }
        #expect(app.transcribedFiles == [first, first, first, second])
        #expect(
            messages == [
                "Could not transcribe \(first). It will be tried again next time.",
                "Note created: \(second).",
            ])
        #expect(log.pending() == [first])
    }

    @Test func stopsWhenTheAnswerIsNotUnderstood() async throws {
        app.rawAnswer = Data("<html>".utf8)
        let log = try log()
        let queue = queue(log)
        queue.add(try file(first))
        await #expect(throws: BridgeError.openWhisprNotSupported) { try await queue.run() }
        #expect(log.pending() == [first])
        queue.add(try file(second))
        #expect(log.pending() == [first, second])
    }

    @Test func deliverStopsWhenTheAppIsClosed() async throws {
        app.isOpen = false
        let queue = queue(try log())
        queue.add(try file(first))
        await #expect(throws: BridgeError.openWhisprNotOpen) { try await queue.deliverAll() }
    }

    @Test func downloadsContinueDuringATranscription() async throws {
        var listings = 0
        var saved: [UInt32] = []
        let recordings = [1, 2].map { Recording(sessionID: $0, byteCount: 10) }
        let files = [try file(first), try file(second)]
        let queue = queue(try log())
        app.duringTranscription = {
            while saved.count < 2 {
                if Task.isCancelled { return }
                await Task.yield()
            }
        }
        let running = Task { try await queue.run() }
        let watch = RecordingWatch(interval: .milliseconds(5)) {
            listings > 0
        } connect: {
            listings = 1
        } disconnect: {
        } list: {
            listings += 1
            guard listings < 400 else { throw CancellationError() }
            return listings < 40 ? [recordings[0]] : recordings.reversed()
        } isSaved: {
            saved.contains($0.sessionID)
        } download: { recording, _ in
            saved.append(recording.sessionID)
            queue.add(files[Int(recording.sessionID) - 1])
        } report: { _ in
        }
        let watching = Task { try await watch.run() }
        try await settle { app.notes.count == 2 }
        watching.cancel()
        running.cancel()
        #expect(saved == [1, 2])
        #expect(app.transcribedFiles == [first, second])
    }
}

struct OpenWhisprClientTests {
    private let app = FakeOpenWhispr()
    private let file = URL(filePath: "/invented/2026-01-02 03.04.05.ogg")

    @Test func knowsOnlyFiveRequests() {
        #expect(
            OpenWhisprClient.Endpoint.allCases.map { "\($0.method) \($0.path)" } == [
                "POST /v1/transcribe", "GET /v1/folders/list", "POST /v1/folders/create",
                "GET /v1/notes/list", "POST /v1/notes/create",
            ])
    }

    @Test func talksOnlyToThisMac() async throws {
        _ = try await app.client.transcribe(file, duration: 60)
        _ = try await app.client.folder()
        _ = try await app.client.existingNote(for: file)
        #expect(app.requests.count == 5)
        for request in app.requests {
            #expect(request.url?.absoluteString.hasPrefix("http://127.0.0.1:8200/v1/") == true)
            #expect(request.url?.absoluteString.contains("invented") == false)
        }
        #expect(app.requests.map(\.timeoutInterval) == [720, 15, 15, 15, 15])
    }

    @Test func neverUsesATeamFolder() async throws {
        let team: [[String: Any]] = [
            ["id": 7, "name": "Plaud", "is_default": 0, "space_id": 3],
            ["id": 8, "name": "Meetings", "is_default": 1, "space_id": 3],
        ]
        app.folders += team
        #expect(try await app.client.folder() == 9)
        app.folders = team
        await #expect(throws: BridgeError.openWhisprNotSupported) {
            try await app.client.folder()
        }
    }

    @Test(arguments: [
        (URLError.Code.cannotConnectToHost, BridgeError.openWhisprNotOpen),
        (.timedOut, .deliveryFailed), (.networkConnectionLost, .deliveryFailed),
    ])
    func explainsConnectionProblems(_ code: URLError.Code, _ expected: BridgeError) async {
        app.sendError = URLError(code)
        await #expect(throws: expected) { try await app.client.folder() }
    }

    @Test(arguments: [
        (401, "Unauthorized", BridgeError.openWhisprNotOpen),
        (404, "Not found", .openWhisprNotSupported), (404, "No file at x", .deliveryFailed),
        (403, "Blocked", .openWhisprRefused("Blocked")), (500, "broken", .deliveryFailed),
    ])
    func explainsRefusals(_ status: Int, _ message: String, _ expected: BridgeError) async {
        app.transcripts = [refusal(status, message)]
        await #expect(throws: expected) { try await app.client.transcribe(file, duration: 1) }
    }
}

struct BridgeAddressTests {
    private let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)

    private func read(_ text: String, permissions: Int = 0o600) throws -> BridgeAddress? {
        FileManager.default.createFile(
            atPath: file.path, contents: Data(text.utf8),
            attributes: [.posixPermissions: permissions])
        defer { try? FileManager.default.removeItem(at: file) }
        return try BridgeAddress.read(from: file)
    }

    @Test func readsTheAddress() throws {
        #expect(
            try read(#"{"version":1,"port":8219,"token":"invented"}"#)
                == BridgeAddress(port: 8219, token: "invented"))
    }

    @Test func aMissingOrUnfinishedFileMeansTheAppIsClosed() throws {
        #expect(try BridgeAddress.read(from: file) == nil)
        #expect(try read("") == nil)
        #expect(try read(#"{"version":1,"po"#) == nil)
    }

    @Test(arguments: [
        #"{"version":2,"port":8200,"token":"invented"}"#,
        #"{"version":1,"port":80,"token":"invented"}"#,
        #"{"version":1,"port":8200,"token":""}"#,
        #"{"version":1,"port":8200,"token":"a\r\nb"}"#, #"{"version":1}"#,
    ])
    func refusesAnUnknownFormat(_ text: String) {
        #expect(throws: BridgeError.openWhisprNotSupported) { try read(text) }
    }

    @Test(arguments: [0o644, 0o620, 0o602])
    func refusesAFileOthersCanUse(_ permissions: Int) {
        #expect(throws: BridgeError.openWhisprNotSupported) {
            try read(#"{"version":1,"port":8200,"token":"invented"}"#, permissions: permissions)
        }
    }

    @Test func refusesALink() throws {
        try FileManager.default.createSymbolicLink(
            at: file, withDestinationURL: URL(filePath: "/etc/hosts"))
        defer { try? FileManager.default.removeItem(at: file) }
        #expect(throws: BridgeError.openWhisprNotSupported) { try BridgeAddress.read(from: file) }
    }
}

struct DeliveryLogTests {
    private let folder = FileManager.default.temporaryDirectory
        .appending(path: UUID().uuidString, directoryHint: .isDirectory)

    @Test func keepsOnlyNamesStatesAndNumbersForTheOwner() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let log = try DeliveryLog(folder: folder)
        try log.markPending("a.ogg")
        try log.markDelivered("b.ogg", noteID: 4)
        let file = folder.appending(path: "deliveries.json")
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: file))
        #expect(
            json as? [String: [String: AnyHashable]] == [
                "a.ogg": ["state": "pending"], "b.ogg": ["state": "delivered", "noteID": 4],
            ])
        let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
        #expect(attributes[.posixPermissions] as? Int == 0o600)
    }

    @Test func setsAnUnreadableListAside() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("broken".utf8).write(to: folder.appending(path: "deliveries.json"))
        #expect(try DeliveryLog(folder: folder).pending().isEmpty)
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        #expect(names.count == 1)
        #expect(names.first?.hasPrefix("deliveries-unreadable-") == true)
    }
}

struct SavedFilesTests {
    @Test func findsOnlyFilesNamedLikeRecordings() throws {
        let root = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: root) }
        let files = try RecordingFiles(
            support: root.appending(path: "support"), music: root.appending(path: "music"))
        #expect(try files.savedFiles().isEmpty)
        let folder = root.appending(path: "music/Plaud")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for name in [
            "2026-01-02 03.04.05.ogg", "song.ogg", "2026-01-02 03.04.05.mp3",
            "2026-13-02 03.04.05.ogg",
        ] {
            try Data().write(to: folder.appending(path: name))
        }
        #expect(
            try files.savedFiles().map(\.lastPathComponent) == ["2026-01-02 03.04.05.ogg"])
    }

    @Test func keepsTheHourInTheTitle() {
        #expect(
            RecordingFiles.title(of: URL(filePath: "/x/2026-03-29 02.30.00.ogg"))
                == "2026-03-29 02:30")
    }

    @Test func understandsTheDeliverCommand() throws {
        #expect(try Commands.Command(["deliver"]) == .deliver)
        #expect(BridgeError.openWhisprNotOpen.exitCode == 8)
        #expect(
            BridgeError.openWhisprNotOpen.message
                == "OpenWhispr is not open. Open it and try again.")
    }
}
