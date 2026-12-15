import Foundation
import PlaudProtocol

struct RecordingFiles {
    private let partials: URL
    let destination: URL

    init(
        support: URL = .applicationSupportDirectory, music: URL = .musicDirectory
    ) throws {
        partials = support.appending(path: "plaud-bridge/partial", directoryHint: .isDirectory)
        destination = music.appending(path: "Plaud", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(
            at: partials, withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
        let leftovers = try FileManager.default.contentsOfDirectory(
            at: partials, includingPropertiesForKeys: nil)
        for file in leftovers where file.pathExtension == "ogg" {
            try FileManager.default.removeItem(at: file)
        }
    }

    func finalFile(for recording: Recording) -> URL {
        destination.appending(path: "\(Self.name(of: recording)).ogg")
    }

    func partialFile(for recording: Recording) -> URL {
        partials.appending(path: "\(recording.sessionID).part")
    }

    func openPartial(for recording: Recording) throws -> (handle: FileHandle, position: Int) {
        let file = partialFile(for: recording)
        if !FileManager.default.fileExists(atPath: file.path) {
            FileManager.default.createFile(
                atPath: file.path, contents: nil, attributes: [.posixPermissions: 0o600])
        }
        let handle = try FileHandle(forUpdating: file)
        var position = Int(try handle.seekToEnd())
        if position > recording.byteCount {
            try handle.truncate(atOffset: 0)
            position = 0
        }
        return (handle, position)
    }

    func finish(_ recording: Recording, privateKey: DevicePrivateKey) throws -> TimeInterval {
        let partial = partialFile(for: recording)
        let decrypted = partials.appending(path: "\(recording.sessionID).ogg")
        let final = finalFile(for: recording)
        try? FileManager.default.removeItem(at: decrypted)
        defer { try? FileManager.default.removeItem(at: decrypted) }
        FileManager.default.createFile(
            atPath: decrypted.path, contents: nil, attributes: [.posixPermissions: 0o600])
        let duration: TimeInterval
        do {
            let handle = try FileHandle(forWritingTo: decrypted)
            defer { try? handle.close() }
            try RecordingDecryptor.decrypt(
                Data(contentsOf: partial, options: .alwaysMapped), privateKey: privateKey
            ) { try handle.write(contentsOf: $0) }
            duration = try OggValidator.duration(
                of: Data(contentsOf: decrypted, options: .alwaysMapped))
        } catch let error as ProtocolError {
            let rejected = partials.appending(path: "\(recording.sessionID).rejected")
            try? FileManager.default.removeItem(at: rejected)
            try FileManager.default.moveItem(at: partial, to: rejected)
            throw BridgeError.unreadableAudio("\(error)")
        }
        try FileManager.default.createDirectory(
            at: destination, withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: decrypted, to: final)
        try FileManager.default.removeItem(at: partial)
        return duration
    }

    func savedFiles() throws -> [URL] {
        guard FileManager.default.fileExists(atPath: destination.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(atPath: destination.path)
            .map { savedFile(named: $0) }
            .filter { Self.title(of: $0) != nil }
    }

    func savedFile(named name: String) -> URL {
        destination.appending(path: name, directoryHint: .notDirectory)
    }

    static func name(of recording: Recording) -> String {
        formatter("yyyy-MM-dd HH.mm.ss").string(from: recording.startedAt)
    }

    static func startedAt(_ recording: Recording) -> Date? {
        startedAt(URL(filePath: "\(name(of: recording)).ogg"))
    }

    static func startedAt(_ file: URL) -> Date? {
        guard file.pathExtension == "ogg" else { return nil }
        let name = file.deletingPathExtension().lastPathComponent
        let parser = formatter("yyyy-MM-dd HH.mm.ss")
        parser.timeZone = .gmt
        guard let date = parser.date(from: name), parser.string(from: date) == name else {
            return nil
        }
        return date
    }

    static func title(of file: URL) -> String? {
        guard let date = startedAt(file) else { return nil }
        let titles = formatter("yyyy-MM-dd HH:mm")
        titles.timeZone = .gmt
        return titles.string(from: date)
    }

    private static func formatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = format
        return formatter
    }
}
