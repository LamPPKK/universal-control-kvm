// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "UniversalControlKVM",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(
            name: "UniversalControlKVMCore",
            targets: ["UniversalControlKVMCore"]
        ),
        .executable(
            name: "UniversalControlKVM",
            targets: ["UniversalControlKVM"]
        )
    ],
    targets: [
        .target(
            name: "UniversalControlKVMCore"
        ),
        .executableTarget(
            name: "UniversalControlKVM",
            dependencies: ["UniversalControlKVMCore"]
        ),
        .executableTarget(
            name: "UniversalControlKVMTestRunner",
            dependencies: ["UniversalControlKVMCore"]
        )
    ]
)
