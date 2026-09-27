// swift-tools-version: 5.10

import PackageDescription

let package = Package(
    name: "Scheduly",
    platforms: [.iOS(.v17)],
    products: [
        .library(name: "SchedulyCore", targets: ["SchedulyCore"])
    ],
    targets: [
        .target(name: "SchedulyCore"),
        .testTarget(name: "SchedulyCoreTests", dependencies: ["SchedulyCore"])
    ]
)
