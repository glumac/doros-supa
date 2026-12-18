// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "Doros",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "DorosNative", targets: ["DorosApp"])],
    targets: [
        .target(name: "DorosCore"),
        .target(name: "DorosServices", dependencies: ["DorosCore"]),
        .executableTarget(name: "DorosApp", dependencies: ["DorosCore", "DorosServices"]),
        .testTarget(name: "DorosTests", dependencies: ["DorosCore", "DorosServices"])
    ],
    swiftLanguageModes: [.v6]
)
