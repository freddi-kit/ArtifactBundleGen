import Foundation

public enum ArtifactBundleGenError: LocalizedError, CustomStringConvertible {
    case folderCreationFailure(path: String, error: any Error)
    case folderReadFailure(path: String, error: any Error)
    case fileCopyFailure(origin: String, destination: String, error: any Error)
    case fileWriteFailure(path: String, error: any Error)
    case cleanFailure(path: String, error: any Error)

    /// A file given with `--include-resource-path` does not exist.
    case resourceNotFound(path: String)
    /// No built executable was found in any of the searched folders.
    case noExecutableFound(name: String, searchedPaths: [String])

    /// A command (`lipo`, `zip`) could not be started.
    case commandLaunchFailure(command: String, error: any Error)
    /// A command ran but did not succeed.
    case commandFailure(command: String, termination: CommandTermination, standardError: String)
    /// `lipo -archs` succeeded but printed no architecture.
    case lipoEmptyResult(path: String)

    public var description: String { errorDescription ?? "Unexpected error" }

    public var errorDescription: String? {
        switch self {
        case let .folderCreationFailure(path, error):
            "Failed to create folder \"\(path)\": \(error.localizedDescription)"
        case let .folderReadFailure(path, error):
            "Failed to read folder \"\(path)\": \(error.localizedDescription)"
        case let .fileCopyFailure(origin, destination, error):
            "Failed to copy \"\(origin)\" to \"\(destination)\": \(error.localizedDescription)"
        case let .fileWriteFailure(path, error):
            "Failed to write \"\(path)\": \(error.localizedDescription)"
        case let .cleanFailure(path, error):
            "Failed to remove \"\(path)\": \(error.localizedDescription)"
        case let .resourceNotFound(path):
            "Resource \"\(path)\" given with --include-resource-path does not exist"
        case let .noExecutableFound(name, searchedPaths):
            "Could not find a built executable named \"\(name)\". Build it first, or pass its folder with --universal-binary-folder. Searched:\n"
                + searchedPaths.map { "  \($0)" }.joined(separator: "\n")
        case let .commandLaunchFailure(command, error):
            "Failed to run \(command): \(error.localizedDescription)"
        case let .commandFailure(command, termination, standardError):
            "\(command) failed (\(termination))"
                + (standardError.isEmpty ? "" : ": \(standardError.trimmingCharacters(in: .whitespacesAndNewlines))")
        case let .lipoEmptyResult(path):
            "lipo reported no architecture for \"\(path)\""
        }
    }
}
