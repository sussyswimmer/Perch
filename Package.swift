// swift-tools-version:5.9
import PackageDescription

// build.sh is what builds Perch. This file is here for editors that read a package.
let package = Package(
    name: "Perch",
    platforms: [.macOS("14.4")],
    targets: [
        // The C part of the screen glow (vendor/Rimlight/README.md).
        .target(name: "CRimlight", path: "Sources/CRimlight"),
        .executableTarget(
            name: "Perch",
            dependencies: ["CRimlight"],
            path: "Sources/Perch",
            linkerSettings: [
                .unsafeFlags(["-Lvendor/Rimlight", "-Xlinker", "-weak-lRimlightCore"])
            ]
        ),
    ]
)
