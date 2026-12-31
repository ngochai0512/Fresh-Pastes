import Foundation

/// Product metadata shown in the Guide window.
enum AppInfo {
    static let name = "Fresh Pastes"

    /// Marketing version from the bundle, falling back to the package version.
    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    /// Current calendar year for the copyright line.
    static var currentYear: Int {
        Calendar.current.component(.year, from: Date())
    }

    static var copyright: String {
        "© \(currentYear) \(name)"
    }
}
