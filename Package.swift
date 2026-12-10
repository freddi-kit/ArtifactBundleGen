// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "ArtifactBundleGen",
    platforms: [.macOS(.v13)],
    products: [
        .plugin(name: "ArtifactBundleGenPluginCommand", targets: ["ArtifactBundleGenPluginCommand"]),
        .executable(name: "artifact-bundle-gen", targets: ["artifact-bundle-gen"]),
        .library(name: "ArtifactBundleGen", targets: ["ArtifactBundleGen"]),
    ],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-subprocess.git", from: "1.0.0"),
        .package(url: "https://github.com/apple/swift-argument-parser.git", from: "1.6.0"),
    ],
    targets: [
        .target(
            name: "ArtifactBundleGen",
            dependencies: [
                .product(name: "Subprocess", package: "swift-subprocess"),
            ]
        ),
        .executableTarget(
            name: "artifact-bundle-gen",
            dependencies: [
                "ArtifactBundleGen",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ]
        ),
        .plugin(
            name: "ArtifactBundleGenPluginCommand",
            capability: .command(
                intent: .custom(
                    verb: "generate-artifact-bundle",
                    description: "Generate an artifact bundle from the executable products of this package"
                ),
                permissions: [.writeToPackageDirectory(reason: "Write the generated artifact bundle into the package directory")]
            ),
            dependencies: ["artifact-bundle-gen"],
            path: "Plugins/ArtifactBundleGenPluginCommand"
        ),
        .testTarget(
            name: "ArtifactBundleGenTests",
            dependencies: ["ArtifactBundleGen"]
        ),
        .testTarget(
            name: "ArtifactBundleGenCLITests",
            dependencies: ["artifact-bundle-gen"]
        ),
    ]
)
