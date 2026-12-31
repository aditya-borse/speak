import SpeakCore
import SwiftUI

struct MenuBarView: View {
    let appState: AppState
    let onOpenSettings: () -> Void
    let onQuit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            headerSection

            if !appState.permissions.allRequiredGranted {
                permissionsBanner
            }

            if let download = appState.activeDownload {
                downloadBanner(download)
            }

            shortcutsCard

            VStack(spacing: 8) {
                languageRow
                overlayRow
            }

            if !appState.history.items.isEmpty {
                recentHistorySection
            }

            Divider()

            footerRow
        }
        .padding(14)
        .frame(width: 336)
    }

    private var headerSection: some View {
        HStack(spacing: 10) {
            Image(systemName: "waveform")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 32, height: 32)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(SpeakTheme.accentGradient)
                )
                .accessibilityHidden(true)

            Text("Speak")
                .font(.system(size: 15, weight: .semibold))

            statusIndicator

            Spacer(minLength: 8)

            Button {
                appState.toggleManualDictation()
            } label: {
                Image(systemName: appState.isDictating ? "stop.fill" : "mic.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(appState.isDictating ? .white : .primary)
                    .frame(width: 30, height: 30)
                    .background(
                        Circle().fill(appState.isDictating ? SpeakTheme.blue : Color.primary.opacity(0.08))
                    )
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(!appState.isModelReady)
            .help(appState.isDictating ? "Stop Dictation" : "Start Hands-Free Dictation")
            .accessibilityLabel(appState.isDictating ? "Stop Dictation" : "Start Hands-Free Dictation")
        }
    }

    @ViewBuilder
    private var statusIndicator: some View {
        if appState.isDictating {
            statusLabel("Listening…", color: SpeakTheme.blue)
        } else if appState.isModelLoading {
            statusLabel("Loading…", color: .secondary)
        } else if !appState.isModelReady {
            statusLabel("Model not loaded", color: SpeakTheme.warning)
                .help(appState.lastError ?? "The speech model could not be loaded.")
        }
    }

    private func statusLabel(_ text: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 5, height: 5)
            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    private var permissionsBanner: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Permissions Required", systemImage: "lock.shield.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.orange)

            if !appState.permissions.microphoneGranted {
                HStack {
                    Text("Microphone access")
                        .font(.system(size: 11))
                    Spacer()
                    Button("Grant") {
                        Task {
                            let ok = await appState.permissions.requestMicrophone()
                            if !ok {
                                appState.permissions.openMicrophoneSettings()
                            }
                        }
                    }
                    .controlSize(.mini)
                }
            }

            if !appState.permissions.accessibilityGranted {
                HStack {
                    Text("Accessibility (fn key & auto-paste)")
                        .font(.system(size: 11))
                    Spacer()
                    Button("Allow") {
                        appState.permissions.promptAccessibility()
                        appState.permissions.openAccessibilitySettings()
                    }
                    .controlSize(.mini)
                }
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.orange.opacity(0.10))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Color.orange.opacity(0.30), lineWidth: 1)
                )
        )
    }

    private func downloadBanner(_ progress: DownloadProgress) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(progress.label)
                .font(.system(size: 11, weight: .medium))
                .lineLimit(1)
            ProgressView(value: max(0.02, min(1.0, progress.fractionCompleted)))
                .progressViewStyle(.linear)
                .tint(SpeakTheme.blue)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(SpeakTheme.blue.opacity(0.10))
        )
    }

    private var shortcutsCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                shortcutBadge("Hold fn")
                Text("Push to talk · release to paste")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Spacer()
            }
            HStack {
                shortcutBadge("fn × 2")
                Text("Hands-free · tap fn to stop, Esc to cancel")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Spacer()
            }
            if appState.permissions.macOSFnUsage.mayConflictWithDoubleTapFn {
                HStack(spacing: 4) {
                    Image(systemName: "info.circle")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                    Text("Tip: Set Keyboard → Press 🌐 to Do Nothing")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Open") {
                        appState.permissions.openKeyboardSettings()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(SpeakTheme.labelBlue)
                }
                .padding(.top, 2)
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.04))
        )
    }

    private func shortcutBadge(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold).monospaced())
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Color.primary.opacity(0.10))
            )
    }

    private var languageRow: some View {
        settingRow("Language") {
            if appState.loadedLanguages.isEmpty {
                Text(ModelCatalog.friendlyLanguageName(for: appState.settings.selectedLanguage))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            } else {
                Picker("Language", selection: Binding(
                    get: { appState.settings.selectedLanguage },
                    set: { appState.settings.selectedLanguage = $0 }
                )) {
                    ForEach(appState.loadedLanguages, id: \.self) { code in
                        Text(ModelCatalog.friendlyLanguageName(for: code)).tag(code)
                    }
                }
                .labelsHidden()
            }
        }
    }

    private var overlayRow: some View {
        settingRow("Overlay") {
            Picker("Overlay", selection: Binding(
                get: { appState.settings.overlayStyle },
                set: { appState.selectOverlayStyle($0) }
            )) {
                ForEach(OverlayStyle.allCases) { style in
                    Text(style.shortName).tag(style)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .tint(SpeakTheme.blue)
        }
    }

    private func settingRow(_ title: String, @ViewBuilder control: () -> some View) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 12, weight: .medium))
            Spacer()
            control()
                .frame(width: 172, alignment: .trailing)
        }
        .frame(minHeight: 22)
    }

    private var recentHistorySection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Recent")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(appState.history.items.count)")
                    .font(.system(size: 10).monospacedDigit())
                    .foregroundStyle(.tertiary)
            }

            VStack(spacing: 4) {
                ForEach(appState.history.items.prefix(4)) { record in
                    Button {
                        appState.textInserter.copyToClipboard(record.text)
                        appState.showToast("Copied to clipboard", isError: false, duration: 1.4)
                    } label: {
                        HStack(spacing: 8) {
                            Text(record.text)
                                .font(.system(size: 11.5))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Image(systemName: "doc.on.doc")
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(Color.primary.opacity(0.04))
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Click to copy")
                }
            }
        }
    }

    private var footerRow: some View {
        HStack {
            Button {
                onOpenSettings()
            } label: {
                Label("Settings…", systemImage: "gearshape")
                    .font(.system(size: 12))
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                onQuit()
            } label: {
                Text("Quit Speak")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
    }
}
