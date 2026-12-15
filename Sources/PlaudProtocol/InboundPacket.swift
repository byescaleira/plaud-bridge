import Foundation

public struct InboundPacket: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case command(UInt16)
        case audio
        case unknown
    }

    let bytes: Data

    public init(_ bytes: Data) {
        self.bytes = bytes
    }

    public var kind: Kind {
        switch bytes.byte(at: 0) {
        case 1: bytes.uint16(at: 1).map(Kind.command) ?? .unknown
        case 2: .audio
        default: .unknown
        }
    }
}

public struct HandshakeReply: Equatable, Sendable {
    public let status: Int
    public let protocolVersion: Int?

    public init?(_ packet: InboundPacket) {
        guard packet.kind == .command(1), let status = packet.bytes.byte(at: 3) else { return nil }
        self.status = Int(status)
        protocolVersion = packet.bytes.uint16(at: 4).map(Int.init)
    }
}

public struct DownloadReply: Equatable, Sendable {
    public let status: Int

    public init?(_ packet: InboundPacket, for recording: Recording) {
        guard packet.kind == .command(28), packet.bytes.uint32(at: 3) == recording.sessionID,
            let status = packet.bytes.byte(at: 7)
        else { return nil }
        self.status = Int(status)
    }
}

public struct UnlockCollector: Sendable {
    public enum Event: Equatable, Sendable {
        case waiting
        case secret(Data)
        case wantsPublicKey
        case wantsNewerSession
    }

    private var parts: [Int: Data] = [:]

    public init() {}

    public mutating func accept(_ bytes: Data) -> Event {
        switch bytes.uint16(at: 0) {
        case 0xFE11: return .wantsPublicKey
        case 0xFE30: return .wantsNewerSession
        case 0xFE12: break
        default: return .waiting
        }
        guard let total = bytes.byte(at: 2).map(Int.init), let index = bytes.byte(at: 3),
            let part = bytes.slice(at: 4, count: bytes.count - 4), Int(index) < total
        else { return .waiting }
        parts[Int(index)] = part
        let ordered = (0..<total).compactMap { parts[$0] }
        guard ordered.count == total else { return .waiting }
        return .secret(ordered.reduce(into: Data()) { $0.append($1) })
    }
}
