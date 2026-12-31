import AppKit
import AVFoundation
import Foundation
import Observation
import ServiceManagement

public enum MacOSFnKeyUsage: Int, Sendable {
    case doNothing = 0
    case changeInputSource = 1
    case showEmojiAndSymbols = 2
    case startDictation = 3
    case unknown = -1

    public var label: String {
        switch self {
        case .doNothing: return "Do Nothing (Recommended)"
        case .changeInputSource: return "Change Input Source"
        case .showEmojiAndSymbols: return "Show Emoji & Symbols"
        case .startDictation: return "Start Apple Dictation"
        case .unknown: return "Default"
        }
    }

    public var mayConflictWithDoubleTapFn: Bool {
        self != .doNothing
    }
}

@MainActor
@Observable
public final class PermissionsManager {
    public private(set) var microphoneStatus: AVAuthorizationStatus = .notDetermined
    public private(set) var accessibilityGranted: Bool = false
    public private(set) var macOSFnUsage: MacOSFnKeyUsage = .unknown
    public private(set) var launchAtLoginEnabled: Bool = false

    public var microphoneGranted: Bool {
        microphoneStatus == .authorized
    }

    public var allRequiredGranted: Bool {
        microphoneGranted && accessibilityGranted
    }

    public init() {
        refresh()
    }

    public func refresh() {
        microphoneStatus = AVCaptureDevice.authorizationStatus(for: .audio)
        accessibilityGranted = AXIsProcessTrusted()
        macOSFnUsage = Self.readAppleFnUsageType()
        launchAtLoginEnabled = (SMAppService.mainApp.status == .enabled)
    }

    public func requestMicrophone() async -> Bool {
        let granted = await AVCaptureDevice.requestAccess(for: .audio)
        refresh()
        return granted
    }

    public func promptAccessibility() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [key: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        refresh()
    }

    public func openMicrophoneSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") {
            NSWorkspace.shared.open(url)
        }
    }

    public func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    public func openKeyboardSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    @discardableResult
    public func setLaunchAtLogin(_ enabled: Bool) -> Bool {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            refresh()
            return true
        } catch {
            refresh()
            return false
        }
    }

    private static func readAppleFnUsageType() -> MacOSFnKeyUsage {
        guard let domain = UserDefaults.standard.persistentDomain(forName: "com.apple.HIToolbox"),
              let raw = domain["AppleFnUsageType"] as? Int else {
            return .unknown
        }
        return MacOSFnKeyUsage(rawValue: raw) ?? .unknown
    }
}
