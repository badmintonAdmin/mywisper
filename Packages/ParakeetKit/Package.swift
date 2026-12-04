// swift-tools-version: 6.2
// Thin local wrapper around FluidAudio so the app links only what it needs.
// `traits: []` drops FluidAudio's TTS, speaker diarization and the prebuilt NeMo
// text-normalization binary: ASR only — smaller app, and the package still builds for
// x86_64 (the Intel DMG links it but never uses it; the Parakeet engine is arm64-only).
import PackageDescription

let package = Package(
    name: "ParakeetKit",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "ParakeetKit", targets: ["ParakeetKit"]),
    ],
    dependencies: [
        .package(url: "https://github.com/FluidInference/FluidAudio.git", exact: "0.18.5", traits: []),
    ],
    targets: [
        .target(
            name: "ParakeetKit",
            dependencies: [.product(name: "FluidAudio", package: "FluidAudio")],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
