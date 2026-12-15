import Foundation
import PlaudProtocol

enum Sighting: Sendable {
    case announced(Advertisement, UUID)
    case quiet(UUID)
}

struct RecorderChoice {
    let serial: String
    let known: UUID?
    private(set) var sawAnother = false
    private var quiet: Set<UUID> = []

    init(serial: String, known: UUID?) {
        self.serial = serial
        self.known = known
    }

    var onlyCandidate: UUID? {
        known == nil && !sawAnother && quiet.count == 1 ? quiet.first : nil
    }

    mutating func accept(_ sighting: Sighting) throws -> UUID? {
        switch sighting {
        case .announced(let advertisement, let identifier):
            guard advertisement.serial == serial else {
                sawAnother = true
                return nil
            }
            guard advertisement.isSupported else {
                throw BridgeError.unsupportedProtocol(advertisement.protocolVersion)
            }
            return identifier
        case .quiet(let identifier):
            if identifier == known { return identifier }
            quiet.insert(identifier)
            return nil
        }
    }
}
