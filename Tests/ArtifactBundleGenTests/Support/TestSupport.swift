@testable import ArtifactBundleGen
import Foundation
import Testing

/// Runs `body` with a new empty folder that is removed afterwards.
func withTemporaryDirectory<T>(_ body: (URL) async throws -> T) async throws -> T {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("ArtifactBundleGenTests-\(UUID().uuidString)", isDirectory: true)
        .resolvingSymlinksInPath()
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: url) }
    return try await body(url)
}

extension URL {
    /// Writes a small file at this URL, creating the folders above it.
    func createFile(contents: String = "#!/bin/sh\n") throws {
        try FileManager.default.createDirectory(at: deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(contents.utf8).write(to: self)
    }

    func createFolder() throws {
        try FileManager.default.createDirectory(at: self, withIntermediateDirectories: true)
    }

    var exists: Bool { FileManager.default.fileExists(atPath: path) }

    var isDirectory: Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    func read() throws -> String {
        try String(contentsOf: self, encoding: .utf8)
    }

    /// Paths of every file and folder below this folder, relative to it and sorted.
    func tree() throws -> [String] {
        let root = resolvingSymlinksInPath().path
        guard let enumerator = FileManager.default.enumerator(atPath: root) else { return [] }
        return enumerator.compactMap { $0 as? String }.sorted()
    }
}

/// One call made to a ``FakeCommandRunner``.
struct Invocation: Equatable, Sendable {
    var executable: String
    var arguments: [String]
    var workingDirectory: URL?
}

/// Keeps the calls a ``FakeCommandRunner`` received.
actor InvocationLog {
    private(set) var invocations: [Invocation] = []

    func append(_ invocation: Invocation) {
        invocations.append(invocation)
    }
}

/// A command runner that answers with a closure instead of running anything.
struct FakeCommandRunner: CommandRunner {
    let log = InvocationLog()
    let handler: @Sendable (Invocation) async throws -> CommandOutput

    init(handler: @escaping @Sendable (Invocation) async throws -> CommandOutput) {
        self.handler = handler
    }

    func run(_ executable: String, arguments: [String], workingDirectory: URL?) async throws -> CommandOutput {
        let invocation = Invocation(executable: executable, arguments: arguments, workingDirectory: workingDirectory)
        await log.append(invocation)
        return try await handler(invocation)
    }

    var invocations: [Invocation] {
        get async { await log.invocations }
    }
}

extension CommandOutput {
    static func success(_ standardOutput: String = "") -> CommandOutput {
        CommandOutput(termination: .exited(0), standardOutput: standardOutput, standardError: "")
    }

    static func failure(_ code: Int32, standardError: String = "") -> CommandOutput {
        CommandOutput(termination: .exited(code), standardOutput: "", standardError: standardError)
    }
}

struct FakeLaunchError: Error, Equatable {}

/// Stands in for `lipo` and `zip`.
///
/// `lipo -archs` answers with `architectures`. `zip` copies the bundle folder to `snapshot`
/// (the generator deletes the folder after zipping) and writes an empty zip file, so tests can look at
/// what would have been archived.
func makeToolRunner(
    architectures: String = "x86_64 arm64\n",
    snapshot: URL? = nil,
    zipResult: CommandOutput = .success()
) -> FakeCommandRunner {
    FakeCommandRunner { invocation in
        switch invocation.executable {
        case Lipo.executablePath:
            return .success(architectures)
        case Zip.executablePath:
            guard zipResult.termination.isSuccess else { return zipResult }
            let directory = try #require(invocation.workingDirectory)
            let zipName = invocation.arguments[1]
            let folderName = invocation.arguments[2]
            if let snapshot {
                try FileManager.default.copyItem(at: directory.appendingPathComponent(folderName), to: snapshot)
            }
            try Data().write(to: directory.appendingPathComponent(zipName))
            return zipResult
        default:
            Issue.record("Unexpected command \(invocation.executable)")
            return .failure(127)
        }
    }
}
