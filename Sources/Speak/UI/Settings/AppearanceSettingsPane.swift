import SpeakCore
import SwiftUI

struct AppearanceSettingsPane: View {
    let appState: AppState

    var body: some View {
        @Bindable var settings = appState.settings

        Form {
            Section("Dictation Overlay") {
                HStack(spacing: 14) {
                    ForEach(OverlayStyle.allCases) { style in
                        OverlayStyleCard(style: style, isSelected: settings.overlayStyle == style) {
                            appState.selectOverlayStyle(style)
                        }
                    }
                }
                .padding(.vertical, 4)

                LabeledContent {
                    Button {
                        appState.previewOverlay()
                    } label: {
                        Label("Preview Overlay", systemImage: "play.fill")
                    }
                    .glassButton(prominent: true)
                } label: {
                    Text("See it on screen")
                    Text("Plays a short simulated dictation. The microphone stays off.")
                }
            }

            Section("Feedback") {
                SettingsToggle(
                    title: "Live streaming preview",
                    caption: "Shows your words in the overlay as you speak.",
                    isOn: $settings.showLivePreview
                )
                SettingsToggle(
                    title: "Sound cues",
                    caption: "Subtle sounds when dictation starts, finishes, or is cancelled.",
                    isOn: $settings.soundFeedback
                )
            }

            Section("Text Formatting") {
                SettingsToggle(
                    title: "Split long dictations into paragraphs",
                    caption: "Uses the on-device TinyPar model (~0.7 MB).",
                    isOn: Binding(
                        get: { settings.enableParagraphing },
                        set: { newValue in
                            settings.enableParagraphing = newValue
                            Task { await appState.updateParagraphingSetting() }
                        }
                    )
                )
                SettingsToggle(
                    title: "Strip trailing ellipsis",
                    caption: "Removes the “…” added when you stop mid-thought.",
                    isOn: $settings.stripTrailingEllipsis
                )
            }
        }
        .formStyle(.grouped)
    }
}

private struct OverlayStyleCard: View {
    let style: OverlayStyle
    let isSelected: Bool
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)

        Button(action: action) {
            VStack(spacing: 8) {
                OverlayStyleIllustration(style: style)
                    .frame(height: 104)
                    .clipShape(shape)
                    .overlay(shape.strokeBorder(Color.primary.opacity(0.12), lineWidth: 1))
                    .padding(4)
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(
                                isSelected ? SpeakTheme.blue : Color.primary.opacity(isHovered ? 0.15 : 0),
                                lineWidth: 2.5
                            )
                    )

                HStack(spacing: 5) {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(isSelected ? AnyShapeStyle(SpeakTheme.blue) : AnyShapeStyle(.tertiary))
                    Text(style.displayName)
                        .fontWeight(isSelected ? .semibold : .regular)
                }
                .font(.system(size: 12))
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(.easeOut(duration: 0.15), value: isSelected)
        .animation(.easeOut(duration: 0.15), value: isHovered)
        .accessibilityLabel(style.displayName)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct OverlayStyleIllustration: View {
    let style: OverlayStyle

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.16, green: 0.20, blue: 0.26),
                    Color(red: 0.28, green: 0.35, blue: 0.44),
                    Color(red: 0.44, green: 0.51, blue: 0.60),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            VStack(spacing: 0) {
                Rectangle()
                    .fill(.black.opacity(0.22))
                    .frame(height: 9)
                Spacer()
                RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                    .fill(.white.opacity(0.32))
                    .frame(width: 74, height: 9)
                    .padding(.bottom, 4)
            }

            switch style {
            case .dynamicNotch:
                VStack(spacing: 5) {
                    HStack {
                        miniWaveform
                        Spacer()
                        miniButtons
                    }
                    .frame(height: 11)
                    miniText(widths: [82, 60])
                }
                .padding(.horizontal, 11)
                .padding(.bottom, 7)
                .frame(width: 118)
                .background(NotchShape(topCornerRadius: 4, bottomCornerRadius: 8).fill(.black))
                .frame(maxHeight: .infinity, alignment: .top)
            case .bottomPill:
                VStack(spacing: 3) {
                    miniText(widths: [76, 80, 52])
                        .padding(7)
                        .frame(width: 98, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(.black.opacity(0.9)))
                    HStack {
                        miniWaveform
                        Spacer()
                        miniButtons
                    }
                    .padding(.horizontal, 6)
                    .frame(width: 98, height: 14)
                    .background(Capsule().fill(.black.opacity(0.9)))
                }
                .padding(.bottom, 17)
                .frame(maxHeight: .infinity, alignment: .bottom)
            }
        }
        .accessibilityHidden(true)
    }

    private var miniWaveform: some View {
        HStack(spacing: 1.5) {
            ForEach(Array([3, 6, 4, 8, 5, 7, 3].enumerated()), id: \.offset) { _, height in
                Capsule()
                    .fill(SpeakTheme.accentGradient)
                    .frame(width: 1.5, height: CGFloat(height))
            }
        }
    }

    private var miniButtons: some View {
        HStack(spacing: 2.5) {
            Circle().fill(.white.opacity(0.3))
            Circle().fill(SpeakTheme.blue)
        }
        .frame(width: 14.5, height: 6)
    }

    private func miniText(widths: [CGFloat]) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(Array(widths.enumerated()), id: \.offset) { index, width in
                Capsule()
                    .fill(.white.opacity(index == 0 ? 0.45 : 0.8))
                    .frame(width: width, height: 2.5)
            }
        }
    }
}
