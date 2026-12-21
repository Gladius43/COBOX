// swift-tools-version: 5.9
import PackageDescription
let package = Package(
    name: "COBOX",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "COBOX", targets: ["COBOX"])],
    targets: [
        .executableTarget(name: "COBOX"),
        .testTarget(name: "COBOXTests", dependencies: ["COBOX"])
    ]
)
