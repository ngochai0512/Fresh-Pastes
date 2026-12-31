import AppKit

/// Application entry point. Runs a lightweight AppKit menu-bar utility with
/// fixed-size windows and no SwiftUI runtime.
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
