// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "StackKit",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [.library(name: "StackKit", targets: ["StackKit"])],
    dependencies: [.package(url: "https://github.com/jpsim/Yams.git", from: "5.1.0")],
    targets: [
        .target(name: "StackKit", dependencies: ["Yams"]),
        .testTarget(name: "StackKitTests", dependencies: ["StackKit"], resources: [.copy("Fixtures")]),
    ]
)
