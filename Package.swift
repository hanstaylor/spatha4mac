// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "spatha4mac",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "spatha4mac", targets: ["SpathaApp"]),
        .executable(name: "spatha-cli", targets: ["SpathaCLI"]),
    ],
    targets: [
        .target(name: "SpathaCore", linkerSettings: [.linkedFramework("IOKit")]),
        .executableTarget(name: "SpathaCLI", dependencies: ["SpathaCore"]),
        .executableTarget(name: "SpathaApp", dependencies: ["SpathaCore"]),
    ],
    swiftLanguageModes: [.v5]
)
