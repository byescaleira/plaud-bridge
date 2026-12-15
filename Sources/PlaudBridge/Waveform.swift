import AVFoundation
import Observation

struct Waveform: Equatable {
    nonisolated static let columns = 58

    let levels: [Double]

    @concurrent static func read(_ file: URL) async -> Waveform? {
        guard let audio = try? AVAudioFile(forReading: file), audio.length > 0,
            let buffer = AVAudioPCMBuffer(
                pcmFormat: audio.processingFormat, frameCapacity: 65_536)
        else { return nil }
        var energy = [Double](repeating: 0, count: columns)
        var counts = [Double](repeating: 0, count: columns)
        var frame: AVAudioFramePosition = 0
        while frame < audio.length, !Task.isCancelled {
            guard (try? audio.read(into: buffer)) != nil, buffer.frameLength > 0,
                let samples = buffer.floatChannelData?[0]
            else { break }
            for offset in 0..<Int(buffer.frameLength) {
                let place = (frame + Int64(offset)) * Int64(columns) / audio.length
                let column = min(Int(place), columns - 1)
                energy[column] += Double(samples[offset] * samples[offset])
                counts[column] += 1
            }
            frame += Int64(buffer.frameLength)
        }
        guard frame > 0, !Task.isCancelled else { return nil }
        let volumes = zip(energy, counts).map { ($0 / max($1, 1)).squareRoot() }
        let loudest = max(volumes.max() ?? 0, 0.03)
        return Waveform(levels: volumes.map { $0 / loudest })
    }
}

@Observable
final class Waveforms {
    private(set) var ready: [URL: Waveform] = [:]

    @ObservationIgnored private let read: @MainActor (URL) async -> Waveform?
    @ObservationIgnored private var tried: Set<URL> = []
    @ObservationIgnored private var waiting: [URL] = []
    @ObservationIgnored private var reading: Task<Void, Never>?

    init(read: @escaping @MainActor (URL) async -> Waveform? = { await Waveform.read($0) }) {
        self.read = read
    }

    func load(_ files: [URL]) {
        let new = files.filter { !tried.contains($0) }
        tried.formUnion(new)
        waiting += new
        guard reading == nil, !waiting.isEmpty else { return }
        reading = Task {
            while !waiting.isEmpty {
                let file = waiting.removeFirst()
                ready[file] = await read(file)
            }
            reading = nil
        }
    }
}
