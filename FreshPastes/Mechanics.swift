import Foundation
import CoreGraphics

/// Shared constants for cleaning behavior, preferences and window sizing.
enum Mechanics {
    // MARK: Cleaning

    /// How often the general pasteboard is polled while automatic cleaning is on.
    static let pollInterval: TimeInterval = 0.5

    /// Encoding used to decode and write plain-text pasteboard data.
    static let stringEncoding: String.Encoding = .utf8

    // MARK: Preferences

    /// How long the dock-icon toggle stays disabled after a change.
    static let dockCheckboxLockout: TimeInterval = 0.8

    /// Default values registered for the preferences domain.
    static let registeredDefaults: [String: Any] = [
        "autoClearEnabled": true,
        "showDockIcon": false
    ]

    // MARK: Window geometry

    /// Fixed content size of the main window.
    static let mainWindowSize = CGSize(width: 420, height: 220)

    /// Fixed content size of the Guide window.
    static let guideWindowSize = CGSize(width: 720, height: 460)

    /// Fixed content size of the Cleaners window.
    static let cleanersWindowSize = CGSize(width: 620, height: 420)
}
