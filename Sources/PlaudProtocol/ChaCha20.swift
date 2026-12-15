import Foundation

struct ChaCha20 {
    static let blockSize = 64

    private var state: [UInt32]

    init?(key: Data, counter: UInt32, nonce: Data) {
        guard key.count == 32, nonce.count == 12 else { return nil }
        let keyWords = (0..<8).compactMap { key.uint32(at: $0 * 4) }
        let nonceWords = (0..<3).compactMap { nonce.uint32(at: $0 * 4) }
        state = [0x6170_7865, 0x3320_646E, 0x7962_2D32, 0x6B20_6574] + keyWords + [counter]
        state += nonceWords
    }

    mutating func process(_ input: Data) -> Data {
        var output = [UInt8](input)
        var working = [UInt32](repeating: 0, count: 16)
        var offset = 0
        while offset < output.count {
            fillBlock(&working)
            let length = min(Self.blockSize, output.count - offset)
            for index in 0..<length {
                let word = working[index >> 2]
                output[offset + index] ^= UInt8(truncatingIfNeeded: word >> UInt32((index & 3) * 8))
            }
            state[12] &+= 1
            offset += Self.blockSize
        }
        return Data(output)
    }

    private func fillBlock(_ block: inout [UInt32]) {
        for index in 0..<16 { block[index] = state[index] }
        for _ in 0..<10 {
            Self.quarterRound(&block, 0, 4, 8, 12)
            Self.quarterRound(&block, 1, 5, 9, 13)
            Self.quarterRound(&block, 2, 6, 10, 14)
            Self.quarterRound(&block, 3, 7, 11, 15)
            Self.quarterRound(&block, 0, 5, 10, 15)
            Self.quarterRound(&block, 1, 6, 11, 12)
            Self.quarterRound(&block, 2, 7, 8, 13)
            Self.quarterRound(&block, 3, 4, 9, 14)
        }
        for index in 0..<16 { block[index] &+= state[index] }
    }

    private static func quarterRound(
        _ block: inout [UInt32], _ a: Int, _ b: Int, _ c: Int, _ d: Int
    ) {
        block[a] &+= block[b]
        block[d] = rotate(block[d] ^ block[a], 16)
        block[c] &+= block[d]
        block[b] = rotate(block[b] ^ block[c], 12)
        block[a] &+= block[b]
        block[d] = rotate(block[d] ^ block[a], 8)
        block[c] &+= block[d]
        block[b] = rotate(block[b] ^ block[c], 7)
    }

    private static func rotate(_ value: UInt32, _ count: UInt32) -> UInt32 {
        value << count | value >> (32 - count)
    }
}
