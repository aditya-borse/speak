import CTinyASR
import Foundation

public struct ASRWord: Decodable, Equatable, Sendable {
    public let text: String
    public let start: Double
    public let end: Double
    public let join: Bool?

    public init(text: String, start: Double = 0, end: Double = 0, join: Bool? = nil) {
        self.text = text
        self.start = start
        self.end = end
        self.join = join
    }
}

public struct ASREvent: Decodable, Sendable {
    public let type: String
    public let words: [ASRWord]?
    public let open: [ASRWord]?
    public let tail: [ASRWord]?
    public let at: Double?
    public let p: Double?
}

public struct LiveTranscriptSnapshot: Sendable {
    public let committedText: String
    public let previewText: String
    public let fullText: String

    public init(committedText: String, previewText: String, fullText: String) {
        self.committedText = committedText
        self.previewText = previewText
        self.fullText = fullText
    }
}

public struct FinalTranscriptionResult: Sendable {
    public let text: String
    public let language: String
    public let detectedProbability: Float?
    public let audioDurationSeconds: Double

    public init(text: String, language: String, detectedProbability: Float?, audioDurationSeconds: Double) {
        self.text = text
        self.language = language
        self.detectedProbability = detectedProbability
        self.audioDurationSeconds = audioDurationSeconds
    }
}

public enum WordFormatter {
    public static func format(_ words: [ASRWord], stripTrailingEllipsis: Bool = false) -> String {
        var out = ""
        out.reserveCapacity(words.count * 6)
        for word in words {
            let text = word.text
            if text.isEmpty { continue }
            let shouldJoin = (word.join == true)
                || out.isEmpty
                || out.hasSuffix("\n")
                || text.hasPrefix("\n")
            if !shouldJoin {
                out.append(" ")
            }
            out.append(text)
        }
        var trimmed = out.trimmingCharacters(in: .whitespacesAndNewlines)
        if stripTrailingEllipsis {
            if trimmed.hasSuffix("...") {
                trimmed = String(trimmed.dropLast(3)).trimmingCharacters(in: .whitespaces)
            } else if trimmed.hasSuffix("…") {
                trimmed = String(trimmed.dropLast()).trimmingCharacters(in: .whitespaces)
            }
        }
        return trimmed
    }
}

public enum TinyASRError: Error, LocalizedError {
    case loadFailed(String)
    case modelNotLoaded
    case sessionCreationFailed(String)
    case transcriptionCreationFailed(String)

    public var errorDescription: String? {
        switch self {
        case .loadFailed(let msg):
            return "Failed to load TinyASR model: \(msg)"
        case .modelNotLoaded:
            return "TinyASR model is not loaded yet."
        case .sessionCreationFailed(let msg):
            return "Failed to start TinyASR session: \(msg)"
        case .transcriptionCreationFailed(let msg):
            return "Failed to start TinyASR transcription: \(msg)"
        }
    }
}

public final class TinyASREngine: @unchecked Sendable {
    public static let sampleRate: Double = 16_000

    private let queue = DispatchQueue(label: "com.speak.tinyasr.engine", qos: .userInitiated)
    private let decoder = JSONDecoder()

    private var modelsPtr: OpaquePointer?
    private var lidPtr: OpaquePointer?
    private var activeSession: OpaquePointer?

    private var loadedPackID: String?
    private var loadedLanguages: [String] = []
    private var sessionLanguage: String = "en"
    private var sessionBeam: UInt32 = 4
    private var sessionContextVocabulary: String = ""

    private var committedWords: [ASRWord] = []
    private var partialOpen: [ASRWord] = []
    private var partialTail: [ASRWord] = []
    private var recordedSamples: [Float] = []
    private var totalPushedSamples: Int = 0
    private var shouldBufferForLID: Bool = false

    public init() {}

    deinit {
        queue.sync {
            if let s = activeSession {
                tinyasr_session_free(s)
                activeSession = nil
            }
            if let m = modelsPtr {
                tinyasr_free(m)
                modelsPtr = nil
            }
            if let l = lidPtr {
                tinylid_free(l)
                lidPtr = nil
            }
        }
    }

    public static var libraryVersion: UInt32 {
        tinyasr_version()
    }

    public static var performanceCoreCount: UInt32 {
        tinyasr_macos_perf_cores()
    }

    public func loadModels(
        packID: String,
        asrURL: URL,
        vadURL: URL,
        paraURL: URL?,
        lidURL: URL?
    ) async throws -> [String] {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                do {
                    let langs = try self.loadModelsOnQueue(
                        packID: packID,
                        asrURL: asrURL,
                        vadURL: vadURL,
                        paraURL: paraURL,
                        lidURL: lidURL
                    )
                    continuation.resume(returning: langs)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func loadModelsOnQueue(
        packID: String,
        asrURL: URL,
        vadURL: URL,
        paraURL: URL?,
        lidURL: URL?
    ) throws -> [String] {
        if let s = activeSession {
            tinyasr_session_free(s)
            activeSession = nil
        }
        if let m = modelsPtr {
            tinyasr_free(m)
            modelsPtr = nil
        }

        var errBuf = [CChar](repeating: 0, count: 512)
        let loaded = asrURL.path.withCString { asrC in
            vadURL.path.withCString { vadC in
                tinyasr_load_file(asrC, vadC, &errBuf, errBuf.count)
            }
        }
        guard let models = loaded else {
            let reason = String(cString: errBuf)
            throw TinyASRError.loadFailed(reason.isEmpty ? "unknown error" : reason)
        }

        let cores = tinyasr_macos_perf_cores()
        tinyasr_enable_gcd_parallel(models, cores)

        if let paraURL {
            var paraErr = [CChar](repeating: 0, count: 512)
            _ = paraURL.path.withCString { paraC in
                tinyasr_set_para_file(models, paraC, &paraErr, paraErr.count)
            }
        }

        var langs: [String] = []
        let count = tinyasr_lang_count(models)
        for i in 0..<count {
            if let ptr = tinyasr_lang(models, i) {
                langs.append(String(cString: ptr))
            }
        }

        modelsPtr = models
        loadedPackID = packID
        loadedLanguages = langs

        if let lidURL, lidPtr == nil {
            if let lidData = try? Data(contentsOf: lidURL),
               let vadData = try? Data(contentsOf: vadURL) {
                let lid = lidData.withUnsafeBytes { raw -> OpaquePointer? in
                    guard let base = raw.bindMemory(to: UInt8.self).baseAddress else { return nil }
                    return tinylid_load(base, lidData.count)
                }
                if let lid {
                    _ = vadData.withUnsafeBytes { raw -> Int32 in
                        guard let base = raw.bindMemory(to: UInt8.self).baseAddress else { return -1 }
                        return tinylid_set_vad(lid, base, vadData.count)
                    }
                    tinylid_enable_gcd_parallel(lid, cores)
                    lidPtr = lid
                }
            }
        }

        return langs
    }

    public func setParagraphModel(url: URL?) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            queue.async {
                defer { continuation.resume() }
                guard let models = self.modelsPtr, self.activeSession == nil else { return }
                var errBuf = [CChar](repeating: 0, count: 256)
                if let url {
                    _ = url.path.withCString { cPath in
                        tinyasr_set_para_file(models, cPath, &errBuf, errBuf.count)
                    }
                } else {
                    _ = tinyasr_set_para_file(models, nil, &errBuf, errBuf.count)
                }
            }
        }
    }

    public func availableLanguages() async -> [String] {
        await withCheckedContinuation { continuation in
            queue.async {
                continuation.resume(returning: self.loadedLanguages)
            }
        }
    }

    public func startSession(
        language: String,
        beam: Int = 4,
        contextVocabulary: String = "",
        bufferForAutoLID: Bool = false
    ) async throws {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                do {
                    try self.startSessionOnQueue(
                        language: language,
                        beam: beam,
                        contextVocabulary: contextVocabulary,
                        bufferForAutoLID: bufferForAutoLID
                    )
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func startSessionOnQueue(
        language: String,
        beam: Int,
        contextVocabulary: String,
        bufferForAutoLID: Bool
    ) throws {
        guard let models = modelsPtr else {
            throw TinyASRError.modelNotLoaded
        }
        if let existing = activeSession {
            tinyasr_session_free(existing)
            activeSession = nil
        }

        committedWords.removeAll(keepingCapacity: true)
        partialOpen.removeAll(keepingCapacity: true)
        partialTail.removeAll(keepingCapacity: true)
        recordedSamples.removeAll(keepingCapacity: true)
        totalPushedSamples = 0
        shouldBufferForLID = bufferForAutoLID

        let resolvedLang = resolveLanguageOnQueue(requested: language)
        let clampedBeam = UInt32(max(1, min(8, beam)))
        var errBuf = [CChar](repeating: 0, count: 512)

        let session = resolvedLang.withCString { langC in
            tinyasr_session_new(
                models,
                langC,
                tinyasr_monotonic_clock,
                clampedBeam,
                0,
                &errBuf,
                errBuf.count
            )
        }
        guard let session else {
            let reason = String(cString: errBuf)
            throw TinyASRError.sessionCreationFailed(reason.isEmpty ? "unknown error" : reason)
        }

        let trimmedVocab = contextVocabulary.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedVocab.isEmpty {
            trimmedVocab.withCString { vocabC in
                tinyasr_session_set_context(session, vocabC, nil, nil, 0)
            }
        }

        activeSession = session
        sessionLanguage = resolvedLang
        sessionBeam = clampedBeam
        sessionContextVocabulary = trimmedVocab
    }

    public func pushAudio(
        _ samples: [Float],
        onUpdate: @escaping @Sendable (LiveTranscriptSnapshot) -> Void
    ) {
        guard !samples.isEmpty else { return }
        queue.async {
            guard let session = self.activeSession else { return }
            self.totalPushedSamples += samples.count
            if self.shouldBufferForLID {
                let cap = Int(Self.sampleRate * 60)
                if self.recordedSamples.count < cap {
                    let remaining = cap - self.recordedSamples.count
                    self.recordedSamples.append(contentsOf: samples.prefix(remaining))
                }
            }

            let jsonPtr = samples.withUnsafeBufferPointer { buf -> UnsafePointer<CChar>? in
                guard let base = buf.baseAddress else { return nil }
                return tinyasr_session_push(session, base, buf.count)
            }
            guard let jsonPtr else { return }
            let changed = self.applyEventsJSON(Data(String(cString: jsonPtr).utf8))
            if changed {
                let snap = self.currentSnapshotOnQueue()
                onUpdate(snap)
            }
        }
    }

    public func finishSession(
        stripTrailingEllipsis: Bool = false,
        autoDetectWithinPack: Bool = false
    ) async -> FinalTranscriptionResult {
        await withCheckedContinuation { continuation in
            queue.async {
                let result = self.finishSessionOnQueue(
                    stripTrailingEllipsis: stripTrailingEllipsis,
                    autoDetectWithinPack: autoDetectWithinPack
                )
                continuation.resume(returning: result)
            }
        }
    }

    private func finishSessionOnQueue(
        stripTrailingEllipsis: Bool,
        autoDetectWithinPack: Bool
    ) -> FinalTranscriptionResult {
        let totalSamples = totalPushedSamples
        let duration = Double(totalSamples) / Self.sampleRate
        defer {
            committedWords.removeAll(keepingCapacity: false)
            partialOpen.removeAll(keepingCapacity: false)
            partialTail.removeAll(keepingCapacity: false)
            recordedSamples.removeAll(keepingCapacity: false)
            totalPushedSamples = 0
        }

        guard let session = activeSession else {
            return FinalTranscriptionResult(
                text: "",
                language: sessionLanguage,
                detectedProbability: nil,
                audioDurationSeconds: duration
            )
        }

        if let jsonPtr = tinyasr_session_finish(session) {
            _ = applyEventsJSON(Data(String(cString: jsonPtr).utf8))
        }
        tinyasr_session_free(session)
        activeSession = nil

        var finalLang = sessionLanguage
        var detectedProb: Float? = nil
        var finalText = WordFormatter.format(committedWords, stripTrailingEllipsis: stripTrailingEllipsis)

        if autoDetectWithinPack,
           let lid = lidPtr,
           loadedLanguages.count > 1,
           recordedSamples.count == totalSamples,
           recordedSamples.count >= Int(Self.sampleRate * 0.4) {
            let candidates = loadedLanguages.joined(separator: ",")
            var langOut = [CChar](repeating: 0, count: 64)
            var prob: Float = 0
            let rc = recordedSamples.withUnsafeBufferPointer { buf -> Int32 in
                guard let base = buf.baseAddress else { return -1 }
                return candidates.withCString { candC in
                    tinylid_detect(lid, base, buf.count, candC, &langOut, langOut.count, &prob)
                }
            }
            if rc == 1 {
                let detected = String(cString: langOut)
                detectedProb = prob
                if !detected.isEmpty,
                   detected.caseInsensitiveCompare(sessionLanguage) != .orderedSame,
                   prob >= 0.55 {
                    if let redecoded = try? transcribeBufferOnQueue(
                        recordedSamples,
                        language: detected,
                        beam: Int(sessionBeam),
                        contextVocabulary: sessionContextVocabulary,
                        stripTrailingEllipsis: stripTrailingEllipsis
                    ), !redecoded.isEmpty {
                        finalLang = detected
                        finalText = redecoded
                    }
                }
            }
        }

        return FinalTranscriptionResult(
            text: finalText,
            language: finalLang,
            detectedProbability: detectedProb,
            audioDurationSeconds: duration
        )
    }

    public func cancelSession() {
        queue.async {
            if let session = self.activeSession {
                tinyasr_session_free(session)
                self.activeSession = nil
            }
            self.committedWords.removeAll(keepingCapacity: false)
            self.partialOpen.removeAll(keepingCapacity: false)
            self.partialTail.removeAll(keepingCapacity: false)
            self.recordedSamples.removeAll(keepingCapacity: false)
            self.totalPushedSamples = 0
        }
    }

    public func transcribeBuffer(
        _ samples: [Float],
        language: String,
        beam: Int = 4,
        contextVocabulary: String = "",
        stripTrailingEllipsis: Bool = false
    ) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                do {
                    let text = try self.transcribeBufferOnQueue(
                        samples,
                        language: language,
                        beam: beam,
                        contextVocabulary: contextVocabulary,
                        stripTrailingEllipsis: stripTrailingEllipsis
                    )
                    continuation.resume(returning: text)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func transcribeBufferOnQueue(
        _ samples: [Float],
        language: String,
        beam: Int,
        contextVocabulary: String,
        stripTrailingEllipsis: Bool
    ) throws -> String {
        guard let models = modelsPtr else {
            throw TinyASRError.modelNotLoaded
        }
        let resolvedLang = resolveLanguageOnQueue(requested: language)
        var errBuf = [CChar](repeating: 0, count: 512)
        let file = resolvedLang.withCString { langC in
            tinyasr_file_new(models, langC, UInt32(max(1, min(8, beam))), &errBuf, errBuf.count)
        }
        guard let file else {
            let reason = String(cString: errBuf)
            throw TinyASRError.transcriptionCreationFailed(reason.isEmpty ? "unknown error" : reason)
        }
        defer { tinyasr_file_free(file) }

        let trimmedVocab = contextVocabulary.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedVocab.isEmpty {
            trimmedVocab.withCString { vocabC in
                tinyasr_file_set_context(file, vocabC, nil, nil, 0)
            }
        }

        var allWords: [ASRWord] = []
        let chunkSize = 16_000 * 4
        var offset = 0
        while offset < samples.count {
            let end = min(offset + chunkSize, samples.count)
            samples[offset..<end].withUnsafeBufferPointer { buf in
                if let base = buf.baseAddress {
                    tinyasr_file_push(file, base, buf.count)
                }
            }
            while let nextPtr = tinyasr_file_next(file) {
                let data = Data(String(cString: nextPtr).utf8)
                if let piece = try? decoder.decode([ASRWord].self, from: data) {
                    allWords.append(contentsOf: piece)
                }
            }
            offset = end
        }
        tinyasr_file_finish(file)
        while let nextPtr = tinyasr_file_next(file) {
            let data = Data(String(cString: nextPtr).utf8)
            if let piece = try? decoder.decode([ASRWord].self, from: data) {
                allWords.append(contentsOf: piece)
            }
        }

        return WordFormatter.format(allWords, stripTrailingEllipsis: stripTrailingEllipsis)
    }

    private func resolveLanguageOnQueue(requested: String) -> String {
        let trimmed = requested.trimmingCharacters(in: .whitespacesAndNewlines)
        if let match = loadedLanguages.first(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            return match
        }
        if let baseMatch = loadedLanguages.first(where: {
            $0.split(whereSeparator: { $0 == "-" || $0 == "_" }).first
                .map { String($0).caseInsensitiveCompare(trimmed) == .orderedSame } ?? false
        }) {
            return baseMatch
        }
        return loadedLanguages.first ?? trimmed
    }

    private func applyEventsJSON(_ data: Data) -> Bool {
        guard let events = try? decoder.decode([ASREvent].self, from: data), !events.isEmpty else {
            return false
        }
        var changed = false
        for event in events {
            switch event.type {
            case "commit":
                if let words = event.words, !words.isEmpty {
                    committedWords.append(contentsOf: words)
                    partialOpen.removeAll(keepingCapacity: true)
                    partialTail.removeAll(keepingCapacity: true)
                    changed = true
                }
            case "replace":
                if let words = event.words {
                    committedWords = words
                    partialOpen.removeAll(keepingCapacity: true)
                    partialTail.removeAll(keepingCapacity: true)
                    changed = true
                }
            case "partial":
                partialOpen = event.open ?? []
                partialTail = event.tail ?? []
                changed = true
            default:
                break
            }
        }
        return changed
    }

    private func currentSnapshotOnQueue() -> LiveTranscriptSnapshot {
        let committed = WordFormatter.format(committedWords)
        let previewWords = partialOpen + partialTail
        let preview = WordFormatter.format(previewWords)
        let full = WordFormatter.format(committedWords + previewWords)
        return LiveTranscriptSnapshot(committedText: committed, previewText: preview, fullText: full)
    }
}
