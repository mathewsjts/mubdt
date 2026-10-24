// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MUBDT",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "MUBDT", targets: ["MUBDT"]),
        .executable(name: "mubdt-cli", targets: ["mubdt-cli"]),
    ],
    targets: [
        .target(
            name: "MUBDTCore",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "MUBDT",
            dependencies: ["MUBDTCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "mubdt-cli",
            dependencies: ["MUBDTCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "MUBDTCoreTests",
            dependencies: ["MUBDTCore"],
            resources: [.copy("Fixtures")],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
