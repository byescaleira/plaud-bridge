import Foundation

struct PanelHeader: Equatable {
    enum Tone: CaseIterable {
        case normal
        case good
        case warning
        case muted
    }

    struct Playback: Equatable {
        let startedAt: Date
        let duration: String?
        let levels: [Double]
        let position: Double
    }

    let shape: ParticleShape
    let tone: Tone
    let title: String
    let hint: String?
    let action: MenuStatus.Action?

    init(status: MenuStatus, fraction: Double, playback: Playback?, celebrated: Date?) {
        if let playback {
            let levels =
                playback.levels.isEmpty
                ? [Double](repeating: 0, count: Waveform.columns) : playback.levels
            shape = .wave(levels: levels, position: playback.position)
            tone = .normal
            title = RecordingText.day(playback.startedAt)
            hint = [MenuText.listening.localized, playback.duration].compactMap(\.self)
                .joined(separator: " · ")
            action = status.action
            return
        }
        if let celebrated {
            shape = .check
            tone = .good
            title = MenuText.noteReady.localized
            hint = RecordingText.day(celebrated)
            action = .openOpenWhispr
            return
        }
        title = status.title
        hint = status.hint
        action = status.action
        switch status.appearance {
        case .attention, .bluetoothOff: (shape, tone) = (.resting, .warning)
        case .released: (shape, tone) = (.resting, .muted)
        case .downloading: (shape, tone) = (.arriving(fraction), .normal)
        case .transcribing: (shape, tone) = (.text, .normal)
        case .searching: (shape, tone) = (.cloud, .normal)
        case .connected: (shape, tone) = (.globe, .normal)
        }
    }
}
