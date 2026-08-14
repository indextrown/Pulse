// swift-tools-version: 6.0
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "Pulse",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
    ],
    products: [
        .library(
            name: "Pulse",
            targets: ["Pulse"]
        ),
    ],
    targets: [
        .target(
            name: "Pulse"
        ),
        .executableTarget(
            name: "PulseRuntimeBaseline",
            dependencies: ["Pulse"],
            path: "Benchmarks/PulseRuntimeBaseline"
        ),
        .testTarget(
            name: "PulseTests",
            dependencies: ["Pulse"]
        ),
    ],
    swiftLanguageModes: [.v6]
)
