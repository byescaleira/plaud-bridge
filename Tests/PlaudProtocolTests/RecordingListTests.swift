import Fixtures
import Foundation
import Testing

@testable import PlaudProtocol

struct RecordingListTests {
    private func packet(total: UInt16, index: UInt16, _ entries: [(UInt32, UInt32)])
        -> InboundPacket
    {
        let body = entries.reduce(Data()) {
            $0 + littleEndian($1.0) + littleEndian($1.1) + Data([9, 9])
        }
        return InboundPacket(
            Data([1, 26, 0, 0, 0, 0, 0]) + littleEndian(total) + littleEndian(index) + body)
    }

    @Test func joinsPacketsAndSortsNewestFirst() {
        var list = RecordingList()
        #expect(!list.isComplete)
        list.append(packet(total: 3, index: 0, [(10, 100), (30, 300)]))
        #expect(!list.isComplete)
        list.append(packet(total: 3, index: 0, [(10, 100)]))
        list.append(packet(total: 3, index: 2, [(20, 200)]))
        #expect(list.isComplete)
        #expect(list.newestFirst.map(\.sessionID) == [30, 20, 10])
        #expect(list.newestFirst.map(\.byteCount) == [300, 200, 100])
    }

    @Test func acceptsAnEmptyRecorder() {
        var list = RecordingList()
        list.append(packet(total: 0, index: 0, []))
        #expect(list.isComplete)
        #expect(list.newestFirst.isEmpty)
    }

    @Test func completesWithARepeatedRecording() {
        var list = RecordingList()
        list.append(packet(total: 2, index: 0, [(10, 100), (10, 100)]))
        #expect(list.isComplete)
        #expect(list.newestFirst.count == 1)
    }
}
