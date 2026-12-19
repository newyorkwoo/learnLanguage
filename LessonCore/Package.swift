// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "LessonCore",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [.library(name: "LessonCore", targets: ["LessonCore"])],
    targets: [
        .target(name: "LessonCore"),
        .testTarget(name: "LessonCoreTests", dependencies: ["LessonCore"]),
    ]
)
