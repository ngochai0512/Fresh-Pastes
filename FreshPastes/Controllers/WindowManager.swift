import AppKit
import Darwin

/// Creates and owns the app's windows: the main window (General and Cleaners)
/// and the Guide. Also drives the off-screen `--screenshot` capture path.
final class WindowManager: NSObject, NSWindowDelegate {
    private let model: AppModel

    private var mainWindow: NSWindow?
    private var guideWindow: NSWindow?

    private var screenshotTimer: Timer?

    init(model: AppModel) {
        self.model = model
        super.init()
    }

    // MARK: Main window

    func showMain(activate: Bool, orderFrontRegardless: Bool = false) {
        if mainWindow == nil {
            let window = makeWindow(
                title: AppInfo.name,
                size: Mechanics.mainWindowSize,
                contentView: MainWindowView(model: model)
            )
            mainWindow = window
        }

        guard let window = mainWindow else { return }
        present(window, activate: activate, orderFrontRegardless: orderFrontRegardless)
    }

    // MARK: Guide window

    func showGuide(activate: Bool, orderFrontRegardless: Bool = false) {
        if guideWindow == nil {
            let content = GuideView(model: model, onOpenPreferences: { [weak self] in
                self?.openPreferencesFromGuide()
            })
            let window = makeWindow(
                title: "Guide",
                size: Mechanics.guideWindowSize,
                contentView: content
            )
            guideWindow = window
        }
        guard let window = guideWindow else { return }
        present(window, activate: activate, orderFrontRegardless: orderFrontRegardless)
    }

    private func openPreferencesFromGuide() {
        guideWindow?.close()
        guideWindow = nil
        showMain(activate: true)
    }

    // MARK: Window helpers

    private func present(_ window: NSWindow, activate: Bool, orderFrontRegardless: Bool) {
        if activate {
            // macOS 14 replaced activateIgnoringOtherApps: with cooperative activate().
            if #available(macOS 14.0, *) {
                NSApp.activate()
            } else {
                NSApp.activate(ignoringOtherApps: true)
            }
            window.makeKeyAndOrderFront(nil)
        } else if orderFrontRegardless {
            window.orderFrontRegardless()
        } else {
            window.makeKeyAndOrderFront(nil)
        }
    }

    private func makeWindow(title: String, size: CGSize, contentView: NSView) -> NSWindow {
        contentView.frame = NSRect(origin: .zero, size: size)
        contentView.autoresizingMask = [.width, .height]

        let controller = NSViewController()
        controller.view = contentView

        let window = NSWindow(contentViewController: controller)
        window.title = title
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.animationBehavior = .none
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.delegate = self
        window.setContentSize(size)
        window.center()
        return window
    }

    // MARK: NSWindowDelegate

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        // Let AppKit finish closing first; full teardown happens in windowWillClose.
        true
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }

        // Detach the content controller and drop our last reference so the
        // window, controller and view tree can all deallocate now.
        window.contentViewController = nil
        window.contentView = nil
        if window === mainWindow {
            mainWindow = nil
        }
        if window === guideWindow {
            guideWindow = nil
        }

        Self.releaseUnusedMemory()
        // AppKit may hold the closing window until the current event and the next
        // run-loop pass finish; release whatever that pass frees too.
        DispatchQueue.main.async {
            Self.releaseUnusedMemory()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            Self.releaseUnusedMemory()
        }
    }

    private static func releaseUnusedMemory() {
        autoreleasepool {}
        _ = malloc_zone_pressure_relief(nil, 0)
    }

    // MARK: Geometry diagnostics (only when FRESHPASTES_DEBUG_WINDOWS=1)

    func debugGeometry(label: String = "window") {
        guard ProcessInfo.processInfo.environment["FRESHPASTES_DEBUG_WINDOWS"] == "1" else { return }
        let entries: [(String, NSWindow?)] = [
            ("main", mainWindow), ("guide", guideWindow)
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
