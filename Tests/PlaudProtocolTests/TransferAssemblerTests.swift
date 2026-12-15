import Fixtures
import Foundation
import Testing

@testable import PlaudProtocol

struct TransferAssemblerTests {
    private let recording = Recording(sessionID: 42, byteCount: 6)

    @Test func assemblesUntilTheEndMarker() {
        var transfer = TransferAssembler(recording: recording, position: 0)
        #expect(
            transfer.accept(audioPacket(recording, offset: 0, Data([1, 2, 3])))
                == .progress(Data([1, 2, 3])))
        #expect(transfer.accept(audioPacket(recording, offset: 0, Data([1, 2, 3]))) == .ignored)
        #expect(
            transfer.accept(audioPacket(recording, offset: 3, Data([4, 5, 6])))
                == .progress(Data([4, 5, 6])))
        #expect(transfer.accept(audioPacket(recording, offset: .max, Data())) == .finished)
        #expect(transfer.isComplete)
    }

    @Test func resumesFromTheLastByte() {
        var transfer = TransferAssembler(recording: recording, position: 4)
        #expect(
            transfer.accept(audioPacket(recording, offset: 4, Data([5, 6])))
                == .progress(Data([5, 6])))
        #expect(transfer.isComplete)
    }

    @Test func reportsGapsTruncationAndExcess() {
        var transfer = TransferAssembler(recording: recording, position: 0)
        #expect(transfer.accept(audioPacket(recording, offset: 3, Data([1]))) == .gap)
        #expect(transfer.accept(audioPacket(recording, offset: 0, Data(count: 7))) == .gap)
        let truncated = InboundPacket(Data([2, 42, 0, 0, 0, 0, 0, 0, 0, 5, 1]))
        #expect(transfer.accept(truncated) == .gap)
        #expect(transfer.position == 0)
    }

    @Test func ignoresAnotherRecordingAndStopsOnTheTail() {
        var transfer = TransferAssembler(recording: recording, position: 0)
        let other = Recording(sessionID: 41, byteCount: 6)
        #expect(transfer.accept(audioPacket(other, offset: 0, Data([1]))) == .ignored)
        #expect(transfer.accept(InboundPacket(Data([1, 29, 0, 41, 0, 0, 0, 1, 1]))) == .ignored)
        #expect(transfer.accept(InboundPacket(Data([1, 29, 0, 42, 0, 0, 0, 1, 1]))) == .finished)
        #expect(!transfer.isComplete)
    }
}
