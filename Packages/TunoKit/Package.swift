// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TunoKit",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "TunoKit", targets: ["TunoKit"]),
    ],
    targets: [
        .target(name: "TunoKit"),
        .testTarget(name: "TunoKitTests", dependencies: ["TunoKit"]),
    ],
    swiftLanguageModes: [.v5]
)
