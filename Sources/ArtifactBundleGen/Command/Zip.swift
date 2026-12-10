import Foundation

/// Archives a folder with `zip`.
struct Zip: Sendable {
    static let executablePath = "/usr/bin/zip"

    var runner: any CommandRunner

    /// Zips `folder` into `<folder>.zip` next to it, with the folder itself at the top of the archive.
    ///
    /// - Returns: The URL of the zip file.
    @discardableResult
    func archive(folder: URL) async throws -> URL {
        let parent = folder.deletingLastPathComponent()
        let folderName = folder.lastPathComponent
        let zipName = "\(folderName).zip"
        // -FS keeps an existing zip in sync with the folder (dropping files that are gone), -r recurses, -q is quiet.
        try await runner.runChecked(
            Self.executablePath,
            arguments: ["-FSrq", zipName, folderName],
            workingDirectory: parent
        )
        return parent.appendingPathComponent(zipName)
    }
}
