import AppKit
import SwiftUI

enum SpeakTheme {
    static let blue = Color(red: 100 / 255, green: 130 / 255, blue: 166 / 255)
    static let sky = Color(red: 147 / 255, green: 171 / 255, blue: 199 / 255)
    static let labelBlue = Color(nsColor: NSColor(name: nil) { appearance in
        if appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua {
            return NSColor(red: 147 / 255, green: 171 / 255, blue: 199 / 255, alpha: 1)
        }
        return NSColor(red: 78 / 255, green: 108 / 255, blue: 143 / 255, alpha: 1)
    })
    static let indigo = Color(red: 112 / 255, green: 114 / 255, blue: 158 / 255)
    static let teal = Color(red: 95 / 255, green: 142 / 255, blue: 150 / 255)
    static let purple = Color(red: 137 / 255, green: 113 / 255, blue: 155 / 255)
    static let statusItemBlue = NSColor(blue)
    static let warning = Color.orange

    static let accentGradient = LinearGradient(
        colors: [sky, blue],
        startPoint: .top,
        endPoint: .bottom
    )
}
