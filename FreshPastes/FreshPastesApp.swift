import AppKit

/// Application entry point. Hosts the SwiftUI interface in AppKit windows so
/// Fresh Pastes can run as a menu-bar utility with fixed-size windows.
@main
struct FreshPastesApp {
    private static var retainedDelegate: AppDelegate?

    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        retainedDelegate = delegate
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}
