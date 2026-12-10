// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TarqixAI",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    dependencies: [
        .package(path: "../..")
    ],
    targets: [
        .executableTarget(
            name: "TarqixAI",
            dependencies: [
                .product(name: "TarqixKit", package: "TARQIX"),
                .product(name: "TarqixUI", package: "TARQIX")
            ],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency")
            ]
        )
    ]
)
