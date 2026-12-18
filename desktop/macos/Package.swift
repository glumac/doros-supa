// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "Doros",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "DorosNative", targets: ["DorosApp"])],
    dependencies: [
        .package(url: "https://github.com/supabase/supabase-swift.git", exact: "2.41.0")
    ],
    targets: [
        .target(name: "DorosCore"),
        .target(name: "DorosServices", dependencies: [
            "DorosCore", .product(name: "Supabase", package: "supabase-swift")
        ]),
        .executableTarget(name: "DorosApp", dependencies: ["DorosCore", "DorosServices"]),
        .testTarget(name: "DorosTests", dependencies: ["DorosCore", "DorosServices"])
    ],
    swiftLanguageModes: [.v6]
)
