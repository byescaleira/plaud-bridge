import Foundation

public enum RecordingDecryptor {
    private static let chunkSize = 1 << 20

    public static func decrypt(
        _ source: Data, privateKey: DevicePrivateKey, write: (Data) throws -> Void
    ) throws {
        if source.slice(at: 0, count: 4) == Data("OggS".utf8) {
            try forEachChunk(of: source, from: 0, write)
            return
        }
        guard source.slice(at: 0, count: 8) == Data("PLAUD.AI".utf8),
            let version = source.uint16(at: 8), let headerSize = source.uint16(at: 10),
            headerSize >= 512, source.count > Int(headerSize),
            let counter = source.uint32(at: 128), let nonce = source.slice(at: 132, count: 12),
            let segmentSize = source.uint32(at: 144),
            let wrappedKey = source.slice(at: 256, count: 256)
        else { throw ProtocolError.unreadableRecording }
        guard version == 1 else {
            throw ProtocolError.unsupportedRecordingVersion(Int(version))
        }
        guard segmentSize == 0 else {
            throw ProtocolError.unsupportedSegmentSize(Int(segmentSize))
        }
        let contentKey = Data(try privateKey.decrypt(wrappedKey).suffix(32))
        guard var cipher = ChaCha20(key: contentKey, counter: counter, nonce: nonce) else {
            throw ProtocolError.decryptionFailed
        }
        try forEachChunk(of: source, from: Int(headerSize)) { try write(cipher.process($0)) }
    }

    private static func forEachChunk(
        of source: Data, from start: Int, _ body: (Data) throws -> Void
    ) throws {
        var offset = start
        while offset < source.count {
            let length = min(chunkSize, source.count - offset)
            guard let chunk = source.slice(at: offset, count: length) else {
                throw ProtocolError.unreadableRecording
            }
            try autoreleasepool { try body(chunk) }
            offset += length
        }
    }
}
