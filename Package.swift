// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MacZones",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "MacZones", targets: ["MacZones"]),
        .library(name: "MacZonesCore", targets: ["MacZonesCore"])
    ],
    targets: [
        .target(
            name: "MacZonesCore",
            path: "Sources/MacZonesCore"
        ),
        .executableTarget(
            name: "MacZones",
            dependencies: ["MacZonesCore"],
            path: "Sources/MacZones"
        ),
        .testTarget(
            name: "MacZonesCoreTests",
            dependencies: ["MacZonesCore"],
            path: "Tests/MacZonesCoreTests"
        )
    ]
)
