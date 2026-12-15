import AVFoundation
import Observation

protocol AudioPlaying: AnyObject {
    var duration: TimeInterval { get }
    var currentTime: TimeInterval { get set }
    var isPlaying: Bool { get }
    func play() -> Bool
    func pause()
}

extension AVAudioPlayer: AudioPlaying {}

@Observable
final class RecordingPlayer {
    private(set) var current: URL?
    private(set) var isPlaying = false
    private(set) var position = 0.0
    private(set) var failed: URL?

    @ObservationIgnored private let open: @MainActor (URL) throws -> any AudioPlaying
    @ObservationIgnored private var audio: (any AudioPlaying)?
    @ObservationIgnored private var following: Task<Void, Never>?

    init(
        open: @escaping @MainActor (URL) throws -> any AudioPlaying = {
            try AVAudioPlayer(contentsOf: $0)
        }
    ) {
        self.open = open
    }

    func toggle(_ file: URL) {
        if current == file, isPlaying { pause() } else { play(file) }
    }

    func seek(_ file: URL, to fraction: Double) {
        if current != file || !isPlaying { play(file) }
        guard let audio, current == file else { return }
        position = min(max(fraction, 0), 0.999)
        audio.currentTime = position * audio.duration
    }

    func pause() {
        following?.cancel()
        audio?.pause()
        isPlaying = false
    }

    private func play(_ file: URL) {
        failed = nil
        if current != file {
            pause()
            audio = try? open(file)
            current = audio == nil ? nil : file
            position = 0
        }
        guard let audio, audio.play() else {
            stop()
            failed = file
            return
        }
        isPlaying = true
        follow()
    }

    private func follow() {
        following?.cancel()
        following = Task {
            while !Task.isCancelled, let audio {
                guard audio.isPlaying else { return stop() }
                if audio.duration > 0 { position = audio.currentTime / audio.duration }
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
    }

    private func stop() {
        pause()
        audio = nil
        current = nil
        position = 0
    }
}
