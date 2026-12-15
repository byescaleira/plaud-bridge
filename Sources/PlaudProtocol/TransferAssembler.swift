import Foundation

public struct TransferAssembler: Sendable {
    public enum Event: Equatable, Sendable {
        case ignored
        case progress(Data)
        case gap
        case finished
    }

    private let recording: Recording
    public private(set) var position: Int

    public init(recording: Recording, position: Int) {
        self.recording = recording
        self.position = position
    }

    public var isComplete: Bool { position == recording.byteCount }

    public mutating func accept(_ packet: InboundPacket) -> Event {
        let bytes = packet.bytes
        if packet.kind == .command(29) {
            return bytes.uint32(at: 3) == recording.sessionID ? .finished : .ignored
        }
        guard packet.kind == .audio, bytes.uint32(at: 1) == recording.sessionID,
            let offset = bytes.uint32(at: 5)
        else { return .ignored }
        if offset == .max { return .finished }
        if Int(offset) < position { return .ignored }
        guard Int(offset) == position, let length = bytes.byte(at: 9),
            let chunk = bytes.slice(at: 10, count: Int(length)),
            position + chunk.count <= recording.byteCount
        else { return .gap }
        position += chunk.count
        return .progress(chunk)
    }
}
