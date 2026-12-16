// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "StackKit",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [.library(name: "StackKit", targets: ["StackKit"])],
    targets: [
        .target(name: "StackKit"),
        .testTarget(name: "StackKitTests", dependencies: ["StackKit"], resources: [.copy("Fixtures")]),
    ]
)
