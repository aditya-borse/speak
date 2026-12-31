import SpeakCore
import SwiftUI

struct LiveWaveform: View {
    let appState: AppState
    let barCount: Int
    var barWidth: CGFloat = 2.5
    var spacing: CGFloat = 2
    var maxHeight: CGFloat = 16
    var mirrored = false

    var body: some View {
        let levels = appState.waveformLevels
        HStack(spacing: spacing) {
            ForEach(0..<barCount, id: \.self) { index in
                let height = barHeight(index: index, levels: levels)
                Capsule(style: .continuous)
                    .fill(SpeakTheme.accentGradient)
                    .frame(width: barWidth, height: height)
                    .animation(.easeOut(duration: 0.1), value: height)
            }
        }
        .frame(height: maxHeight)
        .accessibilityHidden(true)
    }

    private func barHeight(index: Int, levels: [Float]) -> CGFloat {
        let middle = CGFloat(barCount - 1) / 2
        let distance = abs(CGFloat(index) - middle)
        let levelIndex = mirrored
            ? levels.count - 1 - Int(distance.rounded())
            : levels.count - barCount + index
        let level = levels.indices.contains(levelIndex) ? CGFloat(levels[levelIndex]) : 0.08
        let taper = 1 - 0.4 * distance / max(1, middle)
        return max(barWidth, min(maxHeight, level * maxHeight * taper))
    }
}

struct ActiveDot: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { context in
            let phase = context.date.timeIntervalSinceReferenceDate / 1.4 * 2 * .pi
            let pulse = reduceMotion ? 1 : 0.5 + 0.5 * sin(phase)
            Circle()
                .fill(SpeakTheme.blue)
                .frame(width: 6, height: 6)
                .opacity(0.65 + 0.35 * pulse)
                .shadow(color: SpeakTheme.blue.opacity(0.25 + 0.35 * pulse), radius: 2 + 1.5 * pulse)
        }
        .frame(width: 6, height: 6)
        .accessibilityHidden(true)
    }
}

struct ElapsedTimer: View {
    let appState: AppState

    var body: some View {
        let total = max(0, Int(appState.recordingDuration))
        Text(String(format: "%d:%02d", total / 60, total % 60))
            .font(.system(size: 11, weight: .medium, design: .monospaced))
            .foregroundStyle(.white.opacity(0.72))
            .lineLimit(1)
            .fixedSize()
    }
}

struct BlueSpinner: View {
    var size: CGFloat = 13

    var body: some View {
        TimelineView(.animation) { context in
            let turn = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 0.9) / 0.9
            Circle()
                .trim(from: 0, to: 0.72)
                .stroke(
                    AngularGradient(
                        colors: [SpeakTheme.blue.opacity(0), SpeakTheme.sky],
                        center: .center,
                        startAngle: .zero,
                        endAngle: .degrees(260)
                    ),
                    style: StrokeStyle(lineWidth: 2, lineCap: .round)
                )
                .rotationEffect(.degrees(turn * 360))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct TranscribingLabel: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { context in
            let t = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.6) / 1.6
            let x = reduceMotion ? 0.5 : -0.4 + 1.8 * t
            Text("Transcribing")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(
                    LinearGradient(
                        colors: [.white.opacity(0.55), .white, .white.opacity(0.55)],
                        startPoint: UnitPoint(x: x - 0.35, y: 0.5),
                        endPoint: UnitPoint(x: x + 0.35, y: 0.5)
                    )
                )
                .lineLimit(1)
                .fixedSize()
        }
    }
}

struct OverlayIconButton: View {
    enum Kind { case cancel, finish }

    let kind: Kind
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: kind == .cancel ? "xmark" : "checkmark")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.white.opacity(kind == .cancel && !isHovered ? 0.7 : 1))
                .frame(width: 20, height: 20)
                .background(Circle().fill(fill))
                .contentShape(Circle())
        }
        .buttonStyle(PressScaleStyle())
        .onHover { isHovered = $0 }
        .animation(.easeOut(duration: 0.12), value: isHovered)
        .help(kind == .cancel ? "Cancel (Esc)" : "Finish & Paste (fn)")
        .accessibilityLabel(kind == .cancel ? "Cancel dictation" : "Finish and paste")
    }

    private var fill: Color {
        switch kind {
        case .cancel: return .white.opacity(isHovered ? 0.22 : 0.12)
        case .finish: return isHovered ? SpeakTheme.sky : SpeakTheme.blue
        }
    }
}

private struct PressScaleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.88 : 1)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

struct LiveTranscriptView: View {
    let appState: AppState
    let height: CGFloat

    @State private var contentHeight: CGFloat = 0
    private let bottomID = "transcript-bottom"

    var body: some View {
        let text = LiveTranscriptWindow.tail(of: appState.liveTranscript)
        let overflows = contentHeight > height + 1

        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    Text(text)
                        .font(.system(size: 13, weight: .medium))
                        .lineSpacing(2.5)
                        .foregroundStyle(.white.opacity(0.94))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Color.clear.frame(height: 1).id(bottomID)
                }
                .background(
                    GeometryReader { geo in
                        Color.clear.preference(key: ContentHeightKey.self, value: geo.size.height)
                    }
                )
            }
            .scrollDisabled(true)
            .onPreferenceChange(ContentHeightKey.self) { newHeight in
                contentHeight = newHeight
                withAnimation(.easeOut(duration: 0.28)) {
                    proxy.scrollTo(bottomID, anchor: .bottom)
                }
            }
            .onAppear { proxy.scrollTo(bottomID, anchor: .bottom) }
        }
        .frame(height: height)
        .mask(
            LinearGradient(
                stops: [
                    .init(color: .black.opacity(overflows ? 0 : 1), location: 0),
                    .init(color: .black, location: 0.34),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .animation(.easeOut(duration: 0.2), value: overflows)
    }
}

private struct ContentHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

struct OverlayProgressBar: View {
    let fraction: Double

    var body: some View {
        GeometryReader { geo in
            Capsule()
                .fill(.white.opacity(0.12))
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(LinearGradient(
                            colors: [SpeakTheme.blue, SpeakTheme.sky],
                            startPoint: .leading,
                            endPoint: .trailing
                        ))
                        .frame(width: geo.size.width * max(0.02, min(1, fraction)))
                        .animation(.easeOut(duration: 0.25), value: fraction)
                }
        }
        .frame(height: 3)
        .accessibilityHidden(true)
    }
}

struct DownloadRow: View {
    let label: String
    let fraction: Double

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Text(label)
                    .foregroundStyle(.white.opacity(0.85))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 0)
                Text("\(Int(max(0, min(1, fraction)) * 100))%")
                    .monospacedDigit()
                    .foregroundStyle(SpeakTheme.sky)
            }
            .font(.system(size: 10.5, weight: .medium))
            OverlayProgressBar(fraction: fraction)
        }
    }
}

struct ToastRow: View {
    let message: String
    let isError: Bool

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(isError ? SpeakTheme.warning : SpeakTheme.blue)
            Text(message)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.94))
                .lineLimit(2)
                .truncationMode(.tail)
        }
    }
}
