import AppKit
import Foundation

@MainActor
public final class SoundFeedback {
    public init() {}

    public func playStartHold(enabled: Bool) {
        guard enabled else { return }
        play(named: "Tink", volume: 0.25)
    }

    public func playStartHandsFree(enabled: Bool) {
        guard enabled else { return }
        play(named: "Glass", volume: 0.25)
    }

    public func playFinish(enabled: Bool) {
        guard enabled else { return }
        play(named: "Pop", volume: 0.25)
    }

    public func playCancel(enabled: Bool) {
        guard enabled else { return }
        play(named: "Bottle", volume: 0.20)
    }

    private func play(named name: String, volume: Float) {
        guard let sound = NSSound(named: NSSound.Name(name)) else { return }
        sound.volume = volume
        sound.stop()
        sound.play()
    }
}
