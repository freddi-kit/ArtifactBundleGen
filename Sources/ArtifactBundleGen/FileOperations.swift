import Foundation

/// File system operations that report failures as ``ArtifactBundleGenError``.
struct FileOperations: Sendable {
    private var fileManager: FileManager { .default }

    func exists(_ url: URL) -> Bool {
        fileManager.fileExists(atPath: url.path)
    }

    func createFolder(_ url: URL) throws {
        do {
            try fileManager.createDirectory(at: url, withIntermediateDirectories: true)
        } catch {
            throw ArtifactBundleGenError.folderCreationFailure(path: url.path, error: error)
        }
    }

    func copy(_ origin: URL, to destination: URL) throws {
        do {
            try fileManager.copyItem(at: origin, to: destination)
        } catch {
            throw ArtifactBundleGenError.fileCopyFailure(origin: origin.path, destination: destination.path, error: error)
        }
    }

    func write(_ data: Data, to url: URL) throws {
        do {
            try data.write(to: url, options: .atomic)
        } catch {
            throw ArtifactBundleGenError.fileWriteFailure(path: url.path, error: error)
        }
    }

    func remove(_ url: URL) throws {
        do {
            try fileManager.removeItem(at: url)
        } catch {
            throw ArtifactBundleGenError.cleanFailure(path: url.path, error: error)
        }
    }

    func removeIfExists(_ url: URL) throws {
        if exists(url) {
            try remove(url)
        }
    }

    /// Names of the resource bundles (`*.bundle`) directly inside `folder`, sorted.
    func resourceBundleNames(in folder: URL) throws -> [String] {
        let names: [String]
        do {
            names = try fileManager.contentsOfDirectory(atPath: folder.path)
        } catch {
            throw ArtifactBundleGenError.folderReadFailure(path: folder.path, error: error)
        }
        return names.filter { $0.hasSuffix(".bundle") }.sorted()
    }
}
