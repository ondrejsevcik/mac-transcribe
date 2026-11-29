// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "transcribe",
    platforms: [.macOS(.v26)],
    dependencies: [
        // Pinned to an exact release. Only the Diarizer trait is enabled, which leaves out
        // FluidAudio's text-to-speech code and its prebuilt text-normalisation binary.
        .package(url: "https://github.com/FluidInference/FluidAudio.git", exact: "0.18.4", traits: ["Diarizer"])
    ],
    targets: [
        .executableTarget(
            name: "transcribe",
            dependencies: [.product(name: "FluidAudio", package: "FluidAudio")]
        ),
        .testTarget(name: "transcribeTests", dependencies: ["transcribe"]),
    ]
)
