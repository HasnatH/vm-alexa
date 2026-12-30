// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "VoiceMonkeyMenu",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "VoiceMonkeyMenu", targets: ["VoiceMonkeyMenu"])
    ],
    dependencies: [
        .package(url: "https://github.com/phosphor-icons/swift", from: "2.1.0")
    ],
    targets: [
        .target(name: "VoiceMonkeyCore"),
        .executableTarget(
            name: "VoiceMonkeyMenu",
            dependencies: [
                "VoiceMonkeyCore",
                .product(name: "PhosphorSwift", package: "swift")
            ],
            exclude: ["Resources"]
        ),
        .testTarget(
            name: "VoiceMonkeyMenuTests",
            dependencies: ["VoiceMonkeyCore"]
        )
    ]
)
