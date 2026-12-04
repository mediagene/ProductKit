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
    dependencies: [
        // 下限は Swift 6.1（Xcode 16.3）で解決できる版にしておく。新しい Xcode では SwiftPM が最新版を選ぶ。
        .package(url: "https://github.com/apple/swift-openapi-generator", from: "1.13.1"),
        .package(url: "https://github.com/apple/swift-openapi-runtime", from: "1.11.0"),
        .package(url: "https://github.com/apple/swift-openapi-urlsession", from: "1.4.0"),
        .package(url: "https://github.com/apple/swift-http-types", from: "1.0.0"),
    ],
    targets: [
        .target(
            name: "AmazonCreatorsAPI",
            dependencies: [
                .product(name: "OpenAPIRuntime", package: "swift-openapi-runtime"),
                .product(name: "OpenAPIURLSession", package: "swift-openapi-urlsession"),
                .product(name: "HTTPTypes", package: "swift-http-types"),
            ],
            plugins: [
                .plugin(name: "OpenAPIGenerator", package: "swift-openapi-generator"),
            ]
        ),
        .testTarget(
            name: "AmazonCreatorsAPITests",
            dependencies: [
                "AmazonCreatorsAPI",
                .product(name: "OpenAPIRuntime", package: "swift-openapi-runtime"),
                .product(name: "HTTPTypes", package: "swift-http-types"),
            ],
            resources: [.copy("Fixtures")]
        ),
    ],
    swiftLanguageModes: [.v6]
)
