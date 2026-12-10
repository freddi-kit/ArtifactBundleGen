/// Where SwiftPM puts built products inside a build folder.
///
/// Paths are kept as written (relative to the working directory unless absolute),
/// so they can be shown to the user as they would type them.
struct BuildLayout: Equatable, Sendable {
    var buildFolder: String
    var config: Config
    /// A folder given by the user that holds the multi-architecture build, if any.
    var universalBinaryFolder: String?

    /// Folders that may hold a multi-architecture (`--arch arm64 --arch x86_64`) build, in the order they are searched.
    ///
    /// The location moved from `apple/Products` to `out/Products` in Swift 6.4.
    var universalBinaryFolderCandidates: [String] {
        if let universalBinaryFolder {
            return [universalBinaryFolder]
        }
        return [
            "\(buildFolder)/apple/Products/\(config.productsFolderName)",
            "\(buildFolder)/out/Products/\(config.productsFolderName)",
        ]
    }

    /// The folder holding a single-architecture build for `triple`, as in `.build/x86_64-unknown-linux-gnu/release`.
    func tripleFolder(for triple: Triple) -> String {
        "\(buildFolder)/\(triple)/\(config.rawValue)"
    }

    /// Every folder that is searched for a built executable.
    var searchedFolders: [String] {
        universalBinaryFolderCandidates + Triple.supported.map(tripleFolder(for:))
    }
}
