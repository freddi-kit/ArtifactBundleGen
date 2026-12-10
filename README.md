# ArtifactBundleGen

Generate an [artifact bundle](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0305-swiftpm-binary-target-improvements.md) (`.artifactbundle.zip`) from the executable products of a Swift package.

An artifact bundle lets other packages use your command-line tool as a prebuilt `binaryTarget`, for example from a build tool plugin, without building it from source. ArtifactBundleGen collects the executables you built with `swift build`, writes `info.json`, and zips the bundle.

ArtifactBundleGen ships itself this way: each [release](https://github.com/freddi-kit/ArtifactBundleGen/releases) includes `artifact-bundle-gen.artifactbundle.zip`, made by its own plugin.

## Requirements

- Swift 6.2 or later
- macOS 13 or later, or Linux
- `zip`, and `lipo` for multi-architecture macOS builds

## Usage

### 1. Add ArtifactBundleGen to your package

```swift
// Package.swift
let package = Package(
    name: "SomeTool",
    products: [
        .executable(name: "some-tool", targets: ["SomeTool"]),
    ],
    dependencies: [
        .package(url: "https://github.com/freddi-kit/ArtifactBundleGen.git", from: "0.1.0"),
    ],
    // ...
)
```

### 2. Build your executable

```sh
# A universal macOS binary (arm64 and x86_64)
swift build -c release --arch arm64 --arch x86_64 --product some-tool
```

### 3. Generate the artifact bundle

```sh
swift package --allow-writing-to-package-directory generate-artifact-bundle \
    --executable-name some-tool \
    --build-config release \
    --package-version 1.0.0
```

`some-tool.artifactbundle.zip` is written to the package folder:

```
some-tool.artifactbundle/
├── info.json
└── some-tool-1.0.0-macosx/
    └── bin/
        └── some-tool
```

Compute the checksum to publish with it:

```sh
swift package compute-checksum some-tool.artifactbundle.zip
```

### 4. Use the bundle from another package

```swift
.binaryTarget(
    name: "some-tool",
    url: "https://example.com/some-tool.artifactbundle.zip",
    checksum: "<checksum>"
)
```

## Options

| Option | Required | Default | Description |
| --- | --- | --- | --- |
| `--executable-name <name>` | yes | | Name of the executable product, as in `.executable(name:)`. It is also the name of the artifact. |
| `--build-config <debug\|release>` | yes | | Configuration the executable was built with. |
| `--package-version <version>` | | `1.0.0` | Version written to `info.json`. |
| `--build-folder <folder>` | | `.build` | Build folder SwiftPM wrote to. |
| `--include-resource-path <path>` | | | File or folder to place next to the executable in every variant. Can be repeated. |
| `--universal-binary-folder <folder>` | | | Folder holding the multi-architecture build. `swift build --show-bin-path` with the same flags prints it. |

Relative paths are resolved against the package folder.

## Where executables are found

Every place below that holds the executable becomes a variant of the bundle.

| Build | Folder searched | Variant |
| --- | --- | --- |
| Multi-architecture macOS (`--arch arm64 --arch x86_64`) | `<build-folder>/apple/Products/<Config>`, or `<build-folder>/out/Products/<Config>` from Swift 6.4, or `--universal-binary-folder` | `<name>-<version>-macosx/bin/<name>`, for the triples `lipo -archs` reports |
| Single architecture, such as Linux | `<build-folder>/<triple>/<config>` for `x86_64` and `arm64` on `apple-macosx`, `unknown-linux-gnu` and `unknown-windows` | `<triple>/bin/<name>` |

To ship macOS and Linux in one bundle, put the Linux build in the same build folder (for example `.build/x86_64-unknown-linux-gnu/release`) before you run the command.

Resource bundles (`*.bundle`) built next to the executable are copied with it. If no executable is found anywhere, the command fails and lists the folders it searched, rather than writing an empty bundle.

## Without the plugin

The `artifact-bundle-gen` executable takes the same options, and works in the current directory:

```sh
swift run artifact-bundle-gen --executable-name some-tool --build-config release
```

The prebuilt one from the releases works the same way.

## Library

The `ArtifactBundleGen` library does the same from Swift:

```swift
import ArtifactBundleGen

let zip = try await ArtifactBundleGen(
    version: "1.0.0",
    name: "some-tool",
    buildFolderName: ".build",
    config: .release,
    includeResourcePaths: ["LICENSE"]
).generate()
```

## Development

```sh
swift test
```

To release, bump `ArtifactBundleGenVersion.current`, then run `scripts/release.sh <version>` and attach the zip to the GitHub release.

## License

MIT
