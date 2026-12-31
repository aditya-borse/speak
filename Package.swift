// swift-tools-version: 5.10
import Foundation
import PackageDescription

let packageRoot = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()
    .path

let tinyasrLibDir = "\(packageRoot)/vendor/tinyasr/target/release"

let package = Package(
    name: "Speak",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .executable(name: "Speak", targets: ["Speak"]),
        .library(name: "SpeakCore", targets: ["SpeakCore"]),
    ],
    targets: [
        .target(
            name: "CTinyASR",
            path: "Sources/CTinyASR",
            publicHeadersPath: "include",
            linkerSettings: [
                .unsafeFlags([
                    "-L", tinyasrLibDir,
                    "-ltinyasr",
                ]),
                .linkedLibrary("z"),
            ]
        ),
        .target(
            name: "SpeakCore",
            dependencies: ["CTinyASR"],
            path: "Sources/SpeakCore",
            linkerSettings: [
                .linkedLibrary("z"),
                .linkedFramework("AppKit"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("Carbon"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("ServiceManagement"),
            ]
        ),
        .executableTarget(
            name: "Speak",
            dependencies: ["SpeakCore"],
            path: "Sources/Speak"
        ),
        .testTarget(
            name: "SpeakTests",
            dependencies: ["SpeakCore", "CTinyASR"],
            path: "Tests/SpeakTests"
        ),
    ]
)
