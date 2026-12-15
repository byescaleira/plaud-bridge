// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "plaud-bridge",
    platforms: [.macOS(.v26)],
    targets: [
        .target(name: "PlaudProtocol"),
        .executableTarget(
            name: "plaud-bridge",
            dependencies: ["PlaudProtocol"],
            path: "Sources/PlaudBridge",
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        .target(name: "Fixtures", dependencies: ["PlaudProtocol"], path: "Tests/Fixtures"),
        .testTarget(name: "PlaudProtocolTests", dependencies: ["PlaudProtocol", "Fixtures"]),
        .testTarget(
            name: "PlaudBridgeTests",
            dependencies: ["plaud-bridge", "PlaudProtocol", "Fixtures"],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
    ]
)
