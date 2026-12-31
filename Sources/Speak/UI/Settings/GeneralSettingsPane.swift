import SpeakCore
import SwiftUI

struct GeneralSettingsPane: View {
    let appState: AppState

    var body: some View {
        @Bindable var settings = appState.settings

        Form {
            Section("Output & Clipboard") {
                SettingsToggle(
                    title: "Keep transcription in clipboard",
                    caption: "Press ⌘V to paste your last dictation, even if the cursor wasn’t in a text box. When off, your previous clipboard is restored after pasting.",
                    isOn: $settings.keepInClipboard
                )
                SettingsToggle(
                    title: "Paste automatically",
                    caption: "Inserts text at the cursor in the active app. When off, dictations are only copied.",
                    isOn: $settings.autoPaste
                )
            }

            Section("Startup") {
                SettingsToggle(
                    title: "Launch Speak at login",
                    isOn: Binding(
                        get: { appState.permissions.launchAtLoginEnabled },
                        set: { appState.permissions.setLaunchAtLogin($0) }
                    )
                )
            }

            Section("Microphone & Accuracy") {
                HStack {
                    Picker("Microphone", selection: $settings.preferredInputDeviceUID) {
                        Text("System Default").tag("")
                        ForEach(appState.availableInputDevices) { device in
                            Text(device.isDefault ? "\(device.name) (Default)" : device.name)
                                .tag(device.uid)
                        }
                    }
                    Button {
                        appState.refreshInputDevices()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .buttonStyle(.borderless)
                    .help("Refresh Microphones")
                    .accessibilityLabel("Refresh Microphones")
                }

                Picker(selection: $settings.beamWidth) {
                    Text("1 (Fastest)").tag(1)
                    Text("2").tag(2)
                    Text("4 (Recommended)").tag(4)
                    Text("6 (Most Accurate)").tag(6)
                } label: {
                    Text("Second-pass beam width")
                    Text("Higher values check more alternatives when you finish speaking.")
                }
            }

            Section("fn Key Timing") {
                timingSlider(
                    "Hold threshold",
                    value: $settings.holdThresholdMs,
                    range: 140...450,
                    step: 10
                )
                timingSlider(
                    "Double-tap window",
                    value: $settings.doubleTapWindowMs,
                    range: 220...600,
                    step: 20
                )
            }
        }
        .formStyle(.grouped)
        .onAppear { appState.refreshInputDevices() }
    }

    private func timingSlider(
        _ title: String,
        value: Binding<Int>,
        range: ClosedRange<Double>,
        step: Double
    ) -> some View {
        LabeledContent(title) {
            HStack(spacing: 10) {
                Slider(
                    value: Binding(
                        get: { Double(value.wrappedValue) },
                        set: {
                            value.wrappedValue = Int(($0 / step).rounded() * step)
                            appState.syncShortcutTimings()
                        }
                    ),
                    in: range
                )
                .labelsHidden()
                .tint(SpeakTheme.blue)
                .frame(width: 170)
                .accessibilityLabel(title)
                Text("\(value.wrappedValue) ms")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 52, alignment: .trailing)
            }
        }
    }
}
