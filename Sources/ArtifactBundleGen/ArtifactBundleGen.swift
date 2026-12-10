import Foundation

/// Generates `<name>.artifactbundle.zip` from an executable built by SwiftPM.
///
/// It looks for the executable in two kinds of places under the build folder:
///
/// - a multi-architecture macOS build (`swift build --arch arm64 --arch x86_64`),
///   which becomes one variant whose triples come from `lipo -archs`;
/// - single-architecture builds in `<build-folder>/<triple>/<config>`,
///   each of which becomes a variant for that triple.
public struct ArtifactBundleGen: Sendable {
    public let version: String
    public let name: String
    public let buildFolderName: String
    public let config: Config
    public let includeResourcePaths: [String]
    public let universalBinaryFolderName: String?
    /// The folder relative paths are resolved against, and where the zip is written.
    public let workingDirectory: URL

    private let runner: any CommandRunner
    private let files = FileOperations()

    /// - Parameters:
    ///   - version: The version written to `info.json`.
    ///   - name: The name of the executable product, which is also the name of the artifact.
    ///   - buildFolderName: The build folder, `.build` by default in SwiftPM.
    ///   - config: The configuration the executable was built with.
    ///   - includeResourcePaths: Files or folders to place next to the executable in every variant.
    ///   - universalBinaryFolderName: The folder holding the multi-architecture build, when it is not in a default place.
    ///   - workingDirectory: The folder relative paths are resolved against, and where the zip is written.
    ///     Defaults to the current directory.
    public init(
        version: String,
        name: String,
        buildFolderName: String,
        config: Config,
        includeResourcePaths: [String],
        universalBinaryFolderName: String? = nil,
        workingDirectory: URL? = nil
    ) {
        self.init(
            version: version,
            name: name,
            buildFolderName: buildFolderName,
            config: config,
            includeResourcePaths: includeResourcePaths,
            universalBinaryFolderName: universalBinaryFolderName,
            workingDirectory: workingDirectory,
            runner: SubprocessCommandRunner()
        )
    }

    init(
        version: String,
        name: String,
        buildFolderName: String,
        config: Config,
        includeResourcePaths: [String],
        universalBinaryFolderName: String?,
        workingDirectory: URL?,
        runner: any CommandRunner
    ) {
        self.version = version
        self.name = name
        self.buildFolderName = buildFolderName
        self.config = config
        self.includeResourcePaths = includeResourcePaths
        self.universalBinaryFolderName = universalBinaryFolderName
        self.workingDirectory = workingDirectory ?? URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
        self.runner = runner
    }

    var layout: BuildLayout {
        BuildLayout(buildFolder: buildFolderName, config: config, universalBinaryFolder: universalBinaryFolderName)
    }

    /// The folder the bundle is assembled in before it is zipped.
    var bundleFolder: URL {
        workingDirectory.appendingPathComponent("\(name).artifactbundle", isDirectory: true)
    }

    /// Builds the artifact bundle and zips it.
    ///
    /// - Returns: The URL of `<name>.artifactbundle.zip`.
    @discardableResult
    public func generate() async throws -> URL {
        let resources = try resolveResources()

        try files.removeIfExists(bundleFolder)
        do {
            try files.createFolder(bundleFolder)

            var variants: [Variant] = []
            if let universalVariant = try await makeUniversalVariant(resources: resources) {
                variants.append(universalVariant)
            }
            variants += try makeTripleVariants(resources: resources)

            guard !variants.isEmpty else {
                throw ArtifactBundleGenError.noExecutableFound(name: name, searchedPaths: layout.searchedFolders)
            }

            let bundle = ArtifactBundle(
                schemaVersion: ArtifactBundle.schemaVersion,
                artifacts: [name: Artifact(version: version, type: .executable, variants: variants)]
            )
            try files.write(bundle.infoJSON(), to: bundleFolder.appendingPathComponent("info.json"))

            let zip = try await Zip(runner: runner).archive(folder: bundleFolder)
            try files.remove(bundleFolder)
            return zip
        } catch {
            try? files.removeIfExists(bundleFolder)
            throw error
        }
    }

    // MARK: - Steps

    private func resolve(_ path: String) -> URL {
        if path.hasPrefix("/") {
            return URL(fileURLWithPath: path)
        }
        return workingDirectory.appendingPathComponent(path)
    }

    private func resolveResources() throws -> [URL] {
        try includeResourcePaths.map { path in
            let url = resolve(path)
            guard files.exists(url) else {
                throw ArtifactBundleGenError.resourceNotFound(path: path)
            }
            return url
        }
    }

    /// The variant for a multi-architecture macOS build, if there is one.
    private func makeUniversalVariant(resources: [URL]) async throws -> Variant? {
        let productsFolder = layout.universalBinaryFolderCandidates
            .lazy
            .map(resolve)
            .first { files.exists($0.appendingPathComponent(name)) }
        guard let productsFolder else { return nil }

        let executable = productsFolder.appendingPathComponent(name)
        let architectures = try await Lipo(runner: runner).architectures(of: executable)

        let variantFolder = "\(name)-\(version)-macosx/bin"
        try copyPayload(executable: executable, productsFolder: productsFolder, resources: resources, into: variantFolder)

        return Variant(
            path: "\(variantFolder)/\(name)",
            supportedTriples: architectures.map(Triple.macOSTriple(forArchitecture:))
        )
    }

    /// One variant for every `<build-folder>/<triple>/<config>` that holds the executable.
    private func makeTripleVariants(resources: [URL]) throws -> [Variant] {
        try Triple.supported.compactMap { triple in
            let productsFolder = resolve(layout.tripleFolder(for: triple))
            let executable = productsFolder.appendingPathComponent(name)
            guard files.exists(executable) else { return nil }

            let variantFolder = "\(triple)/bin"
            try copyPayload(executable: executable, productsFolder: productsFolder, resources: resources, into: variantFolder)

            return Variant(path: "\(variantFolder)/\(name)", supportedTriples: [triple.description])
        }
    }

    /// Copies the executable, the resources and the resource bundles built next to it into `variantFolder` of the bundle.
    private func copyPayload(executable: URL, productsFolder: URL, resources: [URL], into variantFolder: String) throws {
        let destination = bundleFolder.appendingPathComponent(variantFolder, isDirectory: true)
        try files.createFolder(destination)

        try files.copy(executable, to: destination.appendingPathComponent(name))
        for resource in resources {
            try files.copy(resource, to: destination.appendingPathComponent(resource.lastPathComponent))
        }
        for bundleName in try files.resourceBundleNames(in: productsFolder) {
            try files.copy(productsFolder.appendingPathComponent(bundleName), to: destination.appendingPathComponent(bundleName))
        }
    }
}
