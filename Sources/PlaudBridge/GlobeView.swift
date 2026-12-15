import SwiftUI
import simd

struct GlobeView: View {
    static let size = CGSize(width: 340, height: 224)

    private static let unit = 80.0
    private static let depths = 6

    let shape: ParticleShape
    let tone: PanelHeader.Tone
    let isMoving: Bool

    @Environment(\.colorScheme) private var scheme
    @State private var stage = Stage()

    var body: some View {
        let colors = Self.colors(tone, scheme)
        let isDark = scheme == .dark
        TimelineView(.animation(minimumInterval: Self.interval, paused: !isMoving)) { timeline in
            let paths = stage.paths(at: timeline.date, shape: shape, isMoving: isMoving)
            Canvas { context, size in
                if isDark {
                    let height = shape == .resting ? 0.74 : 0.5
                    let center = CGPoint(x: size.width / 2, y: size.height * height)
                    context.fill(
                        Path(CGRect(origin: .zero, size: size)),
                        with: .radialGradient(
                            Gradient(colors: [colors[2].opacity(0.2), colors[2].opacity(0)]),
                            center: center, startRadius: 10, endRadius: size.height / 2))
                    context.blendMode = .plusLighter
                }
                for (index, path) in paths.enumerated() {
                    let depth = (Double(index % Self.depths) + 0.5) / Double(Self.depths)
                    let opacity = (isDark ? 0.16 : 0.24) + 0.76 * depth * depth
                    context.fill(
                        path, with: .color(colors[index / Self.depths].opacity(opacity)))
                }
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .onContinuousHover { phase in
            if case .active(let place) = phase {
                stage.pointer = SIMD2(
                    (place.x - Self.size.width / 2) / Self.unit,
                    (place.y - Self.size.height / 2) / Self.unit)
            } else {
                stage.pointer = nil
            }
        }
        .accessibilityHidden(true)
    }

    private static var interval: Double {
        let process = ProcessInfo.processInfo
        let isHot = process.thermalState == .serious || process.thermalState == .critical
        return isHot || process.isLowPowerModeEnabled ? 1 / 20 : 1 / 60
    }

    private static func colors(_ tone: PanelHeader.Tone, _ scheme: ColorScheme) -> [Color] {
        let values: [UInt32] =
            switch (tone, scheme) {
            case (.normal, .dark): [0xFFFFFF, 0x8CCDFF, 0x409CFF, 0x5E5CE6]
            case (.good, .dark): [0xFFFFFF, 0x96F0BE, 0x30D158, 0x40C8E0]
            case (.warning, .dark): [0xFFECCD, 0xFFBE6E, 0xBE966E, 0x827D7D]
            case (.muted, .dark): [0xF2F2F5, 0xC4C4CC, 0x9A9AA5, 0x7C7C88]
            case (.normal, _): [0x003E96, 0x0066D6, 0x1E96EB, 0x5856D6]
            case (.good, _): [0x005A32, 0x0A8741, 0x1EAA5A, 0x008296]
            case (.warning, _): [0x824600, 0xB96400, 0x967D64, 0x7D7D82]
            case (.muted, _): [0x3C3C43, 0x5C5C66, 0x7C7C88, 0x9A9AA5]
            }
        return values.map {
            Color(
                red: Double($0 >> 16 & 0xFF) / 255, green: Double($0 >> 8 & 0xFF) / 255,
                blue: Double($0 & 0xFF) / 255)
        }
    }

    private final class Stage {
        var pointer: SIMD2<Double>?
        private var field = ParticleField()
        private var last: Date?

        func paths(at date: Date, shape: ParticleShape, isMoving: Bool) -> [Path] {
            if isMoving {
                let step = last.map { min(max(date.timeIntervalSince($0), 0), 0.05) } ?? 0
                field.advance(by: step, shape: shape, pointer: pointer)
                last = date
            } else {
                field.settle(into: shape)
                last = nil
            }
            var paths = [Path](repeating: Path(), count: ParticleField.tones * GlobeView.depths)
            for particle in field.particles {
                let place = ParticleField.projected(particle.position) + particle.push
                let depth = min(max((particle.position.z + 1.1) / 2.2, 0), 0.999)
                let radius = 0.4 + 0.95 * depth * (0.55 + particle.v * 0.65)
                let bucket =
                    particle.tone * GlobeView.depths + Int(depth * Double(GlobeView.depths))
                paths[bucket].addEllipse(
                    in: CGRect(
                        x: GlobeView.size.width / 2 + place.x * GlobeView.unit - radius,
                        y: GlobeView.size.height / 2 + place.y * GlobeView.unit - radius,
                        width: radius * 2, height: radius * 2))
            }
            return paths
        }
    }
}
