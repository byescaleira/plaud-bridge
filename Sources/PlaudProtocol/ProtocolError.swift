public enum ProtocolError: Error, Equatable, Sendable {
    case invalidPrivateKey
    case invalidSignature
    case invalidSessionSecret
    case invalidUserID
    case decryptionFailed
    case unreadableRecording
    case unsupportedRecordingVersion(Int)
    case unsupportedSegmentSize(Int)
    case unreadableResponse
    case corruptedAudio(page: Int)
}
