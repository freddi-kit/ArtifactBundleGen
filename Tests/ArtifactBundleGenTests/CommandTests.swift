@testable import ArtifactBundleGen
import Foundation
import Testing

@Suite("CommandRunner.runChecked")
struct RunCheckedTests {
    @Test func returnsOutputOnSuccess() async throws {
        let runner = FakeCommandRunner { _ in .success("ok\n") }
        let output = try await runner.runChecked("/usr/bin/tool", arguments: ["a"])
        #expect(output.standardOutput == "ok\n")
        #expect(await runner.invocations == [Invocation(executable: "/usr/bin/tool", arguments: ["a"], workingDirectory: nil)])
    }

    @Test func throwsCommandFailureWithStandardError() async throws {
        let runner = FakeCommandRunner { _ in .failure(2, standardError: "bad things\n") }
        let error = await #expect(throws: ArtifactBundleGenError.self) {
            try await runner.runChecked("/usr/bin/tool", arguments: [])
        }
        guard case let .commandFailure(command, termination, standardError) = error else {
            Issue.record("Unexpected error \(String(describing: error))")
            return
        }
        #expect(command == "tool")
        #expect(termination == .exited(2))
        #expect(standardError == "bad things\n")
    }

    @Test func treatsSignalsAsFailure() async throws {
        let runner = FakeCommandRunner { _ in CommandOutput(termination: .signaled(9), standardOutput: "", standardError: "") }
        let error = await #expect(throws: ArtifactBundleGenError.self) {
            try await runner.runChecked("/usr/bin/tool", arguments: [])
        }
        #expect(error?.description == "tool failed (signal 9)")
    }

    @Test func wrapsLaunchErrors() async throws {
        let runner = FakeCommandRunner { _ in throw FakeLaunchError() }
        let error = await #expect(throws: ArtifactBundleGenError.self) {
            try await runner.runChecked("/usr/bin/tool", arguments: [])
        }
        guard case let .commandLaunchFailure(command, underlying) = error else {
            Issue.record("Unexpected error \(String(describing: error))")
            return
        }
        #expect(command == "tool")
        #expect(underlying is FakeLaunchError)
    }
}

@Suite("CommandTermination")
struct CommandTerminationTests {
    @Test(arguments: [
        (CommandTermination.exited(0), true),
        (.exited(1), false),
        (.exited(-1), false),
        (.signaled(0), false),
        (.signaled(15), false),
    ])
    func isSuccess(termination: CommandTermination, expected: Bool) {
        #expect(termination.isSuccess == expected)
    }

    @Test func description() {
        #expect(CommandTermination.exited(3).description == "exit code 3")
        #expect(CommandTermination.signaled(15).description == "signal 15")
    }
}

@Suite("Lipo")
struct LipoTests {
    @Test(arguments: [
        ("x86_64 arm64\n", ["x86_64", "arm64"]),
        ("arm64\n", ["arm64"]),
        ("  x86_64\tarm64  arm64e \n\n", ["x86_64", "arm64", "arm64e"]),
        ("", []),
        (" \n", []),
    ])
    func parseArchitectures(output: String, expected: [String]) {
        #expect(Lipo.parseArchitectures(output) == expected)
    }

    @Test func runsLipoArchs() async throws {
        let runner = FakeCommandRunner { _ in .success("x86_64 arm64\n") }
        let architectures = try await Lipo(runner: runner).architectures(of: URL(fileURLWithPath: "/path/to/tool"))
        #expect(architectures == ["x86_64", "arm64"])
        #expect(await runner.invocations == [
            Invocation(executable: "/usr/bin/lipo", arguments: ["-archs", "/path/to/tool"], workingDirectory: nil),
        ])
    }

    @Test func throwsOnEmptyOutput() async throws {
        let runner = FakeCommandRunner { _ in .success("\n") }
        let error = await #expect(throws: ArtifactBundleGenError.self) {
            try await Lipo(runner: runner).architectures(of: URL(fileURLWithPath: "/path/to/tool"))
        }
        guard case let .lipoEmptyResult(path) = error else {
            Issue.record("Unexpected error \(String(describing: error))")
            return
        }
        #expect(path == "/path/to/tool")
    }

    @Test func throwsWhenLipoFails() async throws {
        let runner = FakeCommandRunner { _ in .failure(1, standardError: "fatal error: not a Mach-O file") }
        let error = await #expect(throws: ArtifactBundleGenError.self) {
            try await Lipo(runner: runner).architectures(of: URL(fileURLWithPath: "/path/to/tool"))
        }
        #expect(error?.description == "lipo failed (exit code 1): fatal error: not a Mach-O file")
    }
}

@Suite("Zip")
struct ZipTests {
    @Test func zipsTheFolderFromItsParent() async throws {
        let runner = FakeCommandRunner { _ in .success() }
        let folder = URL(fileURLWithPath: "/work/tool.artifactbundle", isDirectory: true)
        let zip = try await Zip(runner: runner).archive(folder: folder)

        #expect(zip.path == "/work/tool.artifactbundle.zip")
        let invocations = await runner.invocations
        #expect(invocations.count == 1)
        #expect(invocations.first?.executable == "/usr/bin/zip")
        #expect(invocations.first?.arguments == ["-FSrq", "tool.artifactbundle.zip", "tool.artifactbundle"])
        #expect(invocations.first?.workingDirectory?.standardizedFileURL.path == "/work")
    }

    @Test func throwsWhenZipFails() async throws {
        let runner = FakeCommandRunner { _ in .failure(15, standardError: "zip error: Nothing to do!") }
        let error = await #expect(throws: ArtifactBundleGenError.self) {
            try await Zip(runner: runner).archive(folder: URL(fileURLWithPath: "/work/tool.artifactbundle"))
        }
        #expect(error?.description == "zip failed (exit code 15): zip error: Nothing to do!")
    }
}

@Suite("SubprocessCommandRunner")
struct SubprocessCommandRunnerTests {
    let runner = SubprocessCommandRunner()

    @Test func capturesStandardOutput() async throws {
        let output = try await runner.run("/bin/echo", arguments: ["hello", "world"], workingDirectory: nil)
        #expect(output == CommandOutput(termination: .exited(0), standardOutput: "hello world\n", standardError: ""))
    }

    @Test func capturesStandardErrorAndExitCode() async throws {
        let output = try await runner.run("/bin/sh", arguments: ["-c", "echo oops >&2; exit 3"], workingDirectory: nil)
        #expect(output.termination == .exited(3))
        #expect(output.standardOutput == "")
        #expect(output.standardError == "oops\n")
    }

    @Test func reportsSignals() async throws {
        let output = try await runner.run("/bin/sh", arguments: ["-c", "kill -TERM $$"], workingDirectory: nil)
        #expect(output.termination == .signaled(15))
    }

    @Test func passesArgumentsVerbatim() async throws {
        let arguments = ["with space", "$HOME", "*", "quote'\""]
        let output = try await runner.run("/usr/bin/printf", arguments: ["%s\\n"] + arguments, workingDirectory: nil)
        #expect(output.standardOutput == arguments.map { "\($0)\n" }.joined())
    }

    @Test func runsInTheWorkingDirectory() async throws {
        try await withTemporaryDirectory { directory in
            let output = try await runner.run("/bin/pwd", arguments: ["-P"], workingDirectory: directory)
            let printed = URL(fileURLWithPath: output.standardOutput.trimmingCharacters(in: .newlines))
            // /var is a link to /private/var on macOS; compare both with links resolved the same way.
            #expect(printed.resolvingSymlinksInPath() == directory.resolvingSymlinksInPath())
        }
    }

    @Test func throwsWhenTheExecutableIsMissing() async throws {
        await #expect(throws: (any Error).self) {
            try await runner.run("/nonexistent/tool", arguments: [], workingDirectory: nil)
        }
    }
}

@Suite("ArtifactBundleGenError")
struct ArtifactBundleGenErrorTests {
    struct Underlying: LocalizedError {
        var errorDescription: String? { "underlying" }
    }

    @Test(arguments: [
        (ArtifactBundleGenError.folderCreationFailure(path: "/a", error: Underlying()), #"Failed to create folder "/a": underlying"#),
        (.folderReadFailure(path: "/a", error: Underlying()), #"Failed to read folder "/a": underlying"#),
        (.fileCopyFailure(origin: "/a", destination: "/b", error: Underlying()), #"Failed to copy "/a" to "/b": underlying"#),
        (.fileWriteFailure(path: "/a", error: Underlying()), #"Failed to write "/a": underlying"#),
        (.cleanFailure(path: "/a", error: Underlying()), #"Failed to remove "/a": underlying"#),
        (.resourceNotFound(path: "x.png"), #"Resource "x.png" given with --include-resource-path does not exist"#),
        (.commandLaunchFailure(command: "zip", error: Underlying()), "Failed to run zip: underlying"),
        (.commandFailure(command: "zip", termination: .exited(1), standardError: ""), "zip failed (exit code 1)"),
        (.commandFailure(command: "zip", termination: .exited(1), standardError: "  why\n"), "zip failed (exit code 1): why"),
        (.lipoEmptyResult(path: "/a"), #"lipo reported no architecture for "/a""#),
    ])
    func descriptions(error: ArtifactBundleGenError, expected: String) {
        #expect(error.description == expected)
        #expect(error.localizedDescription == expected)
    }

    @Test func noExecutableFoundListsSearchedPaths() {
        let error = ArtifactBundleGenError.noExecutableFound(name: "tool", searchedPaths: [".build/a", ".build/b"])
        #expect(error.description == """
            Could not find a built executable named "tool". Build it first, or pass its folder with --universal-binary-folder. Searched:
              .build/a
              .build/b
            """)
    }
}
