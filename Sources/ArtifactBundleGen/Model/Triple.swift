/// A target triple such as `arm64-apple-macosx`.
struct Triple: Hashable, Sendable, CustomStringConvertible {
    enum CPU: String, CaseIterable, Sendable {
        case x86_64
        case arm64
    }

    enum Vendor: String, CaseIterable, Sendable {
        case apple
        case unknown
    }

    enum OS: String, CaseIterable, Sendable {
        case macosx
        case linuxGNU = "linux-gnu"
        case windows
    }

    var cpu: CPU
    var vendor: Vendor
    var os: OS

    var description: String {
        "\(cpu.rawValue)-\(vendor.rawValue)-\(os.rawValue)"
    }

    /// Every triple whose build folder (`.build/<triple>/<config>`) is searched.
    static let supported: [Triple] = CPU.allCases.flatMap { cpu in
        Vendor.allCases.flatMap { vendor in
            OS.allCases.map { os in Triple(cpu: cpu, vendor: vendor, os: os) }
        }
    }

    /// The triple a macOS slice reported by `lipo -archs` runs on.
    static func macOSTriple(forArchitecture architecture: String) -> String {
        "\(architecture)-apple-macosx"
    }
}
