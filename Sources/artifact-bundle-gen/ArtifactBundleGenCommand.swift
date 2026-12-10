import ArgumentParser
import ArtifactBundleGen
import Foundation

@main
struct ArtifactBundleGenCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "artifact-bundle-gen",
        abstract: "Generate an artifact bundle (.artifactbundle.zip) from an executable built by SwiftPM.",
        discussion: """
            Build the executable first, for example with
              swift build -c release --arch arm64 --arch x86_64
            then run this command in the package directory.
            """,
        version: ArtifactBundleGenVersion.current
    )

    @Option(help: "Name of the executable product, as in .executable(name:) in Package.swift.")
    var executableName: String

    @Option(help: "Configuration the executable was built with.")
    var buildConfig: Config

    @Option(help: "Version written to info.json.")
    var packageVersion: String = "1.0.0"

    @Option(help: "Build folder SwiftPM wrote to.")
    var buildFolder: String = ".build"

    @Option(help: ArgumentHelp(
        "File or folder to place next to the executable. Can be repeated.",
        valueName: "path"
    ))
    var includeResourcePath: [String] = []

    @Option(help: ArgumentHelp(
        "Folder holding the multi-architecture build, such as the output of `swift build --show-bin-path` with the same flags.",
        discussion: "By default <build-folder>/apple/Products/<Config> and <build-folder>/out/Products/<Config> (Swift 6.4+) are searched.",
        valueName: "folder"
    ))
    var universalBinaryFolder: String?

    func makeGenerator(workingDirectory: URL? = nil) -> ArtifactBundleGen {
        ArtifactBundleGen(
            version: packageVersion,
            name: executableName,
            buildFolderName: buildFolder,
            config: buildConfig,
            includeResourcePaths: includeResourcePath,
            universalBinaryFolderName: universalBinaryFolder,
            workingDirectory: workingDirectory
        )
    }

    func run() async throws {
        let zip = try await makeGenerator().generate()
        print("Generated \(zip.path)")
    }
}

extension Config: ExpressibleByArgument {}
