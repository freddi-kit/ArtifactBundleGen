@testable import artifact_bundle_gen
import ArtifactBundleGen
import Foundation
import Testing

@Suite("artifact-bundle-gen arguments")
struct CommandParsingTests {
    @Test func requiredOptionsAndDefaults() throws {
        let command = try ArtifactBundleGenCommand.parse(["--executable-name", "tool", "--build-config", "release"])
        let generator = command.makeGenerator()

        #expect(generator.name == "tool")
        #expect(generator.config == .release)
        #expect(generator.version == "1.0.0")
        #expect(generator.buildFolderName == ".build")
        #expect(generator.includeResourcePaths == [])
        #expect(generator.universalBinaryFolderName == nil)
    }

    @Test func everyOption() throws {
        let command = try ArtifactBundleGenCommand.parse([
            "--executable-name", "tool",
            "--build-config", "debug",
            "--package-version", "0.5.11",
            "--build-folder", "out",
            "--include-resource-path", "a.bundle",
            "--include-resource-path", "b.jpg",
            "--universal-binary-folder", "out/apple/Products/Debug",
        ])
        let generator = command.makeGenerator(workingDirectory: URL(fileURLWithPath: "/work"))

        #expect(generator.name == "tool")
        #expect(generator.config == .debug)
        #expect(generator.version == "0.5.11")
        #expect(generator.buildFolderName == "out")
        #expect(generator.includeResourcePaths == ["a.bundle", "b.jpg"])
        #expect(generator.universalBinaryFolderName == "out/apple/Products/Debug")
        #expect(generator.workingDirectory.path == "/work")
    }

    @Test func optionsInAnyOrder() throws {
        let command = try ArtifactBundleGenCommand.parse([
            "--build-config", "release", "--package-version", "2.0.0", "--executable-name", "tool",
        ])
        #expect(command.executableName == "tool")
        #expect(command.packageVersion == "2.0.0")
    }

    @Test(arguments: [
        ["--build-config", "release"],
        ["--executable-name", "tool"],
        ["--executable-name", "tool", "--build-config", "Release"],
        ["--executable-name", "tool", "--build-config", "profile"],
        ["--executable-name", "tool", "--build-config", "release", "--unknown"],
        ["--executable-name", "tool", "--build-config", "release", "extra"],
    ])
    func rejectsInvalidArguments(_ arguments: [String]) {
        #expect(throws: (any Error).self) {
            try ArtifactBundleGenCommand.parse(arguments)
        }
    }

    @Test func helpMentionsEveryOption() {
        let help = ArtifactBundleGenCommand.helpMessage(columns: 200)
        for option in [
            "--executable-name", "--build-config", "--package-version",
            "--build-folder", "--include-resource-path", "--universal-binary-folder",
        ] {
            #expect(help.contains(option), "help should mention \(option)")
        }
        #expect(help.contains("debug") && help.contains("release"))
    }

    @Test func versionMatchesSemanticVersioning() {
        let parts = ArtifactBundleGenVersion.current.split(separator: ".")
        #expect(parts.count == 3)
        #expect(parts.allSatisfy { Int($0) != nil })
        #expect(ArtifactBundleGenCommand.configuration.version == ArtifactBundleGenVersion.current)
    }
}
