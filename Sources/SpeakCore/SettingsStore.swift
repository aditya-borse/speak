import Foundation
import Observation

public enum OverlayStyle: String, CaseIterable, Codable, Sendable, Identifiable {
    case dynamicNotch = "Dynamic Notch"
    case bottomPill = "Minimal Bottom Pill"

    public var id: String { rawValue }
    public var displayName: String { rawValue }

    public var shortName: String {
        switch self {
        case .dynamicNotch: return "Notch"
        case .bottomPill: return "Bottom Pill"
        }
    }
}

@Observable
public final class SettingsStore {
    private let defaults: UserDefaults

    public var selectedPackID: String {
        didSet { defaults.set(selectedPackID, forKey: Keys.selectedPackID) }
    }

    public var selectedLanguage: String {
        didSet { defaults.set(selectedLanguage, forKey: Keys.selectedLanguage) }
    }

    public var autoDetectLanguage: Bool {
        didSet { defaults.set(autoDetectLanguage, forKey: Keys.autoDetectLanguage) }
    }

    public var autoPaste: Bool {
        didSet { defaults.set(autoPaste, forKey: Keys.autoPaste) }
    }

    public var keepInClipboard: Bool {
        didSet { defaults.set(keepInClipboard, forKey: Keys.keepInClipboard) }
    }

    public var restoreClipboard: Bool {
        get { !keepInClipboard }
        set { keepInClipboard = !newValue }
    }

    public var enableParagraphing: Bool {
        didSet { defaults.set(enableParagraphing, forKey: Keys.enableParagraphing) }
    }

    public var soundFeedback: Bool {
        didSet { defaults.set(soundFeedback, forKey: Keys.soundFeedback) }
    }

    public var showLivePreview: Bool {
        didSet { defaults.set(showLivePreview, forKey: Keys.showLivePreview) }
    }

    public var overlayStyle: OverlayStyle {
        didSet { defaults.set(overlayStyle.rawValue, forKey: Keys.overlayStyle) }
    }

    public var stripTrailingEllipsis: Bool {
        didSet { defaults.set(stripTrailingEllipsis, forKey: Keys.stripTrailingEllipsis) }
    }

    public var beamWidth: Int {
        didSet { defaults.set(beamWidth, forKey: Keys.beamWidth) }
    }

    public var customVocabulary: String {
        didSet { defaults.set(customVocabulary, forKey: Keys.customVocabulary) }
    }

    public var preferredInputDeviceUID: String {
        didSet { defaults.set(preferredInputDeviceUID, forKey: Keys.preferredInputDeviceUID) }
    }

    public var holdThresholdMs: Int {
        didSet { defaults.set(holdThresholdMs, forKey: Keys.holdThresholdMs) }
    }

    public var doubleTapWindowMs: Int {
        didSet { defaults.set(doubleTapWindowMs, forKey: Keys.doubleTapWindowMs) }
    }

    public var holdThresholdSeconds: TimeInterval {
        TimeInterval(max(120, min(600, holdThresholdMs))) / 1000.0
    }

    public var doubleTapWindowSeconds: TimeInterval {
        TimeInterval(max(200, min(700, doubleTapWindowMs))) / 1000.0
    }

    private enum Keys {
        static let selectedPackID = "speak.selectedPackID"
        static let selectedLanguage = "speak.selectedLanguage"
        static let autoDetectLanguage = "speak.autoDetectLanguage"
        static let autoPaste = "speak.autoPaste"
        static let keepInClipboard = "speak.keepInClipboard"
        static let enableParagraphing = "speak.enableParagraphing"
        static let soundFeedback = "speak.soundFeedback"
        static let showLivePreview = "speak.showLivePreview"
        static let overlayStyle = "speak.overlayStyle"
        static let stripTrailingEllipsis = "speak.stripTrailingEllipsis"
        static let beamWidth = "speak.beamWidth"
        static let customVocabulary = "speak.customVocabulary"
        static let preferredInputDeviceUID = "speak.preferredInputDeviceUID"
        static let holdThresholdMs = "speak.holdThresholdMs"
        static let doubleTapWindowMs = "speak.doubleTapWindowMs"
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.selectedPackID = defaults.string(forKey: Keys.selectedPackID) ?? ModelCatalog.defaultPackID
        self.selectedLanguage = defaults.string(forKey: Keys.selectedLanguage) ?? ModelCatalog.defaultLanguageCode
        self.autoDetectLanguage = defaults.object(forKey: Keys.autoDetectLanguage) as? Bool ?? false
        self.autoPaste = defaults.object(forKey: Keys.autoPaste) as? Bool ?? true
        self.keepInClipboard = defaults.object(forKey: Keys.keepInClipboard) as? Bool ?? true
        self.enableParagraphing = defaults.object(forKey: Keys.enableParagraphing) as? Bool ?? true
        self.soundFeedback = defaults.object(forKey: Keys.soundFeedback) as? Bool ?? true
        self.showLivePreview = defaults.object(forKey: Keys.showLivePreview) as? Bool ?? true
        self.overlayStyle = defaults.string(forKey: Keys.overlayStyle).flatMap(OverlayStyle.init(rawValue:)) ?? .dynamicNotch
        self.stripTrailingEllipsis = defaults.object(forKey: Keys.stripTrailingEllipsis) as? Bool ?? false
        self.beamWidth = defaults.object(forKey: Keys.beamWidth) as? Int ?? 4
        self.customVocabulary = defaults.string(forKey: Keys.customVocabulary) ?? ""
        self.preferredInputDeviceUID = defaults.string(forKey: Keys.preferredInputDeviceUID) ?? ""
        self.holdThresholdMs = defaults.object(forKey: Keys.holdThresholdMs) as? Int ?? 240
        self.doubleTapWindowMs = defaults.object(forKey: Keys.doubleTapWindowMs) as? Int ?? 380
    }
}
