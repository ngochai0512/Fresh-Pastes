import AppKit
import SwiftUI

/// Creates and owns the app's windows: main (Preferences), Guide and Cleaners.
/// Also drives the off-screen `--screenshot` capture path.
final class WindowManager: NSObject, NSWindowDelegate {
    private let model: AppModel

    private var mainWindow: NSWindow?
    private var guideWindow: NSWindow?
    private var cleanersWindow: NSWindow?

    private var screenshotTimer: Timer?

    init(model: AppModel) {
        self.model = model
        super.init()
    }

    // MARK: Main window

    func showMain(activate: Bool, orderFrontRegardless: Bool = false) {
        if mainWindow == nil {
            let window = makeWindow(
                title: "Preferences",
                size: Mechanics.mainWindowSize,
                rootView: MainWindowView(model: model)
            )
            mainWindow = window
        }

        guard let window = mainWindow else { return }
        present(window, activate: activate, orderFrontRegardless: orderFrontRegardless)
    }

    // MARK: Guide window

    func showGuide(activate: Bool, orderFrontRegardless: Bool = false) {
        if guideWindow == nil {
            let root = GuideView(model: model, onOpenPreferences: { [weak self] in
                self?.openPreferencesFromGuide()
            })
            let window = makeWindow(
                title: "Guide",
                size: Mechanics.guideWindowSize,
                rootView: root
            )
            guideWindow = window
        }
        guard let window = guideWindow else { return }
        present(window, activate: activate, orderFrontRegardless: orderFrontRegardless)
    }

    private func openPreferencesFromGuide() {
        guideWindow?.orderOut(nil)
        showMain(activate: true)
    }

    // MARK: Cleaners window

    func showCleaners(activate: Bool, orderFrontRegardless: Bool = false) {
        if cleanersWindow == nil {
            let window = makeWindow(
                title: "Cleaners",
                size: Mechanics.cleanersWindowSize,
                rootView: CleanersView(model: model)
            )
            cleanersWindow = window
        }
        guard let window = cleanersWindow else { return }
        present(window, activate: activate, orderFrontRegardless: orderFrontRegardless)
    }

    // MARK: Window helpers

    private func present(_ window: NSWindow, activate: Bool, orderFrontRegardless: Bool) {
        if activate {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
        } else if orderFrontRegardless {
            window.orderFrontRegardless()
        } else {
            window.makeKeyAndOrderFront(nil)
        }
    }

    private func makeWindow<Content: View>(title: String, size: CGSize, rootView: Content) -> NSWindow {
        let hosting = NSHostingController(rootView: rootView)
        // Keep SwiftUI's ideal size from overriding the fixed window size.
        hosting.sizingOptions = []

        let window = NSWindow(contentViewController: hosting)
        window.title = title
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.delegate = self
        window.setContentSize(size)
        window.center()
        return window
    }

    // MARK: NSWindowDelegate

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        sender.orderOut(nil)
        return false
    }

    // MARK: Geometry diagnostics (only when FRESHPASTES_DEBUG_WINDOWS=1)

    func debugGeometry(label: String = "window") {
        guard ProcessInfo.processInfo.environment["FRESHPASTES_DEBUG_WINDOWS"] == "1" else { return }
        let entries: [(String, NSWindow?)] = [
            ("main", mainWindow), ("guide", guideWindow), ("cleaners", cleanersWindow)
        ]
        for (name, window) in entries {
            guard let window else { continue }
            let frame = window.frame
            let content = window.contentView
            let superview = content?.superview
            let line = String(
                format: "[%@] %@ frame=(%.1f,%.1f %.1fx%.1f) content=(%.1f,%.1fx%.1f) super=%@ (%.1f,%.1fx%.1f)\n",
                label, name, frame.origin.x, frame.origin.y, frame.size.width, frame.size.height,
                content?.frame.origin.x ?? -1, content?.frame.size.width ?? -1, content?.frame.size.height ?? -1,
                superview.map { String(describing: type(of: $0)) } ?? "nil",
                superview?.frame.origin.x ?? -1, superview?.frame.size.width ?? -1, superview?.frame.size.height ?? -1
            )
            fputs(line, stderr)
        }
    }

    // MARK: Screenshot mode

    /// Waits for about 120 display ticks (~2 s at 60 Hz), keeps the window drawing even
    /// though the app never activates, renders the full window frame (title bar +
    /// content) and writes a PNG.
    func captureMainWindow(afterFrames frames: Int, to url: URL, completion: @escaping (Bool, String?) -> Void) {
        capture(window: mainWindow, afterFrames: frames, to: url, completion: completion)
    }

    func captureGuideWindow(afterFrames frames: Int, to url: URL, completion: @escaping (Bool, String?) -> Void) {
        capture(window: guideWindow, afterFrames: frames, to: url, completion: completion)
    }

    func captureCleanersWindow(afterFrames frames: Int, to url: URL, completion: @escaping (Bool, String?) -> Void) {
        capture(window: cleanersWindow, afterFrames: frames, to: url, completion: completion)
    }

    private func capture(window targetWindow: NSWindow?, afterFrames frames: Int, to url: URL, completion: @escaping (Bool, String?) -> Void) {
        guard let window = targetWindow else {
            completion(false, "The requested window was not created")
            return
        }

        var tickCount = 0
        var finished = false

        let finish: (Bool, String?) -> Void = { [weak self] ok, message in
            guard !finished else { return }
            finished = true
            self?.screenshotTimer?.invalidate()
            self?.screenshotTimer = nil
            completion(ok, message)
        }

        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] timer in
            guard let self else {
                timer.invalidate()
                finish(false, "Window disappeared before capture")
                return
            }
            tickCount += 1
            window.displayIfNeeded()
            window.contentView?.needsDisplay = true
            window.contentView?.displayIfNeeded()

            if tickCount >= frames {
                timer.invalidate()
                self.screenshotTimer = nil
                self.debugGeometry(label: "before-capture")
                let result = Self.writeWindowPNG(window: window, to: url)
                finish(result.0, result.1)
            }
        }
        timer.tolerance = 0.002
        RunLoop.main.add(timer, forMode: .common)
        screenshotTimer = timer

        // Safety net if display ticks are throttled by the environment.
        let fallbackDelay = max(3.2, Double(frames) / 60.0 + 1.5)
        DispatchQueue.main.asyncAfter(deadline: .now() + fallbackDelay) { [weak self] in
            guard !finished, let self else { return }
            self.screenshotTimer?.invalidate()
            self.screenshotTimer = nil
            let result = Self.writeWindowPNG(window: window, to: url)
            finish(result.0, result.1)
        }
    }

    static func writeWindowPNG(window: NSWindow, to url: URL) -> (Bool, String?) {
        window.displayIfNeeded()
        let target: NSView
        if let frameView = window.contentView?.superview {
            target = frameView
        } else if let content = window.contentView {
            target = content
        } else {
            return (false, "Window has no view to capture")
        }

        target.layoutSubtreeIfNeeded()
        target.displayIfNeeded()
        let bounds = target.bounds
        guard bounds.width > 1, bounds.height > 1 else {
            return (false, "Window bounds are empty")
        }
        guard let rep = target.bitmapImageRepForCachingDisplay(in: bounds) else {
            return (false, "Could not allocate a bitmap for the window")
        }
        target.cacheDisplay(in: bounds, to: rep)

        guard let png = rep.representation(using: .png, properties: [:]), !png.isEmpty else {
            return (false, "Could not encode the window PNG")
        }

        do {
            let directory = url.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try png.write(to: url, options: .atomic)
            return (true, nil)
        } catch {
            return (false, error.localizedDescription)
        }
    }
}
