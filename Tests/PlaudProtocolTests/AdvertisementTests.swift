import Fixtures
import Foundation
import Testing

@testable import PlaudProtocol

struct AdvertisementTests {
    private static let serial = Data([0x88, 0x30, 0x00, 0x11, 0x22, 0x33, 0x44, 0x55])

    private func advertisement(version: UInt16 = 20, serial: Data = serial) -> Data {
        Data([0x5D, 0x00, 2, 0x73, 0x03, 4, 0x56, 4, 0, 1, UInt8(serial.count)]) + serial
            + Data([0x44]) + littleEndian(version) + Data([4, 1, 1])
    }

    @Test func readsModelFirmwareAndProtocol() throws {
        let parsed = try #require(Advertisement.parse(advertisement()))
        #expect(parsed.model == 883)
        #expect(parsed.firmware == "1.0.4")
        #expect(parsed.serial == "8830001122334455")
        #expect(parsed.protocolVersion == 20)
        #expect(parsed.isSupported)
    }

    @Test func flagsAnotherProtocol() throws {
        let parsed = try #require(Advertisement.parse(advertisement(version: 30)))
        #expect(parsed.protocolVersion == 30)
        #expect(!parsed.isSupported)
    }

    @Test func rejectsEveryTruncation() {
        let complete = advertisement()
        for length in 0..<22 {
            #expect(Advertisement.parse(complete.prefix(length)) == nil)
        }
    }

    @Test func rejectsAnotherManufacturerAndMismatchedSerial() {
        var other = advertisement()
        other[0] = 0x4C
        #expect(Advertisement.parse(other) == nil)
        #expect(Advertisement.parse(advertisement(serial: Data(repeating: 1, count: 8))) == nil)
    }
}
