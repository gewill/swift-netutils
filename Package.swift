// swift-tools-version:5.9

import PackageDescription

let package = Package(
    name: "NetUtils",
    platforms: [
        .iOS(.v15),
        .macCatalyst(.v15),
        .macOS(.v12),
        .tvOS(.v15),
    ],
    products: [
        .library(
            name: "NetUtils",
            targets: ["NetUtils"]),
    ],
    targets: [
        .target(
            name: "NetUtils"),
        .testTarget(
            name: "NetUtilsTests",
            dependencies: ["NetUtils"]),
    ],
    swiftLanguageVersions: [.v5]
)
