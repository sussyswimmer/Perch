// swift-tools-version:5.9
import PackageDescription

// build.sh is what builds Perch. This file is here for editors that read a package.
let package = Package(
    name: "Perch",
    platforms: [.macOS("14.4")],
    targets: [
        .executableTarget(name: "Perch", path: "Sources/Perch"),
    ]
)
