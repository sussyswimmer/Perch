// swift-tools-version:5.9
import PackageDescription

// Perch Listen, the helper that turns speech into text for Perch's dictation
// (Sources/Perch/Dictation.swift). Scripts/listen.sh builds it as vendor/PerchListen, and build.sh
// puts it in Perch.app/Contents/Helpers. It is a package of its own so that FluidAudio, the library
// that runs the speech model, stays out of Perch's own build.
let package = Package(
    name: "PerchListen",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/FluidInference/FluidAudio.git", exact: "0.18.6"),
    ],
    targets: [
        .executableTarget(
            name: "PerchListen",
            dependencies: [.product(name: "FluidAudio", package: "FluidAudio")],
            path: "Sources/PerchListen"
        ),
    ]
)
