import AppKit
import SwiftUI

struct BridgeIcon: View {
    let status: MenuStatus

    var body: some View {
        Image(nsImage: Self.image(status.appearance, description: status.title))
            .accessibilityLabel(status.title)
    }

    static func image(
        _ appearance: MenuStatus.Appearance, description: String
    ) -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: true) { _ in
            NSColor.black.setFill()
            for dot in dots(appearance) {
                NSBezierPath(
                    ovalIn: NSRect(
                        x: 9 + dot.x - dot.radius, y: 9 + dot.y - dot.radius,
                        width: dot.radius * 2, height: dot.radius * 2)
                ).fill()
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = description
        return image
    }

    struct Dot: Equatable {
        let x: Double
        let y: Double
        let radius: Double
    }

    static func dots(_ appearance: MenuStatus.Appearance) -> [Dot] {
        switch appearance {
        case .connected: globe()
        case .searching:
            globe(radius: 4) + ring(radiusX: 7.8, radiusY: 7.8, centerY: 0, count: 10)
        case .downloading:
            globe().filter { $0.y > 1 } + line(from: (0, -8), to: (0, -1.8), count: 5)
                + [Dot(x: -2.2, y: -3.8, radius: 0.85), Dot(x: 2.2, y: -3.8, radius: 0.85)]
        case .transcribing:
            line(from: (-7, -5.5), to: (7, -5.5), count: 9)
                + line(from: (-7, -1.8), to: (4, -1.8), count: 7)
                + line(from: (-7, 1.8), to: (7, 1.8), count: 9)
                + line(from: (-7, 5.5), to: (0, 5.5), count: 5)
        case .released: ring(radiusX: 7.2, radiusY: 7.2, centerY: 0, count: 16)
        case .bluetoothOff:
            ring(radiusX: 7.6, radiusY: 2.8, centerY: 4, count: 16)
                + line(from: (-4, 4), to: (4, 4), count: 5)
        case .attention:
            ring(radiusX: 7.6, radiusY: 7.6, centerY: 0, count: 18)
                + line(from: (0, -4), to: (0, 0.8), count: 5, radius: 1.2)
                + [Dot(x: 0, y: 4, radius: 1.3)]
        }
    }

    private static func globe(radius: Double = 8) -> [Dot] {
        let spacing = 2.7
        let rows = Int(radius / spacing) + 1
        return (-rows...rows).flatMap { row in
            (-rows - 1...rows + 1).compactMap { column in
                let x = (Double(column) + (row.isMultiple(of: 2) ? 0 : 0.5)) * spacing
                let y = Double(row) * spacing * 0.87
                let distance = (x * x + y * y).squareRoot()
                guard distance <= radius else { return nil }
                return Dot(x: x, y: y, radius: 1.15 - 0.45 * distance / radius)
            }
        }
    }

    private static func ring(
        radiusX: Double, radiusY: Double, centerY: Double, count: Int
    ) -> [Dot] {
        (0..<count).map {
            let angle = Double($0) / Double(count) * 2 * .pi
            return Dot(x: cos(angle) * radiusX, y: centerY + sin(angle) * radiusY, radius: 0.85)
        }
    }

    private static func line(
        from start: (Double, Double), to end: (Double, Double), count: Int, radius: Double = 0.85
    ) -> [Dot] {
        (0..<count).map {
            let part = Double($0) / Double(count - 1)
            return Dot(
                x: start.0 + (end.0 - start.0) * part, y: start.1 + (end.1 - start.1) * part,
                radius: radius)
        }
    }
}
