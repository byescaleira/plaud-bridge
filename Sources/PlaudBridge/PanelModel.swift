import Foundation
import Observation

@Observable
final class PanelModel {
    private static let shown = 5

    let station: BridgeStation
    let login: LoginItem
    let player: RecordingPlayer
    let waveforms: Waveforms
    let announcer: NoteAnnouncer

    private(set) var isOpen = false
    private(set) var celebrated: Date?

    @ObservationIgnored private let celebration: Duration
    @ObservationIgnored private var newNote: Date?
    @ObservationIgnored private var celebrating: Task<Void, Never>?

    init(
        station: BridgeStation, login: LoginItem, player: RecordingPlayer, waveforms: Waveforms,
        announcer: NoteAnnouncer, celebration: Duration = .seconds(2.5)
    ) {
        self.station = station
        self.login = login
        self.player = player
        self.waveforms = waveforms
        self.announcer = announcer
        self.celebration = celebration
        station.notify = { [weak self] in self?.receive($0) }
    }

    var recordings: [RecentRecording] {
        Array(station.recent.prefix(station.download == nil ? Self.shown : Self.shown - 1))
    }

    var header: PanelHeader {
        let playing = station.recent.first { player.isPlaying && $0.file == player.current }
        let playback = playing.map {
            PanelHeader.Playback(
                startedAt: $0.startedAt, duration: $0.duration,
                levels: waveforms.ready[$0.file]?.levels ?? [], position: player.position)
        }
        return PanelHeader(
            status: station.status, fraction: station.download?.fraction ?? 0,
            playback: playback, celebrated: celebrated)
    }

    func setOpen(_ open: Bool) async {
        guard open != isOpen else { return }
        isOpen = open
        guard open else {
            player.pause()
            celebrating?.cancel()
            celebrated = nil
            return
        }
        login.refresh()
        celebrate()
        await station.refresh()
        waveforms.load(station.recent.map(\.file))
        await announcer.refresh()
    }

    func perform(_ action: MenuStatus.Action) {
        switch action {
        case .release: Task { await station.release() }
        case .reconnect: station.reconnect()
        case .retry: station.retry()
        case .openOpenWhispr: SystemPlaces.openOpenWhispr()
        case .turnOnBluetooth: SystemPlaces.openBluetooth()
        case .allowBluetooth: SystemPlaces.openBluetoothPrivacy()
        }
    }

    private func receive(_ notice: Notice) {
        if case .note(let startedAt) = notice { newNote = startedAt }
        if isOpen {
            celebrate()
        } else {
            Task { await announcer.announce(notice) }
        }
    }

    private func celebrate() {
        guard let newNote else { return }
        self.newNote = nil
        celebrated = newNote
        celebrating?.cancel()
        celebrating = Task {
            try? await Task.sleep(for: celebration)
            if !Task.isCancelled { celebrated = nil }
        }
    }
}
