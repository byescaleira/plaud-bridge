import AVFoundation
import Fixtures
import Foundation
import Testing
import simd

@testable import plaud_bridge

private nonisolated let shapes: [ParticleShape] = [
    .globe, .cloud, .arriving(0), .arriving(0.5), .arriving(1), .text, .check, .resting,
    .wave(levels: [0, 0.5, 1], position: 0.5), .wave(levels: [], position: 0),
]

struct ParticleFieldTests {
    @Test(arguments: shapes.indices)
    func everyShapeFitsThePanel(_ index: Int) {
        var field = ParticleField(count: 600)
        for _ in 0..<600 { field.advance(by: 1 / 60, shape: shapes[index]) }
        for particle in field.particles {
            let place = ParticleField.projected(particle.position)
            #expect(abs(place.x) < 2.05)
            #expect(abs(place.y) < 1.4)
        }
    }

    @Test func theGlobeFillsInProportionToTheDownload() {
        let particles = ParticleField().particles
        for progress in [0, 0.25, 0.63, 1] {
            let inside = particles.filter {
                ParticleField.target($0, shape: .arriving(progress), time: 3, elapsed: 3)
                    == ParticleField.target($0, shape: .arriving(1), time: 3, elapsed: 3)
            }
            let part = Double(inside.count) / Double(particles.count)
            #expect(abs(part - progress) < 0.04)
        }
    }

    @Test func isTheSameEveryTime() {
        var first = ParticleField(count: 50)
        var second = ParticleField(count: 50)
        for shape in shapes {
            first.advance(by: 0.1, shape: shape)
            second.advance(by: 0.1, shape: shape)
        }
        #expect(first.particles.map(\.position) == second.particles.map(\.position))
    }

    @Test func settlesAtOnceWithTheWholeText() {
        var field = ParticleField(count: 100)
        field.settle(into: .text)
        #expect(field.particles.allSatisfy { abs($0.position.x - $0.word.x) < 0.001 })
        let still = field.particles.map(\.position)
        field.settle(into: .text)
        #expect(field.particles.map(\.position) == still)
    }

    @Test func thePointerPushesParticlesAndTheyComeBack() {
        var field = ParticleField(count: 200)
        for _ in 0..<120 { field.advance(by: 1 / 60, shape: .globe) }
        for _ in 0..<30 { field.advance(by: 1 / 60, shape: .globe, pointer: .zero) }
        #expect(field.particles.contains { simd_length($0.push) > 0.05 })
        for _ in 0..<120 { field.advance(by: 1 / 60, shape: .globe) }
        #expect(field.particles.allSatisfy { simd_length($0.push) < 0.001 })
    }
}

final class WaveformTests {
    private let file = FileManager.default.temporaryDirectory
        .appending(path: "\(UUID().uuidString).wav")

    deinit { try? FileManager.default.removeItem(at: file) }

    private func write(_ level: (Double) -> Float) throws {
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 160_000))
        buffer.frameLength = 160_000
        let samples = try #require(buffer.floatChannelData?[0])
        for index in 0..<160_000 {
            samples[index] = level(Double(index) / 160_000) * (index.isMultiple(of: 2) ? 1 : -1)
        }
        try AVAudioFile(forWriting: file, settings: format.settings).write(from: buffer)
    }

    @Test func followsTheSound() async throws {
        try write { $0 < 0.5 ? 0 : 0.4 }
        let levels = try #require(await Waveform.read(file)).levels
        #expect(levels.count == Waveform.columns)
        #expect(levels.prefix(28).allSatisfy { $0 < 0.01 })
        #expect(levels.suffix(28).allSatisfy { $0 > 0.95 })
    }

    @Test func silenceStaysFlat() async throws {
        try write { _ in 0.001 }
        let levels = try #require(await Waveform.read(file)).levels
        #expect(levels.allSatisfy { $0 < 0.05 })
    }

    @Test func aBrokenFileHasNoWave() async throws {
        try Data("not audio".utf8).write(to: file)
        #expect(await Waveform.read(file) == nil)
    }

    @Test func readsEachFileOnce() async throws {
        var read: [String] = []
        let waveforms = Waveforms {
            read.append($0.lastPathComponent)
            return $0.lastPathComponent == "b" ? nil : Waveform(levels: [1])
        }
        let files = ["a", "b", "c"].map { URL(filePath: "/\($0)") }
        waveforms.load(Array(files.prefix(2)))
        waveforms.load(files)
        for _ in 0..<500 where waveforms.ready.count < 2 {
            try await Task.sleep(for: .milliseconds(1))
        }
        waveforms.load(files)
        #expect(read == ["a", "b", "c"])
        #expect(Set(waveforms.ready.keys) == [files[0], files[2]])
    }
}

private final class FakeAudio: AudioPlaying {
    var duration: TimeInterval = 100
    var currentTime: TimeInterval = 0
    var isPlaying = false
    var starts = true

    func play() -> Bool {
        isPlaying = starts
        return starts
    }

    func pause() { isPlaying = false }
}

final class RecordingPlayerTests {
    private let first = URL(filePath: "/first.ogg")
    private let second = URL(filePath: "/second.ogg")
    private var audio: [URL: FakeAudio] = [:]
    private var opened = 0

    init() { audio = [first: FakeAudio(), second: FakeAudio()] }

    private func player() -> RecordingPlayer {
        RecordingPlayer {
            self.opened += 1
            guard let audio = self.audio[$0] else { throw CocoaError(.fileReadCorruptFile) }
            return audio
        }
    }

    private func settle(until condition: () -> Bool) async throws {
        for _ in 0..<2_000 where !condition() { try await Task.sleep(for: .milliseconds(1)) }
        #expect(condition())
    }

    @Test func pausesAndContinuesWhereItStopped() throws {
        let player = player()
        player.toggle(first)
        #expect(player.isPlaying)
        audio[first]?.currentTime = 40
        player.toggle(first)
        #expect(!player.isPlaying)
        #expect(player.current == first)
        player.toggle(first)
        #expect(player.isPlaying)
        #expect(audio[first]?.currentTime == 40)
        #expect(opened == 1)
        player.pause()
    }

    @Test func playsOneRecordingAtATime() {
        let player = player()
        player.toggle(first)
        player.toggle(second)
        #expect(audio[first]?.isPlaying == false)
        #expect(audio[second]?.isPlaying == true)
        #expect(player.current == second)
        player.pause()
    }

    @Test func jumpsInsideTheRecording() {
        let player = player()
        player.seek(first, to: 0.25)
        #expect(player.isPlaying)
        #expect(audio[first]?.currentTime == 25)
        player.seek(first, to: 7)
        #expect(player.position < 1)
        player.seek(first, to: -1)
        #expect(player.position == 0)
        player.pause()
    }

    @Test func followsThePositionUntilTheEnd() async throws {
        let player = player()
        player.toggle(first)
        audio[first]?.currentTime = 50
        try await settle { player.position == 0.5 }
        audio[first]?.isPlaying = false
        try await settle { player.current == nil }
        #expect(!player.isPlaying)
        #expect(player.failed == nil)
    }

    @Test func saysWhenAFileCannotBePlayed() {
        let player = player()
        let broken = URL(filePath: "/broken.ogg")
        player.toggle(broken)
        #expect(player.failed == broken)
        #expect(player.current == nil)
        audio[first]?.starts = false
        player.seek(first, to: 0.5)
        #expect(player.failed == first)
        player.toggle(second)
        #expect(player.failed == nil)
        player.pause()
    }
}

private final class FakeNotices: NoticeCenter {
    var current = NoticePermission.notAsked
    var answer = NoticePermission.allowed
    var asked = 0
    var shown: [String] = []
    var bodies: [String] = []

    func permission() async -> NoticePermission { current }

    func ask() async {
        asked += 1
        current = answer
    }

    func show(title: String, body: String, opensNotes: Bool) async {
        shown.append("\(title)|\(opensNotes)")
        bodies.append(body)
    }
}

struct NoteAnnouncerTests {
    private let center = FakeNotices()
    private let note = Notice.note(Date(timeIntervalSince1970: 0))

    @Test func asksOnlyWhenTheFirstNoteIsReady() async {
        let announcer = NoteAnnouncer(center: center)
        await announcer.refresh()
        await announcer.announce(.problem(Problem(title: .accountRefused)))
        #expect(center.asked == 0)
        #expect(center.shown.isEmpty)
        await announcer.announce(note)
        await announcer.announce(note)
        #expect(center.asked == 1)
        #expect(center.shown == ["Your note is ready|true", "Your note is ready|true"])
        await announcer.announce(.problem(Problem(title: .accountRefused)))
        #expect(center.shown.last == "The recorder refused this account|false")
    }

    @Test func keepsTheReasonFromOpenWhisprInsideThePanel() async {
        center.current = .allowed
        let refusal = Problem(BridgeError.openWhisprRefused("Invented reason"))
        await NoteAnnouncer(center: center).announce(.problem(refusal))
        #expect(center.bodies == ["Recordings are still saved"])
    }

    @Test func staysQuietWhenDenied() async {
        center.answer = .denied
        let announcer = NoteAnnouncer(center: center)
        await announcer.announce(note)
        await announcer.announce(note)
        #expect(center.asked == 1)
        #expect(center.shown.isEmpty)
        #expect(announcer.isDenied)
    }
}

struct RecordingTextTests {
    private let noon = Date(timeIntervalSince1970: 1_767_355_200)

    @Test func comparesDaysOnTheClockOfTheRecording() throws {
        let west = try #require(TimeZone(secondsFromGMT: -10_800))
        let locale = Locale(identifier: "en_GB")
        func day(_ startedAt: Date, _ now: Date) -> String {
            RecordingText.day(startedAt, now: now, timeZone: west, locale: locale)
        }
        let lateEvening = noon + 11 * 3_600
        let sameEvening = lateEvening + 10_800 + 60
        #expect(day(lateEvening, sameEvening) == "Today, 23:00")
        #expect(day(lateEvening, sameEvening + 7_200) == "Yesterday, 23:00")
        #expect(day(noon, noon + 5 * 86_400) == "2 Jan, 12:00")
    }
}

final class PanelModelTests {
    private let center = FakeNotices()
    private let audio = FakeAudio()
    private let suite = "plaud-bridge-tests-\(UUID().uuidString)"
    private let root = FileManager.default.temporaryDirectory
        .appending(path: UUID().uuidString, directoryHint: .isDirectory)
    private let defaults: UserDefaults
    private let station: BridgeStation

    init() throws {
        defaults = try #require(UserDefaults(suiteName: suite))
        let files = try RecordingFiles(support: root.appending(path: "support"), music: root)
        try FileManager.default.createDirectory(
            at: files.destination, withIntermediateDirectories: true)
        for day in 1...6 {
            try oggFixture().write(to: files.savedFile(named: "2026-01-0\(day) 03.04.05.ogg"))
        }
        station = BridgeStation(
            queue: nil, recordings: RecentRecordings(files: files, log: nil, queue: nil),
            keepAwake: { _ in }, disconnect: {}, watch: { _ in })
    }

    deinit {
        UserDefaults.standard.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: root)
    }

    private func model(_ celebration: Duration = .seconds(60)) -> PanelModel {
        PanelModel(
            station: station, login: LoginItem(defaults: defaults, path: "/tmp/x.app"),
            player: RecordingPlayer { _ in self.audio },
            waveforms: Waveforms { _ in Waveform(levels: [1]) },
            announcer: NoteAnnouncer(center: center), celebration: celebration)
    }

    private func settle(until condition: () -> Bool) async throws {
        for _ in 0..<2_000 where !condition() { try await Task.sleep(for: .milliseconds(1)) }
        #expect(condition())
    }

    private let note = DeliveryEvent.created("2026-01-06 03.04.05.ogg")

    @Test func announcesOnlyWhileThePanelIsClosed() async throws {
        let model = model()
        station.handle(note)
        try await settle { center.shown.count == 1 }
        await model.setOpen(true)
        #expect(model.header.shape == .check)
        station.handle(note)
        try await Task.sleep(for: .milliseconds(20))
        #expect(center.shown.count == 1)
        await model.setOpen(false)
        #expect(model.header.shape == .cloud)
        await model.setOpen(true)
        #expect(model.header.shape == .cloud)
    }

    @Test func theCheckMarkGoesBackToTheCurrentState() async throws {
        let model = model(.milliseconds(5))
        await model.setOpen(true)
        station.handle(note)
        #expect(model.header.title == "Your note is ready")
        #expect(model.header.action == .openOpenWhispr)
        try await settle { model.header.shape == .cloud }
        #expect(model.header.title == "Looking for the recorder")
    }

    @Test func closingThePanelPausesTheSound() async throws {
        let model = model()
        await model.setOpen(true)
        #expect(model.recordings.count == 5)
        try await settle { model.waveforms.ready.count == 5 }
        model.player.toggle(try #require(model.recordings.first).file)
        #expect(model.header.shape == .wave(levels: [1], position: 0))
        #expect(model.header.hint?.hasPrefix("Listening") == true)
        audio.currentTime = 30
        await model.setOpen(false)
        #expect(!audio.isPlaying)
        #expect(audio.currentTime == 30)
        #expect(model.header.shape == .cloud)
    }

    @Test(arguments: MenuStatus.Appearance.allCases)
    func everyStateHasAShape(_ appearance: MenuStatus.Appearance) {
        let recorder: RecorderState =
            switch appearance {
            case .attention: .stopped
            case .released: .released
            case .downloading: .downloading(Download(position: 1, total: 1))
            case .bluetoothOff: .bluetoothOff
            case .searching: .searching(since: .now)
            case .connected, .transcribing: .connected
            }
        let status = MenuStatus(
            recorder: recorder, problem: nil, failedNotes: 0,
            isTranscribing: appearance == .transcribing, now: .now)
        #expect(status.appearance == appearance)
        let header = PanelHeader(
            status: status, fraction: 0.4, playback: nil, celebrated: nil)
        let expected: (ParticleShape, PanelHeader.Tone) =
            switch appearance {
            case .attention, .bluetoothOff: (.resting, .warning)
            case .released: (.resting, .muted)
            case .downloading: (.arriving(0.4), .normal)
            case .transcribing: (.text, .normal)
            case .searching: (.cloud, .normal)
            case .connected: (.globe, .normal)
            }
        #expect(header.shape == expected.0)
        #expect(header.tone == expected.1)
        #expect(header.title == status.title)
    }
}
