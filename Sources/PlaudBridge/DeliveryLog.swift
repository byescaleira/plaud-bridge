import Foundation

final class DeliveryLog {
    enum State: String, Codable {
        case pending
        case delivered
        case withoutSpeech
    }

    private struct Delivery: Codable {
        let state: State
        var noteID: Int?
    }

    private let file: URL
    private var deliveries: [String: Delivery] = [:]

    init(folder: URL = .applicationSupportDirectory.appending(path: "plaud-bridge")) throws {
        file = folder.appending(path: "deliveries.json")
        try FileManager.default.createDirectory(
            at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        do {
            deliveries = try JSONDecoder().decode(
                [String: Delivery].self, from: Data(contentsOf: file))
        } catch is DecodingError {
            let aside = folder.appending(path: "deliveries-unreadable-\(UUID().uuidString).json")
            try FileManager.default.moveItem(at: file, to: aside)
        }
    }

    func state(of fileName: String) -> State? {
        deliveries[fileName]?.state
    }

    func noteID(of fileName: String) -> Int? {
        deliveries[fileName]?.noteID
    }

    func pending() -> [String] {
        deliveries.filter { $0.value.state == .pending }.keys.sorted()
    }

    func markPending(_ fileName: String) throws {
        try record(Delivery(state: .pending), for: fileName)
    }

    func markDelivered(_ fileName: String, noteID: Int) throws {
        try record(Delivery(state: .delivered, noteID: noteID), for: fileName)
    }

    func markWithoutSpeech(_ fileName: String) throws {
        try record(Delivery(state: .withoutSpeech), for: fileName)
    }

    private func record(_ delivery: Delivery, for fileName: String) throws {
        deliveries[fileName] = delivery
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(deliveries).write(to: file, options: .atomic)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o600], ofItemAtPath: file.path)
    }
}
