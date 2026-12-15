import Foundation

public enum OggValidator {
    private static let table: [UInt32] = (0..<256).map { index in
        (0..<8).reduce(UInt32(index) << 24) { value, _ in
            value & 0x8000_0000 == 0 ? value << 1 : value << 1 ^ 0x04C1_1DB7
        }
    }

    public static func duration(of file: Data) throws -> TimeInterval {
        var offset = 0
        var page = 0
        var preSkip = 0
        var audioStream: UInt32?
        var lastSample: UInt64 = 0
        while offset < file.count {
            guard let header = file.slice(at: offset, count: 27),
                header.slice(at: 0, count: 4) == Data("OggS".utf8), header.byte(at: 4) == 0,
                let segmentCount = header.byte(at: 26),
                let segments = file.slice(at: offset + 27, count: Int(segmentCount)),
                let low = header.uint32(at: 6), let high = header.uint32(at: 10),
                let stream = header.uint32(at: 14), let expected = header.uint32(at: 22)
            else { throw ProtocolError.corruptedAudio(page: page) }
            let bodyStart = 27 + Int(segmentCount)
            let pageSize = bodyStart + segments.reduce(0) { $0 + Int($1) }
            guard var bytes = file.slice(at: offset, count: pageSize) else {
                throw ProtocolError.corruptedAudio(page: page)
            }
            bytes.replaceSubrange(22..<26, with: [0, 0, 0, 0])
            guard checksum(bytes) == expected else {
                throw ProtocolError.corruptedAudio(page: page)
            }
            if page == 0 {
                guard bytes.slice(at: bodyStart, count: 8) == Data("OpusHead".utf8),
                    let skip = bytes.uint16(at: bodyStart + 10)
                else { throw ProtocolError.corruptedAudio(page: page) }
                preSkip = Int(skip)
                audioStream = stream
            }
            let sample = UInt64(low) | UInt64(high) << 32
            if stream == audioStream, sample != .max { lastSample = max(lastSample, sample) }
            offset += pageSize
            page += 1
        }
        guard page > 2, lastSample > UInt64(preSkip) else {
            throw ProtocolError.corruptedAudio(page: page)
        }
        return Double(lastSample - UInt64(preSkip)) / 48_000
    }

    static func checksum(_ bytes: Data) -> UInt32 {
        bytes.reduce(0) { $0 << 8 ^ table[Int(UInt8(truncatingIfNeeded: $0 >> 24) ^ $1)] }
    }
}
