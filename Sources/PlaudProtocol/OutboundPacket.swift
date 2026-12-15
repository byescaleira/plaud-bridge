import Foundation

enum OutboundCommand: UInt16, CaseIterable {
    case signature = 0xFE10
    case handshake = 1
    case listRecordings = 26
    case startDownload = 28
    case stopDownload = 29
}

public struct OutboundPacket: Equatable, Sendable {
    let bytes: Data

    private init(_ command: OutboundCommand, payload: Data = Data()) {
        var bytes = Data([1])
        bytes.appendLittleEndian(command.rawValue)
        bytes.append(payload)
        self.bytes = bytes
    }

    public static func handshake(userID: String, confirming: Bool) throws -> OutboundPacket {
        let token = Data(userID.utf8)
        guard !token.isEmpty, token.count <= 32, token.allSatisfy({ $0 > 0x20 && $0 < 0x7F }) else {
            throw ProtocolError.invalidUserID
        }
        var payload = Data([2, 0, confirming ? 1 : 0])
        payload.append(token)
        payload.append(Data(repeating: UInt8(ascii: "0"), count: 32 - token.count))
        return OutboundPacket(.handshake, payload: payload)
    }

    public static func listRecordings(now: Date) -> OutboundPacket {
        var payload = Data()
        payload.appendLittleEndian(UInt32(clamping: Int(now.timeIntervalSince1970)))
        payload.appendLittleEndian(UInt32(0))
        payload.append(0)
        return OutboundPacket(.listRecordings, payload: payload)
    }

    public static func startDownload(_ recording: Recording, from offset: Int) -> OutboundPacket {
        var payload = Data()
        payload.appendLittleEndian(recording.sessionID)
        payload.appendLittleEndian(UInt32(clamping: offset))
        payload.appendLittleEndian(UInt32(clamping: recording.byteCount))
        return OutboundPacket(.startDownload, payload: payload)
    }

    public static let stopDownload = OutboundPacket(.stopDownload)
}

public struct OutboundFrame: Equatable, Sendable {
    public let bytes: Data

    init(sealed bytes: Data) {
        self.bytes = bytes
    }

    public static func signature(_ signature: Data) throws -> [OutboundFrame] {
        guard signature.count == 256 else { throw ProtocolError.invalidSignature }
        let blockSize = 100
        let total = (signature.count + blockSize - 1) / blockSize
        return try (0..<total).map { index in
            let offset = index * blockSize
            let length = min(blockSize, signature.count - offset)
            guard let block = signature.slice(at: offset, count: length) else {
                throw ProtocolError.invalidSignature
            }
            var bytes = Data()
            bytes.appendLittleEndian(OutboundCommand.signature.rawValue)
            bytes.append(UInt8(total))
            bytes.append(UInt8(index))
            bytes.append(block)
            return OutboundFrame(sealed: bytes)
        }
    }
}
