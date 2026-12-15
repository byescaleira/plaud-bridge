import SwiftUI

struct RecordingRow: View {
    let recording: RecentRecording
    let waveform: Waveform?
    let player: RecordingPlayer
    let retry: (() -> Void)?

    private static let step = 0.05

    @State private var width = 1.0

    private var isCurrent: Bool { player.current == recording.file }
    private var isPlaying: Bool { isCurrent && player.isPlaying }
    private var position: Double { isCurrent ? player.position : 0 }
    private var day: String { RecordingText.day(recording.startedAt) }

    private var detail: String {
        player.failed == recording.file ? MenuText.couldNotPlay.localized : recording.detail
    }

    var body: some View {
        RowLayout(title: day, detail: detail) {
            Button {
                player.toggle(recording.file)
            } label: {
                Label(
                    "\((isPlaying ? MenuText.pause : .listen).localized), \(day)",
                    systemImage: isPlaying ? "pause.fill" : "play.fill"
                )
                .labelStyle(.iconOnly)
                .frame(width: 14, height: 18)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .help((isPlaying ? MenuText.pause : .listen).localized)
        } wave: {
            WaveView(levels: waveform?.levels, position: position)
                .contentShape(.rect)
                .onGeometryChange(for: Double.self) {
                    $0.size.width
                } action: {
                    width = $0
                }
                .gesture(
                    SpatialTapGesture().onEnded {
                        player.seek(recording.file, to: $0.location.x / width)
                    }
                )
                .focusable(isCurrent)
                .onMoveCommand { direction in
                    if direction == .left { skip(-Self.step) }
                    if direction == .right { skip(Self.step) }
                }
                .accessibilityElement()
                .accessibilityLabel("\(MenuText.position.localized), \(day)")
                .accessibilityValue(position.formatted(.percent.precision(.fractionLength(0))))
                .accessibilityAdjustableAction { direction in
                    skip(direction == .increment ? Self.step : -Self.step)
                }
                .accessibilityHidden(!isCurrent)
        } trailing: {
            if let retry {
                Button(action: retry) {
                    Label(
                        "\(MenuText.tryAgain.localized), \(day)", systemImage: "arrow.clockwise"
                    )
                    .labelStyle(.iconOnly)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .help(MenuText.tryAgain.localized)
            }
        }
        .contextMenu {
            Button(MenuText.showInFinder.localized) {
                NSWorkspace.shared.activateFileViewerSelecting([recording.file])
            }
            if let retry { Button(MenuText.tryAgain.localized, action: retry) }
        }
    }

    private func skip(_ part: Double) {
        if isCurrent { player.seek(recording.file, to: position + part) }
    }
}

struct ArrivingRow: View {
    let startedAt: Date
    let fraction: Double

    var body: some View {
        RowLayout(
            title: RecordingText.day(startedAt), detail: MenuText.downloading.localized
        ) {
            Image(systemName: "arrow.down").foregroundStyle(.secondary)
                .accessibilityHidden(true)
        } wave: {
            WaveView(levels: nil, position: fraction).accessibilityHidden(true)
        } trailing: {
            EmptyView()
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(fraction.formatted(.percent.precision(.fractionLength(0))))
    }
}

private struct RowLayout<Leading: View, Wave: View, Trailing: View>: View {
    let title: String
    let detail: String
    @ViewBuilder let leading: Leading
    @ViewBuilder let wave: Wave
    @ViewBuilder let trailing: Trailing

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 11) {
                leading.frame(width: 24)
                VStack(spacing: 3) {
                    wave
                    HStack {
                        Text(title).fontWeight(.medium).layoutPriority(1)
                        Spacer()
                        Text(detail).foregroundStyle(.secondary).minimumScaleFactor(0.8)
                    }
                    .font(.subheadline)
                    .monospacedDigit()
                    .lineLimit(1)
                }
                trailing
            }
            .padding(.vertical, 8)
        }
        .padding(.horizontal, 14)
    }
}

struct WaveView: View {
    static let height = 20.0

    let levels: [Double]?
    let position: Double

    var body: some View {
        Canvas { context, size in
            let step = size.width / Double(Waveform.columns)
            for column in 0..<Waveform.columns {
                let height = levels.map { max($0[column] * size.height, 2) } ?? 2
                let bar = Path(
                    roundedRect: CGRect(
                        x: Double(column) * step, y: (size.height - height) / 2, width: 2,
                        height: height), cornerRadius: 1)
                let isPast = Double(column) / Double(Waveform.columns) < position
                context.fill(bar, with: isPast ? .style(.tint) : .style(.secondary))
            }
        }
        .frame(height: Self.height)
    }
}
