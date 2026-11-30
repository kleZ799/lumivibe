// swift-tools-version:5.9
import PackageDescription

// Pure, platform-independent logic for Lumivibe. No UIKit, no CoreBluetooth,
// no networking — everything here is unit-testable with `swift test` on macOS.
let package = Package(
    name: "Core",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "Core", targets: ["Core"]),
    ],
    targets: [
        .target(name: "Core"),
        .testTarget(name: "CoreTests", dependencies: ["Core"]),
    ]
)
