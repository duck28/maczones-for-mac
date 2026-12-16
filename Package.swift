// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Zonesmith",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "Zonesmith", targets: ["Zonesmith"]),
        .library(name: "ZonesmithCore", targets: ["ZonesmithCore"])
    ],
    targets: [
        .target(
            name: "ZonesmithCore",
            path: "Sources/ZonesmithCore"
        ),
        .executableTarget(
            name: "Zonesmith",
            dependencies: ["ZonesmithCore"],
            path: "Sources/Zonesmith"
        ),
        .testTarget(
            name: "ZonesmithCoreTests",
            dependencies: ["ZonesmithCore"],
            path: "Tests/ZonesmithCoreTests"
        )
    ]
)
