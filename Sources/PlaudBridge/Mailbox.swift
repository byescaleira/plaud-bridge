import Foundation

final class Mailbox<Message: Sendable> {
    private struct Waiter {
        let id: Int
        let continuation: CheckedContinuation<Message, any Error>
        let timeout: Task<Void, Never>
    }

    private var messages: [Message] = []
    private var waiter: Waiter?
    private var failure: BridgeError?
    private var nextID = 0

    func reset() {
        messages.removeAll()
        failure = nil
    }

    func send(_ message: Message) {
        guard let waiter else {
            messages.append(message)
            return
        }
        self.waiter = nil
        waiter.timeout.cancel()
        waiter.continuation.resume(returning: message)
    }

    func fail(_ error: BridgeError) {
        failure = error
        resumeWaiter(throwing: error)
    }

    func next(within limit: Duration) async throws -> Message {
        try Task.checkCancellation()
        if !messages.isEmpty { return messages.removeFirst() }
        if let failure { throw failure }
        nextID += 1
        let id = nextID
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let timeout = Task { [weak self] in
                    try? await Task.sleep(for: limit)
                    guard !Task.isCancelled else { return }
                    self?.giveUp(id, BridgeError.timedOut)
                }
                waiter = Waiter(id: id, continuation: continuation, timeout: timeout)
            }
        } onCancel: {
            Task { @MainActor [weak self] in self?.giveUp(id, CancellationError()) }
        }
    }

    private func giveUp(_ id: Int, _ error: any Error) {
        guard waiter?.id == id else { return }
        resumeWaiter(throwing: error)
    }

    private func resumeWaiter(throwing error: any Error) {
        guard let waiter else { return }
        self.waiter = nil
        waiter.timeout.cancel()
        waiter.continuation.resume(throwing: error)
    }
}
