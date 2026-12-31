// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Gesto",
    platforms: [.macOS(.v15)],
    targets: [
        .executableTarget(name: "Gesto", swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "GestoTests", dependencies: ["Gesto"], swiftSettings: [.swiftLanguageMode(.v5)]),
    ]
)
