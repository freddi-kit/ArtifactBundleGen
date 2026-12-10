import Foundation

/// Reads the architectures of a binary with `lipo -archs`.
struct Lipo: Sendable {
    static let executablePath = "/usr/bin/lipo"

    var runner: any CommandRunner

    func architectures(of binary: URL) async throws -> [String] {
        let output = try await runner.runChecked(Self.executablePath, arguments: ["-archs", binary.path])
        let architectures = Self.parseArchitectures(output.standardOutput)
        guard !architectures.isEmpty else {
            throw ArtifactBundleGenError.lipoEmptyResult(path: binary.path)
        }
        return architectures
    }

    /// Splits the output of `lipo -archs` (such as `"x86_64 arm64\n"`) into architectures.
    static func parseArchitectures(_ output: String) -> [String] {
        output.split(whereSeparator: \.isWhitespace).map(String.init)
    }
}
