@testable import ArtifactBundleGen
import Foundation
import Testing

/// Runs the real `lipo` and `zip` through swift-subprocess.
@Suite("End to end", .enabled(if: FileManager.default.isExecutableFile(atPath: Zip.executablePath)))
struct EndToEndTests {
    /// Lists the entries of a zip file with `unzip -Z1`.
    func entries(of zip: URL) async throws -> [String] {
        let output = try await SubprocessCommandRunner().runChecked("/usr/bin/unzip", arguments: ["-Z1", zip.path])
        return output.standardOutput.split(separator: "\n").map(String.init).sorted()
    }

    @Test(.enabled(if: FileManager.default.isExecutableFile(atPath: Lipo.executablePath)))
    func universalBinaryWithRealLipoAndZip() async throws {
        try await withTemporaryDirectory { root in
            // /usr/bin/true is a multi-architecture binary on macOS.
            let products = root.appendingPathComponent(".build/apple/Products/Release", isDirectory: true)
            try products.createFolder()
            try FileManager.default.copyItem(at: URL(fileURLWithPath: "/usr/bin/true"), to: products.appendingPathComponent("tool"))
            try root.appendingPathComponent("LICENSE").createFile(contents: "MIT")

            let generator = ArtifactBundleGen(
                version: "1.0.0", name: "tool", buildFolderName: ".build", config: .release,
                includeResourcePaths: ["LICENSE"], workingDirectory: root
            )
            let zip = try await generator.generate()

            #expect(zip.exists)
            #expect(!root.appendingPathComponent("tool.artifactbundle").exists)
            #expect(try await entries(of: zip) == [
                "tool.artifactbundle/",
                "tool.artifactbundle/info.json",
                "tool.artifactbundle/tool-1.0.0-macosx/",
                "tool.artifactbundle/tool-1.0.0-macosx/bin/",
                "tool.artifactbundle/tool-1.0.0-macosx/bin/LICENSE",
                "tool.artifactbundle/tool-1.0.0-macosx/bin/tool",
            ])

            let unzipped = root.appendingPathComponent("unzipped", isDirectory: true)
            try await SubprocessCommandRunner().runChecked("/usr/bin/unzip", arguments: ["-q", zip.path, "-d", unzipped.path])
            let info = try JSONDecoder().decode(
                ArtifactBundle.self,
                from: Data(contentsOf: unzipped.appendingPathComponent("tool.artifactbundle/info.json"))
            )
            let triples = try #require(info.artifacts["tool"]?.variants.first?.supportedTriples)
            #expect(!triples.isEmpty)
            #expect(triples.allSatisfy { $0.hasSuffix("-apple-macosx") })
            #expect(FileManager.default.isExecutableFile(atPath: unzipped.appendingPathComponent("tool.artifactbundle/tool-1.0.0-macosx/bin/tool").path))
        }
    }

    @Test func tripleBuildWithRealZip() async throws {
        try await withTemporaryDirectory { root in
            try root.appendingPathComponent(".build/x86_64-unknown-linux-gnu/release/tool").createFile()

            let generator = ArtifactBundleGen(
                version: "1.0.0", name: "tool", buildFolderName: ".build", config: .release,
                includeResourcePaths: [], workingDirectory: root
            )
            let zip = try await generator.generate()

            #expect(try await entries(of: zip) == [
                "tool.artifactbundle/",
                "tool.artifactbundle/info.json",
                "tool.artifactbundle/x86_64-unknown-linux-gnu/",
                "tool.artifactbundle/x86_64-unknown-linux-gnu/bin/",
                "tool.artifactbundle/x86_64-unknown-linux-gnu/bin/tool",
            ])
        }
    }

    @Test func regeneratingDropsFilesThatAreGone() async throws {
        try await withTemporaryDirectory { root in
            try root.appendingPathComponent(".build/x86_64-unknown-linux-gnu/release/tool").createFile()
            try root.appendingPathComponent(".build/arm64-unknown-linux-gnu/release/tool").createFile()
            let generator = ArtifactBundleGen(
                version: "1.0.0", name: "tool", buildFolderName: ".build", config: .release,
                includeResourcePaths: [], workingDirectory: root
            )
            try await generator.generate()

            try FileManager.default.removeItem(at: root.appendingPathComponent(".build/arm64-unknown-linux-gnu"))
            let zip = try await generator.generate()

            #expect(try await entries(of: zip).allSatisfy { !$0.contains("arm64") })
        }
    }
}
