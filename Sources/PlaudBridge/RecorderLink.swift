@preconcurrency import CoreBluetooth
import Foundation
import PlaudProtocol

final class RecorderLink: NSObject {
    private enum Step {
        case connected
        case services
        case characteristics
        case notifying
        case written
        case ready
    }

    private static let service = CBUUID(string: "1910")
    private static let incoming = CBUUID(string: "2BB0")
    private static let outgoing = CBUUID(string: "2BB1")

    private lazy var central = CBCentralManager(delegate: self, queue: .main)
    private let states = Mailbox<CBManagerState>()
    private let sightings = Mailbox<Sighting>()
    private let steps = Mailbox<Step>()
    private let packets = Mailbox<Data>()
    private let closings = Mailbox<Bool>()
    private var seen: [UUID: CBPeripheral] = [:]
    private var peripheral: CBPeripheral?
    private var writer: CBCharacteristic?
    private var session: SecureSession?

    private(set) var isReady = false

    func scan() async throws -> Advertisement {
        try await startScan()
        defer { central.stopScan() }
        return try await nextAdvertisement(before: .now + .seconds(40))
    }

    func scanForOnlyRecorder() async throws -> Advertisement {
        try await startScan()
        defer { central.stopScan() }
        let found = try await nextAdvertisement(before: .now + .seconds(40))
        let end = ContinuousClock.now + .seconds(8)
        do {
            while true {
                let other = try await nextAdvertisement(before: end)
                guard other.serial == found.serial else { throw BridgeError.severalRecorders }
            }
        } catch BridgeError.recorderNotFound {
            return found
        }
    }

    private func find(_ serial: String, known: UUID?) async throws -> CBPeripheral {
        try await startScan()
        defer { central.stopScan() }
        let start = ContinuousClock.now
        var choice = RecorderChoice(serial: serial, known: known)
        var found: UUID?
        do {
            while found == nil {
                let limit = choice.onlyCandidate == nil ? 40 : 10
                found = try choice.accept(
                    await nextSighting(before: start + .seconds(limit)))
            }
        } catch BridgeError.recorderNotFound {
            found = choice.onlyCandidate
        }
        guard let found, let peripheral = seen[found] else {
            throw choice.sawAnother ? BridgeError.anotherRecorder : .recorderNotFound
        }
        return peripheral
    }

    private func nextAdvertisement(
        before end: ContinuousClock.Instant
    ) async throws -> Advertisement {
        while true {
            if case .announced(let advertisement, _) = try await nextSighting(before: end) {
                return advertisement
            }
        }
    }

    private func startScan() async throws {
        try await waitForBluetooth()
        sightings.reset()
        seen.removeAll()
        central.scanForPeripherals(
            withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
    }

    private func nextSighting(
        before end: ContinuousClock.Instant
    ) async throws -> Sighting {
        let remaining = ContinuousClock.now.duration(to: end)
        guard remaining > .zero else { throw BridgeError.recorderNotFound }
        do {
            return try await sightings.next(within: remaining)
        } catch BridgeError.timedOut {
            throw BridgeError.recorderNotFound
        }
    }

    func connect(_ identity: DeviceIdentity, known: UUID?) async throws -> UUID {
        await disconnect()
        let peripheral = try await find(identity.serial, known: known)
        self.peripheral = peripheral
        do {
            try await openChannel(to: peripheral)
            do {
                try await unlock(identity)
            } catch BridgeError.timedOut {
                throw BridgeError.unlockTimedOut
            }
            try await shakeHands(identity)
            isReady = true
            return peripheral.identifier
        } catch {
            await disconnect()
            throw error
        }
    }

    func disconnect() async {
        isReady = false
        session = nil
        writer = nil
        guard let closing = peripheral else { return }
        peripheral = nil
        guard closing.state != .disconnected else { return }
        closings.reset()
        central.cancelPeripheralConnection(closing)
        _ = try? await closings.next(within: .seconds(3))
    }

    func list() async throws -> [Recording] {
        var list = RecordingList()
        try await send(.listRecordings(now: .now))
        while !list.isComplete {
            list.append(try await nextPacket(within: .seconds(15)) { $0.kind == .command(26) })
        }
        return list.newestFirst
    }

    func download(
        _ recording: Recording, from position: Int, receive: @MainActor (Data) throws -> Void
    ) async throws {
        var transfer = TransferAssembler(recording: recording, position: position)
        do {
            try await send(.startDownload(recording, from: position))
            var limit = Duration.seconds(15)
            while true {
                let packet = try await nextPacket(within: limit) { _ in true }
                if let reply = DownloadReply(packet, for: recording), reply.status != 0 {
                    throw BridgeError.downloadRefused(reply.status)
                }
                switch transfer.accept(packet) {
                case .ignored: continue
                case .progress(let chunk):
                    try receive(chunk)
                    if transfer.isComplete { return }
                    limit = .seconds(20)
                case .gap: throw BridgeError.interrupted
                case .finished:
                    guard transfer.isComplete else { throw BridgeError.interrupted }
                    return
                }
            }
        } catch {
            await stopDownload()
            throw error
        }
    }

    private func stopDownload() async {
        guard isReady else { return }
        do {
            try await send(.stopDownload)
            _ = try await nextPacket(within: .seconds(5)) { $0.kind == .command(30) }
        } catch {
            await disconnect()
        }
    }

    private func waitForBluetooth() async throws {
        var state = central.state
        while state != .poweredOn {
            switch state {
            case .unauthorized: throw BridgeError.bluetoothDenied
            case .unsupported, .poweredOff: throw BridgeError.bluetoothUnavailable
            default: break
            }
            state = try await states.next(within: .seconds(120))
        }
    }

    private func openChannel(to peripheral: CBPeripheral) async throws {
        steps.reset()
        packets.reset()
        peripheral.delegate = self
        central.connect(peripheral)
        do {
            try await wait(for: .connected, within: .seconds(30))
        } catch BridgeError.timedOut {
            throw BridgeError.connectionTimedOut
        }
        peripheral.discoverServices([Self.service])
        try await wait(for: .services)
        guard let service = peripheral.services?.first(where: { $0.uuid == Self.service }) else {
            throw BridgeError.interrupted
        }
        peripheral.discoverCharacteristics([Self.incoming, Self.outgoing], for: service)
        try await wait(for: .characteristics)
        guard
            let reader = service.characteristics?.first(where: { $0.uuid == Self.incoming }),
            let writer = service.characteristics?.first(where: { $0.uuid == Self.outgoing })
        else { throw BridgeError.interrupted }
        self.writer = writer
        peripheral.setNotifyValue(true, for: reader)
        try await wait(for: .notifying)
    }

    private func unlock(_ identity: DeviceIdentity) async throws {
        for frame in try OutboundFrame.signature(identity.serialSignature) {
            try await write(frame)
            try await Task.sleep(for: .milliseconds(300))
        }
        var collector = UnlockCollector()
        while true {
            switch collector.accept(try await packets.next(within: .seconds(15))) {
            case .waiting: continue
            case .wantsPublicKey: throw BridgeError.recorderNotBound
            case .wantsNewerSession: throw BridgeError.newerSession
            case .secret(let secret):
                session = try SecureSession(
                    secret: secret, privateKey: DevicePrivateKey(pem: identity.privateKeyPEM))
                return
            }
        }
    }

    private func shakeHands(_ identity: DeviceIdentity) async throws {
        try await send(.handshake(userID: identity.userID, confirming: false))
        var confirmed = false
        while true {
            let packet = try await nextPacket(within: .seconds(15)) {
                [.command(1), .command(2)].contains($0.kind)
            }
            if let reply = HandshakeReply(packet) {
                guard reply.status == 0 else { throw BridgeError.accountRefused(reply.status) }
                if let version = reply.protocolVersion,
                    version != Advertisement.supportedProtocolVersion
                {
                    throw BridgeError.unsupportedProtocol(version)
                }
                return
            }
            guard !confirmed else { throw BridgeError.interrupted }
            confirmed = true
            try await send(.handshake(userID: identity.userID, confirming: true))
        }
    }

    private func send(_ packet: OutboundPacket) async throws {
        guard let frame = try session?.seal(packet) else { throw BridgeError.disconnected }
        try await write(frame)
    }

    private func write(_ frame: OutboundFrame) async throws {
        guard let peripheral, let writer else { throw BridgeError.disconnected }
        for _ in 0..<40
        where frame.bytes.count > peripheral.maximumWriteValueLength(for: .withoutResponse) {
            try await Task.sleep(for: .milliseconds(50))
        }
        let fits = frame.bytes.count <= peripheral.maximumWriteValueLength(for: .withoutResponse)
        if fits, writer.properties.contains(.writeWithoutResponse) {
            if !peripheral.canSendWriteWithoutResponse {
                do { try await wait(for: .ready, within: .seconds(2)) } catch BridgeError.timedOut {
                }
            }
            peripheral.writeValue(frame.bytes, for: writer, type: .withoutResponse)
        } else if writer.properties.contains(.write) {
            peripheral.writeValue(frame.bytes, for: writer, type: .withResponse)
            try await wait(for: .written)
        } else {
            throw BridgeError.interrupted
        }
    }

    private func nextPacket(
        within limit: Duration, where matches: (InboundPacket) -> Bool
    ) async throws -> InboundPacket {
        let deadline = ContinuousClock.now + limit
        while true {
            let remaining = ContinuousClock.now.duration(to: deadline)
            guard remaining > .zero else { throw BridgeError.timedOut }
            let data = try await packets.next(within: remaining)
            if let packet = session?.unseal(data), matches(packet) { return packet }
        }
    }

    private func wait(for step: Step, within limit: Duration = .seconds(15)) async throws {
        while try await steps.next(within: limit) != step {}
    }

    private func finish(_ step: Step, _ error: (any Error)?) {
        if error == nil { steps.send(step) } else { steps.fail(.interrupted) }
    }
}

extension RecorderLink: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        states.send(central.state)
        guard central.state != .poweredOn else { return }
        sightings.fail(.bluetoothUnavailable)
        steps.fail(.bluetoothUnavailable)
        packets.fail(.bluetoothUnavailable)
    }

    func centralManager(
        _ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any], rssi: NSNumber
    ) {
        let data = advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data
        if let advertisement = data.flatMap(Advertisement.parse) {
            seen[peripheral.identifier] = peripheral
            sightings.send(.announced(advertisement, peripheral.identifier))
        } else if peripheral.name?.hasPrefix("Plaud") == true {
            seen[peripheral.identifier] = peripheral
            sightings.send(.quiet(peripheral.identifier))
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        steps.send(.connected)
    }

    func centralManager(
        _ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral,
        error: (any Error)?
    ) {
        guard peripheral === self.peripheral else { return }
        steps.fail(.disconnected)
    }

    func centralManager(
        _ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral,
        error: (any Error)?
    ) {
        guard peripheral === self.peripheral else {
            closings.send(true)
            return
        }
        isReady = false
        steps.fail(.disconnected)
        packets.fail(.disconnected)
    }
}

extension RecorderLink: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: (any Error)?) {
        finish(.services, error)
    }

    func peripheral(
        _ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService,
        error: (any Error)?
    ) {
        finish(.characteristics, error)
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateNotificationStateFor characteristic: CBCharacteristic, error: (any Error)?
    ) {
        finish(.notifying, error)
    }

    func peripheral(
        _ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic,
        error: (any Error)?
    ) {
        finish(.written, error)
    }

    func peripheralIsReady(toSendWriteWithoutResponse peripheral: CBPeripheral) {
        steps.send(.ready)
    }

    func peripheral(
        _ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic,
        error: (any Error)?
    ) {
        guard error == nil, characteristic.uuid == Self.incoming, let value = characteristic.value
        else { return }
        packets.send(value)
    }
}
