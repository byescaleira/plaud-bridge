import Foundation

struct BridgeAddress: Equatable {
    static let version = 1
    static let ports = 8200...8219

    let port: Int
    let token: String

    static func read(
        from file: URL = .homeDirectory.appending(path: ".openwhispr/cli-bridge.json")
    ) throws -> BridgeAddress? {
        let descriptor = open(file.path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
        guard descriptor >= 0 else {
            if errno == ENOENT { return nil }
            throw BridgeError.openWhisprNotSupported
        }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        var status = stat()
        guard fstat(descriptor, &status) == 0, status.st_mode & S_IFMT == S_IFREG,
            status.st_uid == getuid(), status.st_mode & 0o077 == 0
        else { throw BridgeError.openWhisprNotSupported }
        guard let data = try handle.read(upToCount: 65_536),
            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        guard json["version"] as? Int == version,
            let port = json["port"] as? Int, ports.contains(port),
            let token = json["token"] as? String, !token.isEmpty,
            token.utf8.allSatisfy({ (0x21...0x7E).contains($0) })
        else { throw BridgeError.openWhisprNotSupported }
        return BridgeAddress(port: port, token: token)
    }
}
