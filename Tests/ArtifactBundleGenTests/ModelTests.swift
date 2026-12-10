@testable import ArtifactBundleGen
import Foundation
import Testing

@Suite("Triple")
struct TripleTests {
    @Test func supportedTriplesAreEveryCombination() {
        #expect(Triple.supported.count == Triple.CPU.allCases.count * Triple.Vendor.allCases.count * Triple.OS.allCases.count)
        #expect(Set(Triple.supported).count == Triple.supported.count)
    }

    @Test(arguments: [
        "x86_64-apple-macosx",
        "arm64-apple-macosx",
        "x86_64-unknown-linux-gnu",
        "arm64-unknown-linux-gnu",
        "x86_64-unknown-windows",
    ])
    func supportedTriplesInclude(_ triple: String) {
        #expect(Triple.supported.map(\.description).contains(triple))
    }

    @Test func description() {
        #expect(Triple(cpu: .arm64, vendor: .unknown, os: .linuxGNU).description == "arm64-unknown-linux-gnu")
    }

    @Test(arguments: [("arm64", "arm64-apple-macosx"), ("x86_64", "x86_64-apple-macosx"), ("arm64e", "arm64e-apple-macosx")])
    func macOSTriple(architecture: String, expected: String) {
        #expect(Triple.macOSTriple(forArchitecture: architecture) == expected)
    }
}

@Suite("Config")
struct ConfigTests {
    @Test(arguments: [(Config.debug, "debug", "Debug"), (.release, "release", "Release")])
    func names(config: Config, rawValue: String, productsFolderName: String) {
        #expect(config.rawValue == rawValue)
        #expect(config.productsFolderName == productsFolderName)
        #expect(Config(rawValue: rawValue) == config)
    }

    @Test(arguments: ["Debug", "RELEASE", "", "profile"])
    func rejectsUnknownNames(_ rawValue: String) {
        #expect(Config(rawValue: rawValue) == nil)
    }
}

@Suite("BuildLayout")
struct BuildLayoutTests {
    @Test func defaultUniversalFoldersCoverBeforeAndAfterSwift6_4() {
        let layout = BuildLayout(buildFolder: ".build", config: .release)
        #expect(layout.universalBinaryFolderCandidates == [
            ".build/apple/Products/Release",
            ".build/out/Products/Release",
        ])
    }

    @Test func universalFoldersFollowConfigAndBuildFolder() {
        let layout = BuildLayout(buildFolder: "/tmp/build", config: .debug)
        #expect(layout.universalBinaryFolderCandidates == [
            "/tmp/build/apple/Products/Debug",
            "/tmp/build/out/Products/Debug",
        ])
    }

    @Test func givenUniversalFolderReplacesTheDefaults() {
        let layout = BuildLayout(buildFolder: ".build", config: .release, universalBinaryFolder: "custom/bin")
        #expect(layout.universalBinaryFolderCandidates == ["custom/bin"])
    }

    @Test func tripleFolderUsesLowercaseConfig() {
        let layout = BuildLayout(buildFolder: ".build", config: .release)
        let triple = Triple(cpu: .x86_64, vendor: .unknown, os: .linuxGNU)
        #expect(layout.tripleFolder(for: triple) == ".build/x86_64-unknown-linux-gnu/release")
    }

    @Test func searchedFoldersListUniversalFoldersFirstThenEveryTriple() {
        let layout = BuildLayout(buildFolder: ".build", config: .debug)
        #expect(layout.searchedFolders.count == 2 + Triple.supported.count)
        #expect(Array(layout.searchedFolders.prefix(2)) == layout.universalBinaryFolderCandidates)
        #expect(layout.searchedFolders.contains(".build/arm64-apple-macosx/debug"))
    }
}

@Suite("ArtifactBundle")
struct ArtifactBundleTests {
    let bundle = ArtifactBundle(
        schemaVersion: ArtifactBundle.schemaVersion,
        artifacts: [
            "tool": Artifact(
                version: "1.2.3",
                type: .executable,
                variants: [
                    Variant(path: "tool-1.2.3-macosx/bin/tool", supportedTriples: ["x86_64-apple-macosx", "arm64-apple-macosx"]),
                    Variant(path: "x86_64-unknown-linux-gnu/bin/tool", supportedTriples: ["x86_64-unknown-linux-gnu"]),
                ]
            ),
        ]
    )

    @Test func infoJSONRoundTrips() throws {
        let decoded = try JSONDecoder().decode(ArtifactBundle.self, from: bundle.infoJSON())
        #expect(decoded == bundle)
    }

    @Test func infoJSONHasTheSchemaSwiftPMReads() throws {
        let object = try #require(JSONSerialization.jsonObject(with: bundle.infoJSON()) as? [String: Any])
        #expect(object["schemaVersion"] as? String == "1.0")
        let artifacts = try #require(object["artifacts"] as? [String: Any])
        let tool = try #require(artifacts["tool"] as? [String: Any])
        #expect(tool["type"] as? String == "executable")
        #expect(tool["version"] as? String == "1.2.3")
        let variants = try #require(tool["variants"] as? [[String: Any]])
        #expect(variants.map { $0["path"] as? String } == ["tool-1.2.3-macosx/bin/tool", "x86_64-unknown-linux-gnu/bin/tool"])
        #expect(variants.first?["supportedTriples"] as? [String] == ["x86_64-apple-macosx", "arm64-apple-macosx"])
    }

    @Test func infoJSONDoesNotEscapeSlashes() throws {
        let json = try #require(String(data: bundle.infoJSON(), encoding: .utf8))
        #expect(!json.contains("\\/"))
        #expect(json.contains("tool-1.2.3-macosx/bin/tool"))
    }

    @Test func infoJSONKeepsBackslashesInValues() throws {
        // Older versions removed every backslash from the JSON, which broke values that contain one.
        let withBackslash = ArtifactBundle(
            schemaVersion: "1.0",
            artifacts: ["tool": Artifact(version: #"1.0\beta"#, type: .executable, variants: [])]
        )
        let decoded = try JSONDecoder().decode(ArtifactBundle.self, from: withBackslash.infoJSON())
        #expect(decoded.artifacts["tool"]?.version == #"1.0\beta"#)
    }

    @Test func infoJSONIsStable() throws {
        #expect(try bundle.infoJSON() == bundle.infoJSON())
        let json = try #require(String(data: bundle.infoJSON(), encoding: .utf8))
        #expect(json.hasSuffix("}\n"))
        #expect(json.range(of: "artifacts")!.lowerBound < json.range(of: "schemaVersion")!.lowerBound)
    }
}
