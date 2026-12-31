import AppKit
import Foundation
import Observation
import SpeakCore

public enum OverlayStatus: Equatable {
    case hidden
    case recording(mode: DictationTriggerMode)
    case transcribing
    case downloading(label: String, fraction: Double)
    case toast(message: String, isError: Bool)
}

@MainActor
@Observable
final class AppState {
    let settings = SettingsStore()
    let permissions = PermissionsManager()
    let history = HistoryStore()
    let modelManager = ModelManager()
    let asrEngine = TinyASREngine()
    let audioRecorder = AudioRecorder()
    let textInserter = TextInserter()
    let soundFeedback = SoundFeedback()
    let fnMonitor: FnKeyMonitor

    var overlayStatus: OverlayStatus = .hidden
    var liveTranscript: String = ""
    var waveformLevels: [Float] = Array(repeating: 0.08, count: 16)
    var recordingDuration: TimeInterval = 0

    var isModelReady: Bool = false
    var isModelLoading: Bool = false
    var activeDownload: DownloadProgress?
    var loadedLanguages: [String] = []
    var installedPackIDs: Set<String> = []
    var downloadingPackIDs: Set<String> = []
    var lastError: String?
    var availableInputDevices: [AudioInputDevice] = []
    var isEventTapRunning: Bool = false
    var isEventTapActive: Bool = false

    private enum CapturePhase: Equatable {
        case idle
        case preCapturing
        case streaming(DictationTriggerMode)
        case finishing
    }

    private var capturePhase: CapturePhase = .idle
    private var preCaptureBuffer: [[Float]] = []
    private var preCaptureSampleCount: Int = 0
    private var sessionStartDate: Date?
    private var durationTimer: Timer?
    private var permissionPollTimer: Timer?
    private var toastHideTask: Task<Void, Never>?
    private var previewTask: Task<Void, Never>?
    private var sessionGeneration: UInt64 = 0

    var isDictating: Bool {
        if case .streaming = capturePhase { return true }
        return false
    }

    init() {
        self.fnMonitor = FnKeyMonitor(
            holdThreshold: settings.holdThresholdSeconds,
            doubleTapWindow: settings.doubleTapWindowSeconds
        )
        wireCallbacks()
        refreshInstalledPacks()
        refreshInputDevices()
    }

    func bootstrap() {
        permissions.refresh()
        startEventTapIfPossible()
        startPermissionPolling()

        Task {
            if permissions.microphoneStatus == .notDetermined {
                _ = await permissions.requestMicrophone()
            }
            await loadSelectedModel()
        }
    }

    func shutdown() {
        permissionPollTimer?.invalidate()
        permissionPollTimer = nil
        stopDurationTimer()
        fnMonitor.stop()
        audioRecorder.stop()
        asrEngine.cancelSession()
    }

    func refreshInstalledPacks() {
        installedPackIDs = Set(modelManager.installedPackIDs())
    }

    func refreshInputDevices() {
        availableInputDevices = AudioRecorder.availableInputDevices()
    }

    func syncShortcutTimings() {
        fnMonitor.updateTimings(
            holdThreshold: settings.holdThresholdSeconds,
            doubleTapWindow: settings.doubleTapWindowSeconds
        )
    }

    func startEventTapIfPossible() {
        if !fnMonitor.isRunning {
            _ = fnMonitor.start()
        }
        isEventTapRunning = fnMonitor.isRunning
        isEventTapActive = fnMonitor.isActiveTap
    }

    private func startPermissionPolling() {
        permissionPollTimer?.invalidate()
        permissionPollTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.permissions.refresh()
                if self.permissions.accessibilityGranted && !self.fnMonitor.isActiveTap {
                    if self.fnMonitor.isRunning {
                        self.fnMonitor.stop()
                    }
                    self.startEventTapIfPossible()
                } else if !self.fnMonitor.isRunning {
                    self.startEventTapIfPossible()
                }
            }
        }
    }

    // MARK: - Models

    func loadSelectedModel() async {
        guard !isModelLoading else { return }
        isModelLoading = true
        lastError = nil

        let packID = settings.selectedPackID
        let wantPara = settings.enableParagraphing
        let wantLID = settings.autoDetectLanguage

        do {
            let needsDownload = !modelManager.isPackInstalled(packID)
                || !modelManager.isAuxInstalled(ModelCatalog.sileroVAD)
                || (wantPara && !modelManager.isAuxInstalled(ModelCatalog.tinyPar))
                || (wantLID && !modelManager.isAuxInstalled(ModelCatalog.tinyLID))

            let files = try await modelManager.ensurePackReady(
                packID: packID,
                includeParagraphModel: wantPara,
                includeLIDModel: wantLID
            ) { [weak self] progress in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.activeDownload = progress
                    if needsDownload && self.capturePhase == .idle {
                        self.overlayStatus = .downloading(
                            label: progress.label,
                            fraction: progress.fractionCompleted
                        )
                    }
                }
            }

            activeDownload = nil
            if case .downloading = overlayStatus {
                overlayStatus = .hidden
            }

            let langs = try await asrEngine.loadModels(
                packID: packID,
                asrURL: files.asr,
                vadURL: files.vad,
                paraURL: files.para,
                lidURL: files.lid
            )

            loadedLanguages = langs
            if !langs.contains(where: { $0.caseInsensitiveCompare(settings.selectedLanguage) == .orderedSame }),
               let first = langs.first {
                settings.selectedLanguage = first
            }

            isModelReady = true
            refreshInstalledPacks()
        } catch {
            activeDownload = nil
            isModelReady = false
            lastError = error.localizedDescription
            showToast(error.localizedDescription, isError: true, duration: 3.5)
        }

        isModelLoading = false
    }

    func switchPack(to packID: String, preferredLanguage: String? = nil) async {
        guard capturePhase == .idle else { return }
        settings.selectedPackID = packID
        if let preferredLanguage {
            settings.selectedLanguage = preferredLanguage
        } else if let pack = ModelCatalog.pack(id: packID), let first = pack.languages.first {
            settings.selectedLanguage = first.code
        }
        await loadSelectedModel()
    }

    func downloadPackInBackground(_ pack: ModelPack) async {
        guard !downloadingPackIDs.contains(pack.id) else { return }
        downloadingPackIDs.insert(pack.id)
        defer {
            downloadingPackIDs.remove(pack.id)
            refreshInstalledPacks()
        }

        do {
            _ = try await modelManager.downloadPack(pack) { [weak self] progress in
                Task { @MainActor [weak self] in
                    self?.activeDownload = progress
                }
            }
            activeDownload = nil
            showToast("Downloaded \(pack.displayName)", isError: false, duration: 2.0)
        } catch {
            activeDownload = nil
            lastError = error.localizedDescription
            showToast(error.localizedDescription, isError: true, duration: 3.5)
        }
    }

    func deletePack(_ packID: String) {
        guard packID != settings.selectedPackID else { return }
        try? modelManager.deletePack(packID)
        refreshInstalledPacks()
    }

    func updateParagraphingSetting() async {
        guard isModelReady, capturePhase == .idle else { return }
        if settings.enableParagraphing {
            if !modelManager.isAuxInstalled(ModelCatalog.tinyPar) {
                await loadSelectedModel()
            } else {
                await asrEngine.setParagraphModel(url: modelManager.localURL(for: ModelCatalog.tinyPar))
            }
        } else {
            await asrEngine.setParagraphModel(url: nil)
        }
    }

    func updateAutoDetectSetting() async {
        guard capturePhase == .idle else { return }
        if settings.autoDetectLanguage && !modelManager.isAuxInstalled(ModelCatalog.tinyLID) {
            await loadSelectedModel()
        }
    }

    // MARK: - Manual controls

    func toggleManualDictation() {
        switch capturePhase {
        case .idle:
            beginStreamingRecording(mode: .handsFree, flushPreCapture: false)
        case .streaming:
            if fnMonitor.isRunning {
                fnMonitor.forceFinish()
            } else {
                finishActiveRecording(mode: .handsFree)
            }
        default:
            break
        }
    }

    func finishFromUI() {
        if isPreviewingOverlay {
            endOverlayPreview()
            return
        }
        if case .streaming(let mode) = capturePhase {
            if fnMonitor.isRunning {
                fnMonitor.forceFinish()
                if case .streaming = capturePhase {
                    finishActiveRecording(mode: mode)
                }
            } else {
                finishActiveRecording(mode: mode)
            }
        }
    }

    func cancelFromUI() {
        if isPreviewingOverlay {
            endOverlayPreview()
            return
        }
        if fnMonitor.isRunning {
            fnMonitor.forceCancel()
        }
        cancelCapture(playSound: true)
    }

    // MARK: - Capture

    private func wireCallbacks() {
        fnMonitor.onAction = { [weak self] action in
            Task { @MainActor [weak self] in
                self?.handleShortcutAction(action)
            }
        }

        audioRecorder.onLevel = { [weak self] level in
            Task { @MainActor [weak self] in
                self?.pushWaveformLevel(level)
            }
        }

        audioRecorder.onSamples = { [weak self] samples in
            Task { @MainActor [weak self] in
                self?.handleAudioSamples(samples)
            }
        }
    }

    private func handleShortcutAction(_ action: FnShortcutAction) {
        switch action {
        case .none:
            break

        case .beginPreCapture:
            startPreCapture()

        case .confirmHoldRecording:
            beginStreamingRecording(mode: .hold, flushPreCapture: true)

        case .pauseForPossibleDoubleTap:
            preCaptureBuffer.removeAll(keepingCapacity: true)
            preCaptureSampleCount = 0

        case .startLockedRecording:
            beginStreamingRecording(mode: .handsFree, flushPreCapture: false)

        case .finishRecording(let mode):
            finishActiveRecording(mode: mode)

        case .cancelCapture:
            let wasVisible: Bool
            if case .streaming = capturePhase {
                wasVisible = true
            } else {
                wasVisible = false
            }
            cancelCapture(playSound: wasVisible)
        }
    }

    private func startPreCapture() {
        guard capturePhase == .idle else { return }
        guard permissions.microphoneGranted else {
            Task {
                let granted = await permissions.requestMicrophone()
                if !granted {
                    showToast("Microphone permission required", isError: true, duration: 3.0)
                }
            }
            return
        }
        guard isModelReady else {
            if !isModelLoading {
                Task { await loadSelectedModel() }
            }
            showToast("Loading TinyASR model…", isError: false, duration: 1.8)
            return
        }

        preCaptureBuffer.removeAll(keepingCapacity: true)
        preCaptureSampleCount = 0
        capturePhase = .preCapturing

        do {
            try audioRecorder.start(preferredDeviceUID: settings.preferredInputDeviceUID)
        } catch {
            capturePhase = .idle
            showToast(error.localizedDescription, isError: true, duration: 3.0)
        }
    }

    private func beginStreamingRecording(mode: DictationTriggerMode, flushPreCapture: Bool) {
        guard permissions.microphoneGranted else {
            showToast("Microphone permission required", isError: true, duration: 3.0)
            return
        }
        guard isModelReady else {
            showToast("TinyASR model is still loading…", isError: false, duration: 1.8)
            return
        }

        let bufferedChunks = flushPreCapture ? preCaptureBuffer : []
        preCaptureBuffer.removeAll(keepingCapacity: false)
        preCaptureSampleCount = 0

        if capturePhase == .idle {
            do {
                try audioRecorder.start(preferredDeviceUID: settings.preferredInputDeviceUID)
            } catch {
                showToast(error.localizedDescription, isError: true, duration: 3.0)
                return
            }
        }

        toastHideTask?.cancel()
        previewTask?.cancel()
        sessionGeneration &+= 1
        let gen = sessionGeneration

        capturePhase = .streaming(mode)
        liveTranscript = ""
        waveformLevels = Array(repeating: 0.12, count: 16)
        recordingDuration = 0
        sessionStartDate = Date()
        overlayStatus = .recording(mode: mode)
        startDurationTimer()

        switch mode {
        case .hold:
            soundFeedback.playStartHold(enabled: settings.soundFeedback)
        case .handsFree, .manual:
            soundFeedback.playStartHandsFree(enabled: settings.soundFeedback)
        }

        let language = settings.selectedLanguage
        let beam = settings.beamWidth
        let vocab = settings.customVocabulary
        let bufferLID = settings.autoDetectLanguage && loadedLanguages.count > 1

        Task {
            do {
                try await asrEngine.startSession(
                    language: language,
                    beam: beam,
                    contextVocabulary: vocab,
                    bufferForAutoLID: bufferLID
                )
                guard self.sessionGeneration == gen else { return }
                for chunk in bufferedChunks {
                    self.pushSamplesToEngine(chunk, generation: gen)
                }
            } catch {
                guard self.sessionGeneration == gen else { return }
                self.cancelCapture(playSound: true)
                self.showToast(error.localizedDescription, isError: true, duration: 3.0)
            }
        }
    }

    private func handleAudioSamples(_ samples: [Float]) {
        switch capturePhase {
        case .preCapturing:
            if preCaptureSampleCount < 19_200 {
                preCaptureBuffer.append(samples)
                preCaptureSampleCount += samples.count
            }
        case .streaming:
            pushSamplesToEngine(samples, generation: sessionGeneration)
        case .idle, .finishing:
            break
        }
    }

    private func pushSamplesToEngine(_ samples: [Float], generation: UInt64) {
        asrEngine.pushAudio(samples) { [weak self] snapshot in
            Task { @MainActor [weak self] in
                guard let self, self.sessionGeneration == generation else { return }
                if case .streaming = self.capturePhase {
                    self.liveTranscript = snapshot.fullText
                }
            }
        }
    }

    private func finishActiveRecording(mode: DictationTriggerMode) {
        switch capturePhase {
        case .preCapturing:
            let buffered = preCaptureBuffer
            preCaptureBuffer.removeAll(keepingCapacity: false)
            preCaptureSampleCount = 0
            audioRecorder.stop()
            let totalSamples = buffered.reduce(0) { $0 + $1.count }
            guard totalSamples >= 4_000 else {
                capturePhase = .idle
                overlayStatus = .hidden
                return
            }
            capturePhase = .finishing
            overlayStatus = .transcribing
            let combined = buffered.flatMap { $0 }
            let language = settings.selectedLanguage
            let beam = settings.beamWidth
            let vocab = settings.customVocabulary
            let stripEllipsis = settings.stripTrailingEllipsis
            Task {
                let text = (try? await asrEngine.transcribeBuffer(
                    combined,
                    language: language,
                    beam: beam,
                    contextVocabulary: vocab,
                    stripTrailingEllipsis: stripEllipsis
                )) ?? ""
                self.completeTranscription(
                    FinalTranscriptionResult(
                        text: text,
                        language: language,
                        detectedProbability: nil,
                        audioDurationSeconds: Double(totalSamples) / TinyASREngine.sampleRate
                    ),
                    mode: mode
                )
            }

        case .streaming:
            stopDurationTimer()
            audioRecorder.stop()
            capturePhase = .finishing
            overlayStatus = .transcribing
            soundFeedback.playFinish(enabled: settings.soundFeedback)

            let stripEllipsis = settings.stripTrailingEllipsis
            let autoLID = settings.autoDetectLanguage && loadedLanguages.count > 1

            Task {
                let result = await asrEngine.finishSession(
                    stripTrailingEllipsis: stripEllipsis,
                    autoDetectWithinPack: autoLID
                )
                self.completeTranscription(result, mode: mode)
            }

        case .idle, .finishing:
            break
        }
    }

    private func completeTranscription(_ result: FinalTranscriptionResult, mode: DictationTriggerMode) {
        capturePhase = .idle
        liveTranscript = ""

        let text = result.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            overlayStatus = .hidden
            return
        }

        let record = TranscriptionRecord(
            text: text,
            language: result.language,
            durationSeconds: result.audioDurationSeconds,
            mode: mode
        )
        history.add(record)

        let outcome = textInserter.insert(
            text,
            autoPaste: settings.autoPaste,
            restoreClipboard: settings.restoreClipboard
        )

        switch outcome {
        case .pasted:
            overlayStatus = .hidden
        case .copiedOnly:
            showToast("Copied to clipboard", isError: false, duration: 1.6)
        case .empty:
            overlayStatus = .hidden
        }
    }

    private func cancelCapture(playSound: Bool) {
        sessionGeneration &+= 1
        stopDurationTimer()
        audioRecorder.stop()
        asrEngine.cancelSession()
        preCaptureBuffer.removeAll(keepingCapacity: false)
        preCaptureSampleCount = 0
        capturePhase = .idle
        liveTranscript = ""
        recordingDuration = 0
        overlayStatus = .hidden
        if playSound {
            soundFeedback.playCancel(enabled: settings.soundFeedback)
        }
    }

    // MARK: - Overlay

    func selectOverlayStyle(_ style: OverlayStyle) {
        guard settings.overlayStyle != style else { return }
        settings.overlayStyle = style
        previewOverlay()
    }

    func previewOverlay(duration: TimeInterval = 2.5) {
        guard capturePhase == .idle else { return }
        if case .downloading = overlayStatus { return }

        toastHideTask?.cancel()
        previewTask?.cancel()
        liveTranscript = ""
        recordingDuration = 0
        overlayStatus = .recording(mode: .handsFree)

        previewTask = Task {
            let words = "This is how your words appear while you speak. Older lines glide up as new ones arrive."
                .split(separator: " ")
            let start = Date()
            while true {
                try? await Task.sleep(for: .milliseconds(60))
                guard !Task.isCancelled, isPreviewingOverlay else { return }
                let elapsed = Date().timeIntervalSince(start)
                guard elapsed < duration else { break }
                recordingDuration = elapsed
                appendWaveformLevel(Float.random(in: 0.15...0.95))
                let spoken = Int(Double(words.count) * elapsed / (duration * 0.8))
                liveTranscript = words.prefix(spoken).joined(separator: " ")
            }
            endOverlayPreview()
        }
    }

    private var isPreviewingOverlay: Bool {
        guard capturePhase == .idle, case .recording = overlayStatus else { return false }
        return true
    }

    private func endOverlayPreview() {
        previewTask?.cancel()
        liveTranscript = ""
        recordingDuration = 0
        overlayStatus = .hidden
    }

    // MARK: - Helpers

    private func pushWaveformLevel(_ level: Float) {
        guard case .streaming = capturePhase else { return }
        appendWaveformLevel(level)
    }

    private func appendWaveformLevel(_ level: Float) {
        var next = waveformLevels
        if !next.isEmpty {
            next.removeFirst()
        }
        let prev = next.last ?? 0.1
        let smoothed = max(0.08, min(1.0, prev * 0.25 + level * 0.75))
        next.append(smoothed)
        waveformLevels = next
    }

    private func startDurationTimer() {
        stopDurationTimer()
        durationTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, let start = self.sessionStartDate else { return }
                self.recordingDuration = Date().timeIntervalSince(start)
            }
        }
    }

    private func stopDurationTimer() {
        durationTimer?.invalidate()
        durationTimer = nil
        sessionStartDate = nil
    }

    func showToast(_ message: String, isError: Bool, duration: TimeInterval) {
        toastHideTask?.cancel()
        overlayStatus = .toast(message: message, isError: isError)
        toastHideTask = Task {
            try? await Task.sleep(for: .seconds(duration))
            guard !Task.isCancelled else { return }
            if case .toast = self.overlayStatus {
                self.overlayStatus = .hidden
            }
        }
    }
}
