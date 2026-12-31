import Foundation
import SpeakCore
import XCTest
import zlib

final class SpeakTests: XCTestCase {

    // MARK: - Shortcuts

    func testHoldFnPushToTalk() {
        var m = FnShortcutMachine(holdThreshold: 0.24, doubleTapWindow: 0.38)
        XCTAssertEqual(m.state, .idle)

        XCTAssertEqual(m.fnDown(at: 10.0, hasOtherModifiers: false), .beginPreCapture)
        XCTAssertFalse(m.isActivelyRecording)

        XCTAssertEqual(m.tickHoldThreshold(at: 10.10), .none)
        XCTAssertFalse(m.isActivelyRecording)

        XCTAssertEqual(m.tickHoldThreshold(at: 10.24), .confirmHoldRecording)
        XCTAssertTrue(m.isActivelyRecording)
        XCTAssertEqual(m.state, .holdRecording)

        XCTAssertEqual(m.fnUp(at: 12.50), .finishRecording(.hold))
        XCTAssertEqual(m.state, .idle)
        XCTAssertFalse(m.isActivelyRecording)
    }

    func testHoldFnReleasePastThresholdBeforeTimerJitter() {
        var m = FnShortcutMachine(holdThreshold: 0.24, doubleTapWindow: 0.38)
        XCTAssertEqual(m.fnDown(at: 1.0, hasOtherModifiers: false), .beginPreCapture)
        // The hold timer has not fired yet.
        XCTAssertEqual(m.fnUp(at: 1.30), .finishRecording(.hold))
        XCTAssertEqual(m.state, .idle)
    }

    func testDoubleTapFnHandsFreeModeAndSingleTapStop() {
        var m = FnShortcutMachine(holdThreshold: 0.24, doubleTapWindow: 0.38)

        XCTAssertEqual(m.fnDown(at: 5.00, hasOtherModifiers: false), .beginPreCapture)
        XCTAssertEqual(m.fnUp(at: 5.08), .pauseForPossibleDoubleTap)
        XCTAssertEqual(m.state, .awaitingSecondTap(firstUpAt: 5.08))

        XCTAssertEqual(m.fnDown(at: 5.20, hasOtherModifiers: false), .startLockedRecording)
        XCTAssertTrue(m.isActivelyRecording)

        XCTAssertEqual(m.fnUp(at: 5.28), .none)
        XCTAssertTrue(m.isActivelyRecording)
        XCTAssertEqual(m.state, .lockedRecording(waitingInitialRelease: false))

        XCTAssertEqual(m.fnDown(at: 25.00, hasOtherModifiers: false), .finishRecording(.handsFree))
        XCTAssertFalse(m.isActivelyRecording)
        XCTAssertEqual(m.fnUp(at: 25.08), .none)
        XCTAssertEqual(m.state, .idle)
    }

    func testSingleAccidentalFnTapTimesOutCleanly() {
        var m = FnShortcutMachine(holdThreshold: 0.24, doubleTapWindow: 0.38)
        XCTAssertEqual(m.fnDown(at: 1.00, hasOtherModifiers: false), .beginPreCapture)
        XCTAssertEqual(m.fnUp(at: 1.07), .pauseForPossibleDoubleTap)
        XCTAssertEqual(m.tickDoubleTapTimeout(at: 1.25), .none)
        XCTAssertEqual(m.tickDoubleTapTimeout(at: 1.46), .cancelCapture)
        XCTAssertEqual(m.state, .idle)
    }

    func testFnChordWithOtherKeyNeverTriggersDictationOrDoubleTap() {
        var m = FnShortcutMachine(holdThreshold: 0.24, doubleTapWindow: 0.38)
        XCTAssertEqual(m.fnDown(at: 2.00, hasOtherModifiers: false), .beginPreCapture)
        let (action, suppress) = m.otherKeyPressed(isEscape: false)
        XCTAssertEqual(action, .cancelCapture)
        XCTAssertFalse(suppress)

        XCTAssertEqual(m.tickHoldThreshold(at: 2.30), .none)
        XCTAssertEqual(m.fnUp(at: 2.35), .none)
        XCTAssertEqual(m.state, .idle)
    }

    func testTypingAfterSingleFnTapCancelsDoubleTapWindow() {
        var m = FnShortcutMachine(holdThreshold: 0.24, doubleTapWindow: 0.38)
        XCTAssertEqual(m.fnDown(at: 3.00, hasOtherModifiers: false), .beginPreCapture)
        XCTAssertEqual(m.fnUp(at: 3.06), .pauseForPossibleDoubleTap)
        let (action, suppress) = m.otherKeyPressed(isEscape: false)
        XCTAssertEqual(action, .cancelCapture)
        XCTAssertFalse(suppress)
        XCTAssertEqual(m.state, .idle)
    }

    func testEscapeCancelsAndSuppressesInBothModes() {
        var m = FnShortcutMachine(holdThreshold: 0.24, doubleTapWindow: 0.38)

        _ = m.fnDown(at: 1.0, hasOtherModifiers: false)
        XCTAssertEqual(m.tickHoldThreshold(at: 1.3), .confirmHoldRecording)
        let (holdAct, holdSup) = m.otherKeyPressed(isEscape: true)
        XCTAssertEqual(holdAct, .cancelCapture)
        XCTAssertTrue(holdSup)
        XCTAssertEqual(m.fnUp(at: 1.5), .none)
        XCTAssertEqual(m.state, .idle)

        _ = m.fnDown(at: 2.0, hasOtherModifiers: false)
        _ = m.fnUp(at: 2.06)
        _ = m.fnDown(at: 2.15, hasOtherModifiers: false)
        _ = m.fnUp(at: 2.22)
        let (lockAct, lockSup) = m.otherKeyPressed(isEscape: true)
        XCTAssertEqual(lockAct, .cancelCapture)
        XCTAssertTrue(lockSup)
        XCTAssertEqual(m.state, .idle)
    }

    func testUIForceFinishAndForceCancel() {
        var m = FnShortcutMachine()
        _ = m.fnDown(at: 1.0, hasOtherModifiers: false)
        _ = m.fnUp(at: 1.05)
        _ = m.fnDown(at: 1.12, hasOtherModifiers: false)
        _ = m.fnUp(at: 1.18)

        XCTAssertEqual(m.forceFinish(), .finishRecording(.handsFree))
        XCTAssertEqual(m.state, .idle)

        _ = m.fnDown(at: 2.0, hasOtherModifiers: false)
        _ = m.fnUp(at: 2.05)
        _ = m.fnDown(at: 2.12, hasOtherModifiers: false)
        _ = m.fnUp(at: 2.18)

        XCTAssertEqual(m.forceCancel(), .cancelCapture)
        XCTAssertEqual(m.state, .idle)
    }

    // MARK: - Word formatting

    func testWordFormatterSpacingJoinAndParagraphs() {
        let english = [
            ASRWord(text: "Hello,"),
            ASRWord(text: "world!"),
            ASRWord(text: "\n\n", join: true),
            ASRWord(text: "Second"),
            ASRWord(text: "paragraph."),
        ]
        XCTAssertEqual(WordFormatter.format(english), "Hello, world!\n\nSecond paragraph.")

        let chinese = [
            ASRWord(text: "你"),
            ASRWord(text: "好", join: true),
            ASRWord(text: "世界。", join: true),
        ]
        XCTAssertEqual(WordFormatter.format(chinese), "你好世界。")

        let cutOff = [
            ASRWord(text: "Wait"),
            ASRWord(text: "a"),
            ASRWord(text: "second..."),
        ]
        XCTAssertEqual(WordFormatter.format(cutOff, stripTrailingEllipsis: false), "Wait a second...")
        XCTAssertEqual(WordFormatter.format(cutOff, stripTrailingEllipsis: true), "Wait a second")
    }

    // MARK: - Models

    func testModelCatalogIntegrity() {
        XCTAssertEqual(ModelCatalog.packs.count, 38)
        let ids = Set(ModelCatalog.packs.map(\.id))
        XCTAssertEqual(ids.count, ModelCatalog.packs.count)
        let defaultPack = ModelCatalog.pack(id: ModelCatalog.defaultPackID)
        XCTAssertNotNil(defaultPack)
        XCTAssertTrue(defaultPack?.languages.contains(where: { $0.code == "en" }) == true)
    }

    func testGzipDecompressorRoundTrip() throws {
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let payload = String(repeating: "TinyASR on Apple Silicon works locally! ", count: 2500)
        let rawURL = tmpDir.appendingPathComponent("input.txt")
        let gzURL = tmpDir.appendingPathComponent("input.txt.gz")
        let outURL = tmpDir.appendingPathComponent("output.txt")

        try Data(payload.utf8).write(to: rawURL)

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/gzip")
        proc.arguments = ["-c", rawURL.path]
        let outPipe = Pipe()
        proc.standardOutput = outPipe
        try proc.run()
        let gzData = outPipe.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()
        XCTAssertEqual(proc.terminationStatus, 0)
        try gzData.write(to: gzURL)

        try GzipDecompressor.decompressFile(from: gzURL, to: outURL)
        let decompressed = try String(contentsOf: outURL, encoding: .utf8)
        XCTAssertEqual(decompressed, payload)
    }

    // MARK: - Overlay

    func testNotchGeometryMeasuresPhysicalNotch() {
        let notch = NotchGeometry(
            screenFrame: CGRect(x: 0, y: 0, width: 1512, height: 982),
            visibleFrame: CGRect(x: 0, y: 70, width: 1512, height: 874),
            safeAreaTop: 32,
            auxiliaryLeftWidth: 663,
            auxiliaryRightWidth: 664
        )
        XCTAssertTrue(notch.hasPhysicalNotch)
        XCTAssertEqual(notch.closedWidth, 185)
        XCTAssertEqual(notch.closedHeight, 32)
    }

    func testNotchGeometryFallsBackWithoutUsableNotchMeasurements() {
        let screen = CGRect(x: 0, y: 0, width: 1920, height: 1080)

        let external = NotchGeometry(
            screenFrame: screen,
            visibleFrame: CGRect(x: 0, y: 0, width: 1920, height: 1056),
            safeAreaTop: 0,
            auxiliaryLeftWidth: nil,
            auxiliaryRightWidth: nil
        )
        XCTAssertFalse(external.hasPhysicalNotch)
        XCTAssertEqual(external.closedWidth, NotchGeometry.fallbackWidth)
        XCTAssertEqual(external.closedHeight, NotchGeometry.minimumVirtualHeight)

        let tallMenuBar = NotchGeometry(
            screenFrame: screen,
            visibleFrame: CGRect(x: 0, y: 0, width: 1920, height: 1043),
            safeAreaTop: 0,
            auxiliaryLeftWidth: nil,
            auxiliaryRightWidth: nil
        )
        XCTAssertEqual(tallMenuBar.closedHeight, 37)

        let nonsense = NotchGeometry(
            screenFrame: screen,
            visibleFrame: screen,
            safeAreaTop: 32,
            auxiliaryLeftWidth: 960,
            auxiliaryRightWidth: 960
        )
        XCTAssertEqual(nonsense.closedWidth, NotchGeometry.fallbackWidth)
    }

    func testNotchPanelIsFlushWithTopCenterOnOffsetScreen() {
        let screen = CGRect(x: -1920, y: 200, width: 1920, height: 1080)
        let frame = OverlayPlacement.notchPanelFrame(screenFrame: screen, canvas: CGSize(width: 420, height: 140))
        XCTAssertEqual(frame.maxY, screen.maxY)
        XCTAssertEqual(frame.midX, screen.midX)
        XCTAssertEqual(frame.size, CGSize(width: 420, height: 140))
    }

    func testPillSitsJustAboveDockRegardlessOfShadowInset() {
        let visible = CGRect(x: 100, y: 80, width: 1400, height: 800)
        for inset in [CGFloat(0), 22] {
            let frame = OverlayPlacement.pillPanelFrame(
                visibleFrame: visible,
                canvas: CGSize(width: 320, height: 180),
                bottomInset: inset
            )
            XCTAssertEqual(frame.minY + inset, visible.minY + OverlayPlacement.pillBottomGap)
            XCTAssertEqual(frame.midX, visible.midX)
        }
        XCTAssertEqual(OverlayPlacement.pillBottomGap, 6)
    }

    func testLiveTranscriptWindowKeepsShortTextAndTrimsLongText() {
        let short = "Hello from Speak"
        XCTAssertEqual(LiveTranscriptWindow.tail(of: short), short)

        let words = (0..<200).map { "word\($0)" }
        let long = words.joined(separator: " ")
        let tail = LiveTranscriptWindow.tail(of: long, step: 100)
        XCTAssertLessThanOrEqual(tail.count, 200)
        XCTAssertTrue(long.hasSuffix(tail))
        XCTAssertTrue(words.contains(String(tail.prefix { $0 != " " })), "Tail must start on a whole word")
    }

    func testLiveTranscriptWindowStartStaysPutBetweenUpdates() {
        let base = String(repeating: "abcd ", count: 50)
        let before = LiveTranscriptWindow.tail(of: base, step: 100)
        let after = LiveTranscriptWindow.tail(of: base + "more words", step: 100)
        XCTAssertEqual(after, before + "more words")
    }

    // MARK: - Settings

    func testSettingsDefaultsForOverlayStyleAndClipboard() throws {
        try withTemporaryDefaults { defaults in
            let settings = SettingsStore(defaults: defaults)
            XCTAssertEqual(settings.overlayStyle, .dynamicNotch)
            XCTAssertTrue(settings.keepInClipboard)
            XCTAssertFalse(settings.restoreClipboard)
        }
    }

    func testSettingsPersistOverlayStyleAndClipboard() throws {
        try withTemporaryDefaults { defaults in
            let settings = SettingsStore(defaults: defaults)
            settings.overlayStyle = .bottomPill
            settings.keepInClipboard = false

            let reloaded = SettingsStore(defaults: defaults)
            XCTAssertEqual(reloaded.overlayStyle, .bottomPill)
            XCTAssertFalse(reloaded.keepInClipboard)
            XCTAssertTrue(reloaded.restoreClipboard)

            reloaded.restoreClipboard = false
            XCTAssertTrue(SettingsStore(defaults: defaults).keepInClipboard)
        }
    }

    func testUnknownStoredOverlayStyleFallsBackToNotch() throws {
        try withTemporaryDefaults { defaults in
            defaults.set("Retired Style", forKey: "speak.overlayStyle")
            XCTAssertEqual(SettingsStore(defaults: defaults).overlayStyle, .dynamicNotch)
        }
    }

    private func withTemporaryDefaults(_ body: (UserDefaults) throws -> Void) throws {
        let suite = "SpeakTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        try body(defaults)
    }

    // MARK: - TinyASR

    func testTinyASRNativeLibraryLinked() {
        XCTAssertEqual(TinyASREngine.libraryVersion, 10)
        XCTAssertGreaterThanOrEqual(TinyASREngine.performanceCoreCount, 1)
    }

    func testTinyASREndToEndEnglishSpeech() async throws {
        guard ProcessInfo.processInfo.environment["SPEAK_RUN_E2E"] == "1" else {
            throw XCTSkip("Set SPEAK_RUN_E2E=1 to download models and run the end-to-end test.")
        }

        let manager = ModelManager()
        let files = try await manager.ensurePackReady(
            packID: ModelCatalog.defaultPackID,
            includeParagraphModel: true,
            includeLIDModel: true
        ) { _ in }

        let engine = TinyASREngine()
        let langs = try await engine.loadModels(
            packID: ModelCatalog.defaultPackID,
            asrURL: files.asr,
            vadURL: files.vad,
            paraURL: files.para,
            lidURL: files.lid
        )
        XCTAssertTrue(langs.contains("en"), "Expected 'en' in loaded languages: \(langs)")

        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let aiffURL = tmpDir.appendingPathComponent("phrase.aiff")
        let wavURL = tmpDir.appendingPathComponent("phrase.wav")

        let say = Process()
        say.executableURL = URL(fileURLWithPath: "/usr/bin/say")
        say.arguments = ["-o", aiffURL.path, "Hello world, this is a local speech to text test on my Mac."]
        try say.run()
        say.waitUntilExit()
        XCTAssertEqual(say.terminationStatus, 0)

        let afconvert = Process()
        afconvert.executableURL = URL(fileURLWithPath: "/usr/bin/afconvert")
        afconvert.arguments = [
            "-f", "WAVE",
            "-d", "LEF32@16000",
            "-c", "1",
            aiffURL.path,
            wavURL.path,
        ]
        try afconvert.run()
        afconvert.waitUntilExit()
        XCTAssertEqual(afconvert.terminationStatus, 0)

        let samples = try loadFloat32Wav(url: wavURL)
        XCTAssertGreaterThan(samples.count, 16_000)

        try await engine.startSession(language: "en", beam: 4, contextVocabulary: "TinyASR", bufferForAutoLID: true)
        let chunk = 1600
        var offset = 0
        while offset < samples.count {
            let end = min(offset + chunk, samples.count)
            engine.pushAudio(Array(samples[offset..<end])) { _ in }
            offset = end
        }
        let result = await engine.finishSession(stripTrailingEllipsis: false, autoDetectWithinPack: true)
        let lower = result.text.lowercased()
        XCTAssertTrue(lower.contains("hello"), "Unexpected transcript: \(result.text)")
        XCTAssertTrue(lower.contains("speech"), "Unexpected transcript: \(result.text)")
        XCTAssertTrue(lower.contains("test"), "Unexpected transcript: \(result.text)")

        let batchText = try await engine.transcribeBuffer(samples, language: "en", beam: 4)
        XCTAssertTrue(batchText.lowercased().contains("local"), "Unexpected batch transcript: \(batchText)")
    }

    private func loadFloat32Wav(url: URL) throws -> [Float] {
        let data = try Data(contentsOf: url)
        var pos = 12
        while pos + 8 <= data.count {
            let id = String(decoding: data[pos..<(pos + 4)], as: UTF8.self)
            let size = Int(data.subdata(in: (pos + 4)..<(pos + 8)).withUnsafeBytes {
                $0.load(as: UInt32.self).littleEndian
            })
            pos += 8
            if id == "data" {
                let end = min(pos + size, data.count)
                let slice = data[pos..<end]
                let count = slice.count / MemoryLayout<Float>.size
                var out = [Float](repeating: 0, count: count)
                _ = out.withUnsafeMutableBytes { dst in
                    slice.copyBytes(to: dst)
                }
                return out
            }
            pos += size
        }
        XCTFail("WAV data chunk not found")
        return []
    }
}
