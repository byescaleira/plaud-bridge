import Foundation

public struct Recording: Equatable, Sendable {
    public let sessionID: UInt32
    public let byteCount: Int

    public init(sessionID: UInt32, byteCount: Int) {
        self.sessionID = sessionID
        self.byteCount = byteCount
    }

    public var startedAt: Date { Date(timeIntervalSince1970: TimeInterval(sessionID)) }
}

public struct RecordingList: Sendable {
    private static let entrySize = 10

    private var total: Int?
    private var received = 0
    private var entries: [Recording] = []

    public init() {}

    public var isComplete: Bool { total.map { received >= $0 } ?? false }

    public var newestFirst: [Recording] { entries.sorted { $0.sessionID > $1.sessionID } }

    public mutating func append(_ packet: InboundPacket) {
        guard packet.kind == .command(26), let announced = packet.bytes.uint16(at: 7) else {
            return
        }
        let expected = total ?? Int(announced)
        total = expected
        guard let index = packet.bytes.uint16(at: 9), Int(index) == received else { return }
        var offset = 11
        while received < expected,
            let entry = packet.bytes.slice(at: offset, count: Self.entrySize),
            let sessionID = entry.uint32(at: 0), let size = entry.uint32(at: 4)
        {
            if !entries.contains(where: { $0.sessionID == sessionID }) {
                entries.append(Recording(sessionID: sessionID, byteCount: Int(size)))
            }
            received += 1
            offset += Self.entrySize
        }
    }
}
