import AudioToolbox
import AVFoundation
import CoreAudio
import Foundation

public struct AudioInputDevice: Identifiable, Hashable, Sendable {
    public let deviceID: AudioDeviceID
    public let uid: String
    public let name: String
    public let isDefault: Bool

    public var id: String { uid }

    public init(deviceID: AudioDeviceID, uid: String, name: String, isDefault: Bool) {
        self.deviceID = deviceID
        self.uid = uid
        self.name = name
        self.isDefault = isDefault
    }
}

public enum AudioRecorderError: Error, LocalizedError {
    case invalidHardwareFormat
    case converterCreationFailed
    case startFailed(String)

    public var errorDescription: String? {
        switch self {
        case .invalidHardwareFormat:
            return "No active microphone input format is available."
        case .converterCreationFailed:
            return "Could not initialize 16 kHz audio resampler."
        case .startFailed(let msg):
            return "Could not start microphone capture: \(msg)"
        }
    }
}

public final class AudioRecorder: @unchecked Sendable {
    public var onSamples: (([Float]) -> Void)?
    public var onLevel: ((Float) -> Void)?

    private let lock = NSLock()
    private var engine: AVAudioEngine?
    private var isCapturing = false
    private let targetFormat: AVAudioFormat

    public init() {
        self.targetFormat = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: 16_000,
            channels: 1,
            interleaved: false
        )!
    }

    deinit {
        stop()
    }

    public func start(preferredDeviceUID: String = "") throws {
        lock.lock()
        defer { lock.unlock() }

        if isCapturing {
            return
        }

        let newEngine = AVAudioEngine()
        let inputNode = newEngine.inputNode

        if !preferredDeviceUID.isEmpty,
           let target = Self.availableInputDevices().first(where: { $0.uid == preferredDeviceUID }),
           let audioUnit = inputNode.audioUnit {
            var devID = target.deviceID
            AudioUnitSetProperty(
                audioUnit,
                kAudioOutputUnitProperty_CurrentDevice,
                kAudioUnitScope_Global,
                0,
                &devID,
                UInt32(MemoryLayout<AudioDeviceID>.size)
            )
        }

        let hwFormat = inputNode.outputFormat(forBus: 0)
        guard hwFormat.sampleRate > 0, hwFormat.channelCount > 0 else {
            throw AudioRecorderError.invalidHardwareFormat
        }

        guard let converter = AVAudioConverter(from: hwFormat, to: targetFormat) else {
            throw AudioRecorderError.converterCreationFailed
        }
        converter.sampleRateConverterQuality = AVAudioQuality.high.rawValue

        let targetFmt = self.targetFormat
        let tapBufferFrames = AVAudioFrameCount(max(512, Int(hwFormat.sampleRate * 0.04)))

        inputNode.installTap(onBus: 0, bufferSize: tapBufferFrames, format: hwFormat) { [weak self] buffer, _ in
            guard let self else { return }
            self.processTapBuffer(buffer, hwFormat: hwFormat, targetFormat: targetFmt, converter: converter)
        }

        newEngine.prepare()
        do {
            try newEngine.start()
        } catch {
            inputNode.removeTap(onBus: 0)
            throw AudioRecorderError.startFailed(error.localizedDescription)
        }

        self.engine = newEngine
        self.isCapturing = true
    }

    public func stop() {
        lock.lock()
        defer { lock.unlock() }

        guard let activeEngine = engine else {
            isCapturing = false
            return
        }
        activeEngine.inputNode.removeTap(onBus: 0)
        activeEngine.stop()
        engine = nil
        isCapturing = false
    }

    private func processTapBuffer(
        _ buffer: AVAudioPCMBuffer,
        hwFormat: AVAudioFormat,
        targetFormat: AVAudioFormat,
        converter: AVAudioConverter
    ) {
        let frameLen = buffer.frameLength
        guard frameLen > 0 else { return }

        let ratio = targetFormat.sampleRate / hwFormat.sampleRate
        let outCapacity = AVAudioFrameCount(ceil(Double(frameLen) * ratio)) + 64
        guard let outBuffer = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: outCapacity) else {
            return
        }

        var providedInput = false
        var conversionError: NSError?
        let status = converter.convert(to: outBuffer, error: &conversionError) { _, outStatus in
            if providedInput {
                outStatus.pointee = .noDataNow
                return nil
            }
            providedInput = true
            outStatus.pointee = .haveData
            return buffer
        }

        guard status != .error, conversionError == nil,
              outBuffer.frameLength > 0,
              let channelData = outBuffer.floatChannelData?[0] else {
            return
        }

        let count = Int(outBuffer.frameLength)
        var samples = [Float](repeating: 0, count: count)
        var sumSq: Float = 0
        for i in 0..<count {
            let s = max(-1.0, min(1.0, channelData[i]))
            samples[i] = s
            sumSq += s * s
        }

        let rms = sqrt(sumSq / Float(max(1, count)))
        let db = 20.0 * log10(max(rms, 1e-5))
        let normalized = max(0.0, min(1.0, (db + 52.0) / 42.0))

        onLevel?(normalized)
        onSamples?(samples)
    }

    public static func availableInputDevices() -> [AudioInputDevice] {
        var defaultDeviceID: AudioDeviceID = kAudioObjectUnknown
        var defaultSize = UInt32(MemoryLayout<AudioDeviceID>.size)
        var defaultAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &defaultAddr,
            0,
            nil,
            &defaultSize,
            &defaultDeviceID
        )

        var propSize: UInt32 = 0
        var devicesAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectGetPropertyDataSize(
            AudioObjectID(kAudioObjectSystemObject),
            &devicesAddr,
            0,
            nil,
            &propSize
        ) == noErr, propSize > 0 else {
            return []
        }

        let deviceCount = Int(propSize) / MemoryLayout<AudioDeviceID>.size
        var deviceIDs = [AudioDeviceID](repeating: 0, count: deviceCount)
        guard AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &devicesAddr,
            0,
            nil,
            &propSize,
            &deviceIDs
        ) == noErr else {
            return []
        }

        var result: [AudioInputDevice] = []
        for devID in deviceIDs {
            guard hasInputChannels(deviceID: devID) else { continue }
            guard let uid = stringProperty(deviceID: devID, selector: kAudioDevicePropertyDeviceUID),
                  let name = stringProperty(deviceID: devID, selector: kAudioObjectPropertyName) else {
                continue
            }
            result.append(AudioInputDevice(
                deviceID: devID,
                uid: uid,
                name: name,
                isDefault: devID == defaultDeviceID
            ))
        }
        return result.sorted { a, b in
            if a.isDefault != b.isDefault { return a.isDefault }
            return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
    }

    private static func hasInputChannels(deviceID: AudioDeviceID) -> Bool {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreamConfiguration,
            mScope: kAudioObjectPropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(deviceID, &addr, 0, nil, &size) == noErr, size > 0 else {
            return false
        }
        let raw = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { raw.deallocate() }
        guard AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &size, raw) == noErr else {
            return false
        }
        let bufferList = UnsafeMutableAudioBufferListPointer(raw.assumingMemoryBound(to: AudioBufferList.self))
        return bufferList.contains { $0.mNumberChannels > 0 }
    }

    private static func stringProperty(deviceID: AudioDeviceID, selector: AudioObjectPropertySelector) -> String? {
        var addr = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var cfStr: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &size, &cfStr) == noErr,
              let value = cfStr?.takeUnretainedValue() else {
            return nil
        }
        return value as String
    }
}
