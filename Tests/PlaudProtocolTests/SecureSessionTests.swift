import Fixtures
import Foundation
import Testing

@testable import PlaudProtocol

struct SecureSessionTests {
    private let device = DeviceFixture()

    @Test func numbersAndSealsFromTwo() throws {
        let rsa = try RSAFixture()
        var session = try SecureSession(
            secret: rsa.encrypt(device.secret()), privateKey: rsa.privateKey)
        let first = try device.open(session.seal(.stopDownload).bytes)
        let second = try device.open(session.seal(.stopDownload).bytes)
        #expect(first == Data([2, 0, 0, 0, 1, 29, 0]))
        #expect(second.uint32(at: 0) == 3)
    }

    @Test func dropsReplaysAndForgeries() throws {
        let rsa = try RSAFixture()
        var session = try SecureSession(
            secret: rsa.encrypt(device.secret()), privateKey: rsa.privateKey)
        let frame = try device.send(Data([1, 1, 0]), sequence: 0)
        #expect(session.unseal(frame)?.bytes == Data([1, 1, 0]))
        #expect(session.unseal(frame) == nil)
        var forged = try device.send(Data([1, 1, 0]), sequence: 5)
        forged[0] ^= 1
        #expect(session.unseal(forged) == nil)
        #expect(session.unseal(Data([1, 2])) == nil)
        #expect(session.unseal(try device.send(Data([2]), sequence: 5)) != nil)
        #expect(session.unseal(try device.send(Data([2]), sequence: 4)) == nil)
    }

    @Test func rejectsAWrongProofAndAShortSecret() throws {
        let rsa = try RSAFixture()
        for secret in [try device.secret(proof: "SOMEBODY"), Data([1, 2, 3])] {
            #expect(throws: ProtocolError.invalidSessionSecret) {
                try SecureSession(secret: rsa.encrypt(secret), privateKey: rsa.privateKey)
            }
        }
    }

    @Test func rejectsAnInvalidPrivateKey() {
        #expect(throws: ProtocolError.invalidPrivateKey) { try DevicePrivateKey(pem: "nope") }
    }
}
