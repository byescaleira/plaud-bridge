import Foundation

public struct Advertisement: Equatable, Sendable {
    public static let supportedProtocolVersion = 20

    public let model: Int
    public let firmware: String
    public let serial: String
    public let protocolVersion: Int

    public var isSupported: Bool { protocolVersion == Self.supportedProtocolVersion }

    public static func parse(_ manufacturerData: Data) -> Advertisement? {
        guard manufacturerData.uint16(at: 0) == 0x005D else { return nil }
        var offset = 2
        func nextField() -> Data? {
            guard let length = manufacturerData.byte(at: offset),
                let field = manufacturerData.slice(at: offset + 1, count: Int(length))
            else { return nil }
            offset += 1 + Int(length)
            return field
        }
        guard let modelField = nextField(), modelField.count == 2,
            let model = modelField.uint16(at: 0),
            let versionField = nextField(), versionField.count == 4,
            let serialField = nextField(), (8...10).contains(serialField.count),
            let protocolVersion = manufacturerData.uint16(at: offset + 1)
        else { return nil }
        let serial = serialField.map { String(format: "%02X", $0) }.joined()
        guard serial.hasPrefix(String(model)) else { return nil }
        let version = [UInt8](versionField)
        return Advertisement(
            model: Int(model),
            firmware: "\(version[3]).\(version[2]).\(version[1])",
            serial: serial,
            protocolVersion: Int(protocolVersion)
        )
    }
}
