import Foundation

struct InstanceLock {
    private let handle: FileHandle

    init(folder: URL = .applicationSupportDirectory.appending(path: "plaud-bridge")) throws {
        try FileManager.default.createDirectory(
            at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let file = folder.appending(path: "lock")
        if !FileManager.default.fileExists(atPath: file.path) {
            FileManager.default.createFile(atPath: file.path, contents: nil)
        }
        handle = try FileHandle(forUpdating: file)
        guard flock(handle.fileDescriptor, LOCK_EX | LOCK_NB) == 0 else {
            throw BridgeError.alreadyRunning
        }
    }

    func release() {
        try? handle.close()
    }
}
