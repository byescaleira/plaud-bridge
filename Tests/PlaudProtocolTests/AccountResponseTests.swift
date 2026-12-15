import Fixtures
import Foundation
import Testing

@testable import PlaudProtocol

struct AccountResponseTests {
    @Test func opensTheFernetSpecificationVector() throws {
        let key = try #require(
            AccountResponse.base64URL("cw_0x689RpI-jtRR7oE8h_eQsKImvJapLeSbXpwF4e4="))
        let token = try #require(
            AccountResponse.base64URL(
                "gAAAAAAdwJ6wAAECAwQFBgcICQoLDA0ODy021cpGVWKZ_eEwCGM4BLLF_5CV9dOPmrhuVUPgJobwOz7JcbmrR64jVmpU4IwqDA=="
            ))
        #expect(try AccountResponse.openFernet(token, key: key) == Data("hello".utf8))
        var forged = token
        forged[30] ^= 1
        #expect(throws: ProtocolError.unreadableResponse) {
            try AccountResponse.openFernet(forged, key: key)
        }
    }

    @Test func passesPlainJSONAndRejectsGarbage() throws {
        #expect(try AccountResponse.open(Data(" {\"a\":1}\n".utf8)) == Data("{\"a\":1}".utf8))
        #expect(throws: ProtocolError.unreadableResponse) {
            try AccountResponse.open(Data("<html>".utf8))
        }
    }

    @Test func readsTokenClaims() {
        let payload = Data("{\"sub\":\"user\"}".utf8).base64EncodedString()
        #expect(AccountResponse.claims(ofToken: "a.\(payload).b")?["sub"] as? String == "user")
        #expect(AccountResponse.claims(ofToken: "nope") == nil)
    }
}
