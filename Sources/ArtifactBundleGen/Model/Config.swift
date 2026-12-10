/// The build configuration the executable was built with (`swift build -c <config>`).
public enum Config: String, CaseIterable, Sendable {
    case debug
    case release

    /// The capitalized name SwiftPM uses for multi-architecture builds,
    /// as in `.build/apple/Products/Release`.
    var productsFolderName: String {
        switch self {
        case .debug: "Debug"
        case .release: "Release"
        }
    }
}
