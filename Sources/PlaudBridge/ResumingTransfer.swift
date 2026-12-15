import Foundation

struct ResumingTransfer {
    let byteCount: Int
    var attemptsWithoutProgress = 3
    var pause = Duration.seconds(1.5)
    let prepare: @MainActor () async throws -> Void
    let download:
        @MainActor (_ position: Int, _ receive: @MainActor (Data) throws -> Void) async throws ->
            Void

    func run(from start: Int, write: @MainActor (Data) throws -> Void) async throws {
        var position = start
        var failures = 0
        while position < byteCount {
            let before = position
            do {
                try await prepare()
                try await download(position) { chunk in
                    try write(chunk)
                    position += chunk.count
                }
            } catch let error as BridgeError where error.isRetryable {
                failures = position > before ? 0 : failures + 1
                guard failures < attemptsWithoutProgress else {
                    throw BridgeError.downloadIncomplete
                }
                try await Task.sleep(for: pause)
            }
        }
    }
}
