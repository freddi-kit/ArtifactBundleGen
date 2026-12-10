@testable import ArtifactBundleGen
import Foundation
import Testing

/// Tests for ``ArtifactBundleGen/generate()`` with `lipo` and `zip` replaced by ``makeToolRunner(architectures:snapshot:zipResult:)``.
@Suite("ArtifactBundleGen.generate")
struct GenerateTests {
    /// A package folder, a fake runner and a place where the zipped bundle folder is copied to.
    struct Fixture {
        let root: URL
        let runner: FakeCommandRunner
        var snapshot: URL { root.appendingPathComponent("snapshot", isDirectory: true) }

        init(root: URL, architectures: String = "x86_64 arm64\n", zipResult: CommandOutput = .success()) {
            self.root = root
            self.runner = makeToolRunner(
                architectures: architectures,
                snapshot: root.appendingPathComponent("snapshot", isDirectory: true),
                zipResult: zipResult
            )
        }

        func generator(
            name: String = "tool",
            version: String = "1.2.3",
            buildFolder: String = ".build",
            config: Config = .release,
            resources: [String] = [],
            universalBinaryFolder: String? = nil
        ) -> ArtifactBundleGen {
            ArtifactBundleGen(
                version: version,
                name: name,
                buildFolderName: buildFolder,
                config: config,
                includeResourcePaths: resources,
                universalBinaryFolderName: universalBinaryFolder,
                workingDirectory: root,
                runner: runner
            )
        }

        func file(_ path: String) -> URL {
            root.appendingPathComponent(path)
        }

        func infoJSON() throws -> ArtifactBundle {
            try JSONDecoder().decode(ArtifactBundle.self, from: Data(contentsOf: snapshot.appendingPathComponent("info.json")))
        }
    }

    // MARK: Multi-architecture macOS builds

    @Test(arguments: ["apple", "out"])
    func universalBuild(productsParent: String) async throws {
        try await withTemporaryDirectory { root in
            let fixture = Fixture(root: root)
            try fixture.file(".build/\(productsParent)/Products/Release/tool").createFile(contents: "binary")

            let zip = try await fixture.generator().generate()

            #expect(zip == root.appendingPathComponent("tool.artifactbundle.zip"))
            #expect(zip.exists)
            #expect(try fixture.snapshot.tree() == [
                "info.json",
                "tool-1.2.3-macosx",
                "tool-1.2.3-macosx/bin",
                "tool-1.2.3-macosx/bin/tool",
            ])
            #expect(try fixture.snapshot.appendingPathComponent("tool-1.2.3-macosx/bin/tool").read() == "binary")
            #expect(try fixture.infoJSON() == ArtifactBundle(
                schemaVersion: "1.0",
                artifacts: ["tool": Artifact(
                    version: "1.2.3",
                    type: .executable,
                    variants: [Variant(
                        path: "tool-1.2.3-macosx/bin/tool",
                        supportedTriples: ["x86_64-apple-macosx", "arm64-apple-macosx"]
                    )]
                )]
            ))
        }
    }

    @Test func universalBuildPrefersAppleProductsOverOutProducts() async throws {
        try await withTemporaryDirectory { root in
            let fixture = Fixture(root: root)
            try fixture.file(".build/apple/Products/Release/tool").createFile(contents: "apple")
            try fixture.file(".build/out/Products/Release/tool").createFile(contents: "out")

            try await fixture.generator().generate()

            #expect(try fixture.snapshot.appendingPathComponent("tool-1.2.3-macosx/bin/tool").read() == "apple")
        }
    }

    @Test func universalBuildRunsLipoOnTheFoundExecutable() async throws {
        try await withTemporaryDirectory { root in
            let fixture = Fixture(root: root)
            try fixture.file(".build/out/Products/Release/tool").createFile()

            try await fixture.generator().generate()

            let lipo = await fixture.runner.invocations.first { $0.executable == Lipo.executablePath }
            #expect(lipo?.arguments == ["-archs", root.appendingPathComponent(".build/out/Products/Release/tool").path])
        }
    }

    @Test func singleArchitectureFromLipoGivesOneTriple() async throws {
        try await withTemporaryDirectory { root in
            let fixture = Fixture(root: root, architectures: "arm64\n")
            try fixture.file(".build/apple/Products/Release/tool").createFile()

            try await fixture.generator().generate()

            #expect(try fixture.infoJSON().artifacts["tool"]?.variants.first?.supportedTriples == ["arm64-apple-macosx"])
        }
    }

    @Test func debugConfigUsesDebugFolders() async throws {
        try await withTemporaryDirectory { root in
            let fixture = Fixture(root: root)
            try fixture.file(".build/apple/Products/Release/tool").createFile(contents: "release")
            try fixture.file(".build/apple/Products/Debug/tool").createFile(contents: "debug")
            try fixture.file(".build/arm64-apple-macosx/release/tool").createFile(contents: "release")
            try fixture.file(".build/arm64-apple-macosx/debug/tool").createFile(contents: "debug")

            try await fixture.generator(config: .debug).generate()

            #expect(try fixture.snapshot.appendingPathComponent("tool-1.2.3-macosx/bin/tool").read() == "debug")
            #expect(try fixture.snapshot.appendingPathComponent("arm64-apple-macosx/bin/tool").read() == "debug")
        }
    }

    @Test func customUniversalFolderRelativeToWorkingDirectory() async throws {
        try await withTemporaryDirectory { root in
            let fixture = Fixture(root: root)
            try fixture.file("somewhere/else/tool").createFile(contents: "custom")
            try fixture.file(".build/apple/Products/Release/tool").createFile(contents: "default")

            try await fixture.generator(universalBinaryFolder: "somewhere/else").generate()

            #expect(try fixture.snapshot.appendingPathComponent("tool-1.2.3-macosx/bin/tool").read() == "custom")
        }
    }

    @Test func customUniversalFolderAsAbsolutePath() async throws {
        try await withTemporaryDirectory { root in
            try await withTemporaryDirectory { elsewhere in
                let fixture = Fixture(root: root)
                try elsewhere.appendingPathComponent("tool").createFile(contents: "absolute")

                try await fixture.generator(universalBinaryFolder: elsewhere.path).generate()

                #expect(try fixture.snapshot.appendingPathComponent("tool-1.2.3-macosx/bin/tool").read() == "absolute")
            }
        }
    }

    @Test func customBuildFolder() async throws {
        try await withTemporaryDirectory { root in
            let fixture = Fixture(root: root)
            try fixture.file("build-out/out/Products/Release/tool").createFile()
            try fixture.file("build-out/x86_64-unknown-linux-gnu/release/tool").createFile()

            try await fixture.generator(buildFolder: "build-out").generate()

            #expect(try fixture.infoJSON().artifacts["tool"]?.variants.map(\.path) == [
                "tool-1.2.3-macosx/bin/tool",
                "x86_64-unknown-linux-gnu/bin/tool",
            ])
        }
    }

    // MARK: Single-architecture builds

    @Test func tripleBuilds() async throws {
        try await withTemporaryDirectory { root in
            let fixture = Fixture(root: root)
            try fixture.file(".build/x86_64-unknown-linux-gnu/release/tool").createFile(contents: "linux-x86")
            try fixture.file(".build/arm64-unknown-linux-gnu/release/tool").createFile(contents: "linux-arm")

            try await fixture.generator().generate()

            #expect(try fixture.infoJSON().artifacts["tool"]?.variants == [
                Variant(path: "x86_64-unknown-linux-gnu/bin/tool", supportedTriples: ["x86_64-unknown-linux-gnu"]),
                Variant(path: "arm64-unknown-linux-gnu/bin/tool", supportedTriples: ["arm64-unknown-linux-gnu"]),
            ])
            #expect(try fixture.snapshot.appendingPathComponent("x86_64-unknown-linux-gnu/bin/tool").read() == "linux-x86")
            #expect(try fixture.snapshot.appendingPathComponent("arm64-unknown-linux-gnu/bin/tool").read() == "linux-arm")
            // Without a multi-architecture build, lipo is not needed.
            #expect(await fixture.runner.invocations.allSatisfy { $0.executable != Lipo.executablePath })
        }
    }

    @Test func universalAndTripleBuildsTogether() async throws {
        try await withTemporaryDirectory { root in
            let fixture = Fixture(root: root)
            try fixture.file(".build/apple/Products/Release/tool").createFile()
            try fixture.file(".build/x86_64-unknown-linux-gnu/release/tool").createFile()

            try await fixture.generator().generate()

            #expect(try fixture.infoJSON().artifacts["tool"]?.variants.map(\.path) == [
                "tool-1.2.3-macosx/bin/tool",
                "x86_64-unknown-linux-gnu/bin/tool",
            ])
        }
    }

    @Test func ignoresOtherExecutables() async throws {
        try await withTemporaryDirectory { root in
            let fixture = Fixture(root: root)
            try fixture.file(".build/apple/Products/Release/other").createFile()
            try fixture.file(".build/arm64-apple-macosx/release/tool").createFile()

            try await fixture.generator().generate()

            #expect(try fixture.infoJSON().artifacts["tool"]?.variants.map(\.path) == ["arm64-apple-macosx/bin/tool"])
            #expect(try !fixture.snapshot.tree().contains { $0.hasSuffix("other") })
        }
    }

    // MARK: Resources

    @Test func includesResourcesInEveryVariant() async throws {
        try await withTemporaryDirectory { root in
            let fixture = Fixture(root: root)
            try fixture.file(".build/apple/Products/Release/tool").createFile()
            try fixture.file(".build/x86_64-unknown-linux-gnu/release/tool").createFile()
            try fixture.file("Resources/config.json").createFile(contents: "{}")
            try fixture.file("Templates/a.txt").createFile(contents: "a")

            try await fixture.generator(resources: ["Resources/config.json", "Templates"]).generate()

            for variant in ["tool-1.2.3-macosx/bin", "x86_64-unknown-linux-gnu/bin"] {
                let folder = fixture.snapshot.appendingPathComponent(variant)
                #expect(try folder.appendingPathComponent("config.json").read() == "{}")
                #expect(try folder.appendingPathComponent("Templates/a.txt").read() == "a")
            }
        }
    }

    @Test func includesResourceGivenAsAbsolutePath() async throws {
        try await withTemporaryDirectory { root in
            try await withTemporaryDirectory { elsewhere in
                let fixture = Fixture(root: root)
                try fixture.file(".build/arm64-apple-macosx/release/tool").createFile()
                let resource = elsewhere.appendingPathComponent("image.png")
                try resource.createFile(contents: "png")

                try await fixture.generator(resources: [resource.path]).generate()

                #expect(try fixture.snapshot.appendingPathComponent("arm64-apple-macosx/bin/image.png").read() == "png")
            }
        }
    }

    @Test func copiesResourceBundlesBuiltNextToTheExecutable() async throws {
        try await withTemporaryDirectory { root in
            let fixture = Fixture(root: root)
            try fixture.file(".build/out/Products/Release/tool").createFile()
            try fixture.file(".build/out/Products/Release/tool_Tool.bundle/data.txt").createFile(contents: "data")
            try fixture.file(".build/out/Products/Release/tool.swiftmodule/x").createFile()
            try fixture.file(".build/out/Products/Release/libsomething.a").createFile()

            try await fixture.generator().generate()

            #expect(try fixture.snapshot.tree() == [
                "info.json",
                "tool-1.2.3-macosx",
                "tool-1.2.3-macosx/bin",
                "tool-1.2.3-macosx/bin/tool",
                "tool-1.2.3-macosx/bin/tool_Tool.bundle",
                "tool-1.2.3-macosx/bin/tool_Tool.bundle/data.txt",
            ])
        }
    }

    @Test func missingResourceFailsBeforeAnythingIsWritten() async throws {
        try await withTemporaryDirectory { root in
            let fixture = Fixture(root: root)
            try fixture.file(".build/apple/Products/Release/tool").createFile()

            let error = await #expect(throws: ArtifactBundleGenError.self) {
                try await fixture.generator(resources: ["missing.txt"]).generate()
            }

            guard case let .resourceNotFound(path) = error else {
                Issue.record("Unexpected error \(String(describing: error))")
                return
            }
            #expect(path == "missing.txt")
            #expect(!fixture.file("tool.artifactbundle").exists)
            #expect(await fixture.runner.invocations.isEmpty)
        }
    }

    // MARK: Output and cleanup

    @Test func zipsTheBundleFolderFromTheWorkingDirectoryAndRemovesIt() async throws {
        try await withTemporaryDirectory { root in
            let fixture = Fixture(root: root)
            try fixture.file(".build/apple/Products/Release/my-tool").createFile()

            try await fixture.generator(name: "my-tool").generate()

            let zip = await fixture.runner.invocations.first { $0.executable == Zip.executablePath }
            #expect(zip?.arguments == ["-FSrq", "my-tool.artifactbundle.zip", "my-tool.artifactbundle"])
            #expect(zip?.workingDirectory?.standardizedFileURL == root.standardizedFileURL)
            #expect(!fixture.file("my-tool.artifactbundle").exists)
            #expect(fixture.file("my-tool.artifactbundle.zip").exists)
        }
    }

    @Test func replacesALeftoverBundleFolder() async throws {
        try await withTemporaryDirectory { root in
            let fixture = Fixture(root: root)
            try fixture.file(".build/apple/Products/Release/tool").createFile()
            // Left by an earlier run that was interrupted.
            try fixture.file("tool.artifactbundle/stale-1.0.0-macosx/bin/tool").createFile()
            try fixture.file("tool.artifactbundle/tool-1.2.3-macosx/bin/tool").createFile()

            try await fixture.generator().generate()

            #expect(try !fixture.snapshot.tree().contains { $0.hasPrefix("stale") })
        }
    }

    @Test func versionGoesIntoVariantFolderAndInfoJSON() async throws {
        try await withTemporaryDirectory { root in
            let fixture = Fixture(root: root)
            try fixture.file(".build/apple/Products/Release/tool").createFile()

            try await fixture.generator(version: "2.0.0-beta.1").generate()

            let artifact = try #require(try fixture.infoJSON().artifacts["tool"])
            #expect(artifact.version == "2.0.0-beta.1")
            #expect(artifact.variants.map(\.path) == ["tool-2.0.0-beta.1-macosx/bin/tool"])
        }
    }

    @Test func noExecutableFailsAndLeavesNothingBehind() async throws {
        try await withTemporaryDirectory { root in
            let fixture = Fixture(root: root)
            try fixture.file(".build/release/tool").createFile()

            let error = await #expect(throws: ArtifactBundleGenError.self) {
                try await fixture.generator().generate()
            }

            guard case let .noExecutableFound(name, searchedPaths) = error else {
                Issue.record("Unexpected error \(String(describing: error))")
                return
            }
            #expect(name == "tool")
            #expect(searchedPaths == BuildLayout(buildFolder: ".build", config: .release).searchedFolders)
            #expect(try root.tree().filter { $0.contains("artifactbundle") }.isEmpty)
        }
    }

    @Test func zipFailureFailsAndRemovesTheBundleFolder() async throws {
        try await withTemporaryDirectory { root in
            let fixture = Fixture(root: root, zipResult: .failure(12, standardError: "zip error"))
            try fixture.file(".build/apple/Products/Release/tool").createFile()

            await #expect(throws: ArtifactBundleGenError.self) {
                try await fixture.generator().generate()
            }

            #expect(!fixture.file("tool.artifactbundle").exists)
            #expect(!fixture.file("tool.artifactbundle.zip").exists)
        }
    }

    @Test func lipoFailureFailsAndRemovesTheBundleFolder() async throws {
        try await withTemporaryDirectory { root in
            let runner = FakeCommandRunner { _ in .failure(1, standardError: "not a Mach-O file") }
            try root.appendingPathComponent(".build/apple/Products/Release/tool").createFile()
            let generator = ArtifactBundleGen(
                version: "1.0.0", name: "tool", buildFolderName: ".build", config: .release,
                includeResourcePaths: [], universalBinaryFolderName: nil, workingDirectory: root, runner: runner
            )

            let error = await #expect(throws: ArtifactBundleGenError.self) {
                try await generator.generate()
            }

            #expect(error?.description == "lipo failed (exit code 1): not a Mach-O file")
            #expect(!root.appendingPathComponent("tool.artifactbundle").exists)
        }
    }

    @Test func publicInitializerDefaultsToTheCurrentDirectory() {
        let generator = ArtifactBundleGen(version: "1.0.0", name: "tool", buildFolderName: ".build", config: .release, includeResourcePaths: [])
        #expect(generator.workingDirectory.standardizedFileURL.path == URL(fileURLWithPath: FileManager.default.currentDirectoryPath).standardizedFileURL.path)
        #expect(generator.bundleFolder.lastPathComponent == "tool.artifactbundle")
    }
}
