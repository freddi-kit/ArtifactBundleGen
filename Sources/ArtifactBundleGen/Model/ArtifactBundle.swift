import Foundation

/// The contents of an artifact bundle's `info.json`.
///
/// See [SE-0305](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0305-swiftpm-binary-target-improvements.md).
struct ArtifactBundle: Codable, Equatable, Sendable {
    var schemaVersion: String
    var artifacts: [String: Artifact]
}

struct Artifact: Codable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable {
        case executable
    }

    var version: String
    var type: Kind
    var variants: [Variant]
}

struct Variant: Codable, Equatable, Sendable {
    /// Path of the executable, relative to the root of the artifact bundle.
    var path: String
    var supportedTriples: [String]
}

extension ArtifactBundle {
    static let schemaVersion = "1.0"

    /// Encodes the bundle as the pretty-printed JSON that goes in `info.json`.
    ///
    /// Keys are sorted so that the same input always gives the same file.
    func infoJSON() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        var data = try encoder.encode(self)
        data.append(contentsOf: "\n".utf8)
        return data
    }
}
