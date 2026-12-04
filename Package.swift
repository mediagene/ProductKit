// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ProductKit",
    platforms: [
        .macOS(.v13),
    ],
    products: [
        .library(name: "AmazonCreatorsAPI", targets: ["AmazonCreatorsAPI"]),
    ],
    targets: [
        .target(name: "AmazonCreatorsAPI"),
        .testTarget(
            name: "AmazonCreatorsAPITests",
            dependencies: ["AmazonCreatorsAPI"],
            resources: [.copy("Fixtures")]
        ),
    ],
    swiftLanguageModes: [.v6]
)
