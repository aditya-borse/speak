import AppKit
import SpeakCore
import SwiftUI

struct SystemSettingsPane: View {
    let appState: AppState

    var body: some View {
        let permissions = appState.permissions
        let fnUsage = permissions.macOSFnUsage

        Form {
            Section("Permissions & Shortcuts") {
                StatusRow(
                    symbol: "mic.fill",
                    tint: .red,
                    title: "Microphone",
                    caption: "Hears you while you dictate.",
                    status: permissions.microphoneGranted ? "Granted" : "Required",
                    isGood: permissions.microphoneGranted,
                    action: permissions.openMicrophoneSettings
                )
                StatusRow(
                    symbol: "accessibility",
                    tint: SpeakTheme.blue,
                    title: "Accessibility",
                    caption: "Detects the fn key and pastes at your cursor.",
                    status: permissions.accessibilityGranted ? "Granted" : "Required",
                    isGood: permissions.accessibilityGranted,
                    action: {
                        if !permissions.accessibilityGranted {
                            permissions.promptAccessibility()
                        }
                        permissions.openAccessibilitySettings()
                    }
                )
                StatusRow(
                    symbol: "keyboard",
                    tint: SpeakTheme.indigo,
                    title: "Global fn shortcut",
                    caption: eventTapCaption,
                    status: appState.isEventTapActive ? "Active" : (appState.isEventTapRunning ? "Listen Only" : "Waiting"),
                    isGood: appState.isEventTapActive,
                    action: permissions.openAccessibilitySettings
                )
                StatusRow(
                    symbol: "globe",
                    tint: SpeakTheme.teal,
                    title: "macOS 🌐 key",
                    caption: fnUsage.mayConflictWithDoubleTapFn
                        ? "Set to “\(fnUsage.label)”. Choose Do Nothing so it doesn’t interrupt dictation."
                        : "Set to Do Nothing, so it won’t interrupt dictation.",
                    status: fnUsage.mayConflictWithDoubleTapFn ? "May Conflict" : "Ready",
                    isGood: !fnUsage.mayConflictWithDoubleTapFn,
                    action: permissions.openKeyboardSettings
                )
            }

            Section("TinyASR Runtime") {
                LabeledContent("Engine", value: "TinyASR, C API v\(TinyASREngine.libraryVersion)")
                LabeledContent("Performance cores", value: "\(TinyASREngine.performanceCoreCount) threads")
                LabeledContent {
                    Button("Reveal Models Folder") {
                        try? appState.modelManager.ensureDirectoryExists()
                        NSWorkspace.shared.activateFileViewerSelecting([appState.modelManager.modelsDirectory])
                    }
                    .glassButton()
                } label: {
                    Text("Models")
                    Text((appState.modelManager.modelsDirectory.path as NSString).abbreviatingWithTildeInPath)
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { permissions.refresh() }
    }

    private var eventTapCaption: String {
        if appState.isEventTapActive { return "Listening for fn, with Esc to cancel." }
        if appState.isEventTapRunning { return "fn works, but Esc also reaches the active app." }
        return "Starts as soon as Accessibility is allowed."
    }
}

private struct StatusRow: View {
    let symbol: String
    let tint: Color
    let title: String
    let caption: String
    let status: String
    let isGood: Bool
    let action: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            SettingsBadge(symbol: symbol, tint: tint, size: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(caption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            StatusCapsule(text: status, isGood: isGood)
            Button("Open Settings", action: action)
                .glassButton()
                .controlSize(.small)
                .accessibilityLabel("Open \(title) settings")
        }
        .padding(.vertical, 2)
    }
}
