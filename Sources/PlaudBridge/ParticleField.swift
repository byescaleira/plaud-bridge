import Foundation
import simd

enum ParticleShape: Equatable {
    case globe
    case cloud
    case arriving(Double)
    case text
    case check
    case resting
    case wave(levels: [Double], position: Double)

    var kind: Int {
        switch self {
        case .globe: 0
        case .cloud: 1
        case .arriving: 2
        case .text: 3
        case .check: 4
        case .resting: 5
        case .wave: 6
        }
    }
}

struct Particle {
    let home: SIMD3<Double>
    let u: Double
    let v: Double
    let w: Double
    let tone: Int
    let word: SIMD2<Double>
    let rank: Double
    var position: SIMD3<Double>
    var push = SIMD2<Double>.zero
}

struct ParticleField {
    static let tones = 4
    static let count = 2_400

    private static let goldenAngle = Double.pi * (3 - 5.0.squareRoot())
    private static let tilt = 0.38
    private static let lines: [[Double]] = [
        [0.5, 0.28, 0.42, 0.3], [0.3, 0.55, 0.22, 0.36], [0.42, 0.2, 0.5, 0.34],
        [0.26, 0.44, 0.36, 0.4], [0.48, 0.3],
    ]

    private(set) var particles: [Particle]
    private(set) var time = 0.0
    private var shapeStart = 0.0
    private var kind: Int?

    init(count: Int = Self.count) {
        let words = Self.lines.enumerated().flatMap { row, line in
            var x = -0.92
            return line.map { width in
                defer { x += width + 0.1 }
                return (x: x, y: Double(row - 2) * 0.3, width: width)
            }
        }
        let total = words.reduce(0) { $0 + $1.width }
        particles = (0..<count).map { index in
            let rank = (Double(index) + 0.5) / Double(count)
            let y = 1 - 2 * rank
            let ring = (1 - y * y).squareRoot()
            let angle = Double(index) * Self.goldenAngle
            var offset = rank * total
            var place = SIMD2(words[0].x, words[0].y)
            for word in words {
                if offset <= word.width {
                    place = SIMD2(word.x + offset, word.y)
                    break
                }
                offset -= word.width
            }
            return Particle(
                home: SIMD3(cos(angle) * ring, y, sin(angle) * ring), u: Self.noise(index, 1),
                v: Self.noise(index, 2), w: Self.noise(index, 3),
                tone: Int(pow(Self.noise(index, 4), 1.5) * Double(Self.tones)), word: place,
                rank: rank,
                position: SIMD3(cos(angle) * ring, y, sin(angle) * ring) * 1.3)
        }
    }

    mutating func advance(by step: Double, shape: ParticleShape, pointer: SIMD2<Double>? = nil) {
        follow(shape)
        time += step
        for index in particles.indices {
            let target = Self.target(
                particles[index], shape: shape, time: time, elapsed: time - shapeStart)
            let pull = 1 - exp(-step * (3.2 + particles[index].w * 5))
            particles[index].position += (target - particles[index].position) * pull
            var push = particles[index].push
            if let pointer {
                let away = Self.projected(particles[index].position) + push - pointer
                let distance = max(simd_length(away), 0.001)
                if distance < 0.56 { push += away / distance * (0.56 - distance) * 10 * step }
            }
            particles[index].push = push * exp(-step * 6)
        }
    }

    mutating func settle(into shape: ParticleShape) {
        follow(shape)
        for index in particles.indices {
            particles[index].position = Self.target(
                particles[index], shape: shape, time: 0, elapsed: nil)
            particles[index].push = .zero
        }
    }

    private mutating func follow(_ shape: ParticleShape) {
        guard kind != shape.kind else { return }
        kind = shape.kind
        shapeStart = time
    }

    static func projected(_ position: SIMD3<Double>) -> SIMD2<Double> {
        SIMD2(position.x, position.y) / (1 - position.z * 0.22)
    }

    static func target(
        _ particle: Particle, shape: ParticleShape, time: Double, elapsed: Double?
    ) -> SIMD3<Double> {
        switch shape {
        case .globe: sphere(particle, time: time, speed: 0.32)
        case .cloud: cloud(particle, time: time)
        case .arriving(let progress):
            particle.v < progress
                ? sphere(particle, time: time, speed: 0.75) : stream(particle, time: time)
        case .text: text(particle, time: time, elapsed: elapsed)
        case .check: check(particle)
        case .resting: resting(particle, time: time)
        case .wave(let levels, let position):
            wave(particle, levels: levels, position: position, time: time)
        }
    }

    private static func sphere(
        _ particle: Particle, time: Double, speed: Double
    ) -> SIMD3<Double> {
        let home = particle.home
        let turn = time * speed
        let x = home.x * cos(turn) + home.z * sin(turn)
        let z = home.z * cos(turn) - home.x * sin(turn)
        let waves = [
            0.022 * sin(home.x * 5 + time * 1.3), 0.022 * sin(home.y * 6 - time * 1.1),
            0.02 * sin(home.z * 7 + time * 0.9),
        ]
        var radius = waves.reduce(1.04, +)
        if particle.u > 0.93 {
            let sway: Double = 1 + 0.5 * sin(time + particle.v * 2 * .pi)
            radius += (particle.u - 0.93) * 3.2 * sway
        }
        let turned = SIMD3<Double>(
            x, home.y * cos(tilt) - z * sin(tilt), home.y * sin(tilt) + z * cos(tilt))
        return turned * radius
    }

    private static func cloud(_ particle: Particle, time: Double) -> SIMD3<Double> {
        let sway: Double = 0.14 * sin(time * 1.4 + particle.v * 2 * .pi)
        let spread: Double = 0.64 + 0.4 * particle.u + sway
        return sphere(particle, time: time, speed: 0.55) * spread
    }

    private static func stream(_ particle: Particle, time: Double) -> SIMD3<Double> {
        let travel = (time * 0.45 + particle.u).truncatingRemainder(dividingBy: 1)
        let angle = particle.w * 2 * .pi + travel * 5
        let radius = 1.8 - travel * 0.75
        return SIMD3(cos(angle) * radius, sin(angle) * radius * 0.68, sin(angle + 1) * 0.3)
    }

    private static func text(
        _ particle: Particle, time: Double, elapsed: Double?
    ) -> SIMD3<Double> {
        let written = elapsed.map { ($0 * 0.28).truncatingRemainder(dividingBy: 1.25) } ?? 1
        if particle.rank < written {
            return SIMD3(particle.word.x, particle.word.y + (particle.v - 0.5) * 0.1, 0.6)
        }
        let angle = time * 1.5 + particle.u * 2 * .pi
        return SIMD3(cos(angle) * 1.35, sin(angle) * 1.1, particle.v - 0.5)
    }

    private static func check(_ particle: Particle) -> SIMD3<Double> {
        if particle.w < 0.4 {
            let angle = particle.u * 2 * .pi
            return SIMD3(cos(angle) * 1.08, sin(angle) * 1.08, 0.2)
        }
        let spread = SIMD2(particle.v - 0.5, (particle.w - 0.7) / 0.6) * 0.17
        let corner = 0.34
        let stroke =
            particle.u < corner
            ? SIMD2(-0.46, 0.02) + SIMD2(0.32, 0.34) * (particle.u / corner)
            : SIMD2(-0.14, 0.36) + SIMD2(0.64, -0.76) * ((particle.u - corner) / (1 - corner))
        return SIMD3(stroke + spread, 0.8)
    }

    private static func resting(_ particle: Particle, time: Double) -> SIMD3<Double> {
        let angle = particle.u * 2 * .pi + time * 0.08
        let radius = particle.v.squareRoot() * 1.25
        return SIMD3(
            cos(angle) * radius, 0.72 + sin(angle) * radius * 0.2 + (particle.w - 0.5) * 0.06,
            sin(angle) * 0.8)
    }

    private static func wave(
        _ particle: Particle, levels: [Double], position: Double, time: Double
    ) -> SIMD3<Double> {
        guard !levels.isEmpty else { return resting(particle, time: time) }
        let column = min(Int(particle.u * Double(levels.count)), levels.count - 1)
        let place = (Double(column) + 0.5) / Double(levels.count)
        let height = max(levels[column], 0.04) * (0.9 + 0.1 * sin(time * 7 + Double(column)))
        return SIMD3(
            (place - 0.5) * 2.6, (particle.v - 0.5) * 1.7 * height, place <= position ? 0.7 : -0.5)
    }

    private static func noise(_ index: Int, _ salt: Double) -> Double {
        let value = sin(Double(index) * 127.1 + salt * 311.7) * 43_758.5453
        return value - value.rounded(.down)
    }
}
