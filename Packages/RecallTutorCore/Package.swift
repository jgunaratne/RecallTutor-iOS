// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "RecallTutorCore",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [.library(name: "RecallTutorCore", targets: ["RecallTutorCore"])],
    targets: [
        .target(name: "RecallTutorCore"),
        .testTarget(name: "RecallTutorCoreTests", dependencies: ["RecallTutorCore"]),
    ]
)
