import Foundation
import PackagePlugin

/// `swift package generate-artifact-bundle`: runs the `artifact-bundle-gen` tool in the package directory
/// with the arguments it was given.
@main
struct ArtifactBundleGenPluginCommand: CommandPlugin {
    func performCommand(context: PluginContext, arguments: [String]) async throws {
        let tool = try context.tool(named: "artifact-bundle-gen")
        let termination = try await run(
            tool.url,
            arguments: arguments,
            in: context.package.directoryURL
        )
        guard termination.reason == .exit, termination.status == 0 else {
            throw PluginError.toolFailed(status: termination.status)
        }
    }

    private struct Termination: Sendable {
        var reason: Process.TerminationReason
        var status: Int32
    }

    /// Runs the tool with the plugin's standard output and error, and waits for it to finish.
    private func run(_ executable: URL, arguments: [String], in directory: URL) async throws -> Termination {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.currentDirectoryURL = directory
        return try await withCheckedThrowingContinuation { continuation in
            process.terminationHandler = { process in
                continuation.resume(returning: Termination(reason: process.terminationReason, status: process.terminationStatus))
            }
            do {
                try process.run()
            } catch {
                process.terminationHandler = nil
                continuation.resume(throwing: error)
            }
        }
    }
}

enum PluginError: Error, CustomStringConvertible {
    case toolFailed(status: Int32)

    var description: String {
        switch self {
        case let .toolFailed(status): "artifact-bundle-gen failed (\(status))"
        }
    }
}
