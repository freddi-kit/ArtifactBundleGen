import Foundation
import Subprocess

#if canImport(System)
import System
#else
import SystemPackage
#endif

/// How a command ended.
public enum CommandTermination: Hashable, Sendable, CustomStringConvertible {
    case exited(Int32)
    case signaled(Int32)

    public var isSuccess: Bool { self == .exited(0) }

    public var description: String {
        switch self {
        case let .exited(code): "exit code \(code)"
        case let .signaled(signal): "signal \(signal)"
        }
    }
}

/// What a finished command printed and how it ended.
struct CommandOutput: Equatable, Sendable {
    var termination: CommandTermination
    var standardOutput: String
    var standardError: String
}

/// Runs external commands. Abstracted so that tests can stand in for `lipo` and `zip`.
protocol CommandRunner: Sendable {
    func run(_ executable: String, arguments: [String], workingDirectory: URL?) async throws -> CommandOutput
}

extension CommandRunner {
    /// Runs a command and throws unless it exits with 0.
    @discardableResult
    func runChecked(_ executable: String, arguments: [String], workingDirectory: URL? = nil) async throws -> CommandOutput {
        let commandName = URL(fileURLWithPath: executable).lastPathComponent
        let output: CommandOutput
        do {
            output = try await run(executable, arguments: arguments, workingDirectory: workingDirectory)
        } catch {
            throw ArtifactBundleGenError.commandLaunchFailure(command: commandName, error: error)
        }
        guard output.termination.isSuccess else {
            throw ArtifactBundleGenError.commandFailure(
                command: commandName,
                termination: output.termination,
                standardError: output.standardError
            )
        }
        return output
    }
}

/// Runs commands with [swift-subprocess](https://github.com/swiftlang/swift-subprocess).
struct SubprocessCommandRunner: CommandRunner {
    /// The most output kept from one stream of a command.
    static let outputLimit = 1024 * 1024

    func run(_ executable: String, arguments: [String], workingDirectory: URL?) async throws -> CommandOutput {
        let result = try await Subprocess.run(
            .path(FilePath(executable)),
            arguments: Arguments(arguments),
            workingDirectory: workingDirectory.map { FilePath($0.path) },
            output: .string(limit: Self.outputLimit),
            error: .string(limit: Self.outputLimit)
        )
        let termination: CommandTermination = switch result.terminationStatus {
        case let .exited(code): .exited(Int32(code))
        case let .signaled(signal): .signaled(Int32(signal))
        }
        return CommandOutput(
            termination: termination,
            standardOutput: result.standardOutput,
            standardError: result.standardError
        )
    }
}
