import AppKit

struct LaunchOptions {
    var screenshotPath: String?
    var screen: String?
    var background = false
    var showWindow = false
    var showGuide = false

    static func parse(_ arguments: [String]) -> LaunchOptions {
        var options = LaunchOptions()
        var index = 0
        let args = Array(arguments.dropFirst())
        while index < args.count {
            let arg = args[index]
            if arg == "--screenshot" {
                if index + 1 < args.count {
                    options.screenshotPath = args[index + 1]
                    index += 2
                    continue
                }
            } else if arg.hasPrefix("--screenshot=") {
                options.screenshotPath = String(arg.dropFirst("--screenshot=".count))
            } else if arg == "--background" {
                options.background = true
            } else if arg == "--show-window" {
                options.showWindow = true
            } else if arg == "--guide" {
                options.showGuide = true
            } else if arg == "--screen", index + 1 < args.count {
                options.screen = args[index + 1]
                index += 2
                continue
            } else if arg.hasPrefix("--screen=") {
                options.screen = String(arg.dropFirst("--screen=".count))
            }
            index += 1
        }
        return options
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model = AppModel()
    private var windowManager: WindowManager!
    private var statusBar: StatusBarController!

    func applicationDidFinishLaunching(_ notification: Notification) {
        let options = LaunchOptions.parse(CommandLine.arguments)
        let screenshotMode = options.screenshotPath != nil

        windowManager = WindowManager(model: model)

        model.requestOpenCleaners = { [weak self] in
            self?.windowManager.showCleaners(activate: true)
        }
        model.requestOpenGuide = { [weak self] in
            self?.windowManager.showGuide(activate: true)
        }
        model.applyDockPolicy = { [weak self] show in
            self?.applyDockPolicy(show: show)
        }

        buildMainMenu()

        if screenshotMode {
            // Never become the active app and never take key focus while capturing.
            NSApp.setActivationPolicy(.accessory)
        } else {
            applyDockPolicy(show: model.showDockIcon)
        }

        statusBar = StatusBarController(model: model, target: self)
        model.startMonitoring()

        if let path = options.screenshotPath {
            runScreenshotMode(path: path, options: options)
            return
        }

        guard !options.background else { return }

        // A normal launch leaves only the menu-bar item visible. --show-window and
        // --guide are development flags that open a window immediately.
        if options.showWindow {
            windowManager.showMain(activate: true)
        }
        if options.showGuide {
            windowManager.showGuide(activate: true)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.stopMonitoring()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        windowManager?.showMain(activate: true)
        return true
    }

    // MARK: Screenshot mode

    private func runScreenshotMode(path: String, options: LaunchOptions) {
        let screen = (options.screen ?? "preferences").lowercased()
        let completion: (Bool, String?) -> Void = { ok, message in
            let url = Self.resolve(path: path)
            if ok {
                print("FreshPastes: saved screenshot to \(url.path)")
                fflush(stdout)
                exit(0)
            } else {
                fputs("FreshPastes: screenshot failed: \(message ?? "unknown error")\n", stderr)
                exit(1)
            }
        }

        switch screen {
        case "guide":
            windowManager.showGuide(activate: false, orderFrontRegardless: true)
            deactivateForScreenshot()
            windowManager.captureGuideWindow(afterFrames: 120, to: Self.resolve(path: path), completion: completion)
        case "cleaners":
            windowManager.showCleaners(activate: false, orderFrontRegardless: true)
            deactivateForScreenshot()
            windowManager.captureCleanersWindow(afterFrames: 120, to: Self.resolve(path: path), completion: completion)
        default:
            windowManager.showMain(activate: false, orderFrontRegardless: true)
            deactivateForScreenshot()
            windowManager.captureMainWindow(afterFrames: 120, to: Self.resolve(path: path), completion: completion)
        }
        windowManager.debugGeometry(label: "after-show")
    }

    private func deactivateForScreenshot() {
        if #available(macOS 14.0, *) {
            if NSApp.isActive {
                NSApp.deactivate()
            }
        }
    }

    private static func resolve(path: String) -> URL {
        if path.hasPrefix("/") {
            return URL(fileURLWithPath: path).standardizedFileURL
        }
        let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
        return URL(fileURLWithPath: path, relativeTo: cwd).standardizedFileURL
    }

    // MARK: Dock policy & main menu

    private func applyDockPolicy(show: Bool) {
        let policy: NSApplication.ActivationPolicy = show ? .regular : .accessory
        if NSApp.activationPolicy() != policy {
            NSApp.setActivationPolicy(policy)
        }
        if show {
            buildMainMenu()
            NSApp.mainMenu = mainMenu
        }
    }

    private var mainMenu: NSMenu?

    private func buildMainMenu() {
        guard mainMenu == nil else { return }
        let root = NSMenu(title: "Main Menu")

        let appItem = NSMenuItem()
        let appMenu = NSMenu(title: "Fresh Pastes")
        appMenu.addItem(menuItem(title: "Preferences…", action: #selector(menuOpenPreferences(_:)), key: ","))
        appMenu.addItem(menuItem(title: "Cleaners…", action: #selector(menuOpenCleaners(_:)), key: ""))
        appMenu.addItem(menuItem(title: "Guide…", action: #selector(menuOpenGuide(_:)), key: ""))
        appMenu.addItem(.separator())
        let hide = NSMenuItem(title: "Hide Fresh Pastes", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        hide.target = NSApp
        appMenu.addItem(hide)
        appMenu.addItem(menuItem(title: "Quit Fresh Pastes", action: #selector(menuQuit(_:)), key: "q"))
        appItem.submenu = appMenu
        root.addItem(appItem)

        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(NSMenuItem(title: "Undo", action: Selector(("undo:")), keyEquivalent: "z"))
        editMenu.addItem(.separator())
        editMenu.addItem(NSMenuItem(title: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x"))
        editMenu.addItem(NSMenuItem(title: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        editMenu.addItem(NSMenuItem(title: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
        editMenu.addItem(NSMenuItem(title: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))
        editItem.submenu = editMenu
        root.addItem(editItem)

        let windowItem = NSMenuItem()
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(NSMenuItem(title: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m"))
        windowMenu.addItem(NSMenuItem(title: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
        windowItem.submenu = windowMenu
        root.addItem(windowItem)

        mainMenu = root
        NSApp.mainMenu = root
    }

    private func menuItem(title: String, action: Selector, key: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        item.isEnabled = true
        return item
    }

    // MARK: Status menu actions

    @objc func menuCleanNow(_ sender: Any?) {
        model.cleanNow()
    }

    @objc func menuToggleAuto(_ sender: Any?) {
        model.toggleAutoClear()
    }

    @objc func menuOpenPreferences(_ sender: Any?) {
        windowManager.showMain(activate: true)
    }

    @objc func menuOpenCleaners(_ sender: Any?) {
        windowManager.showCleaners(activate: true)
    }

    @objc func menuOpenGuide(_ sender: Any?) {
        windowManager.showGuide(activate: true)
    }

    @objc func menuQuit(_ sender: Any?) {
        NSApp.terminate(nil)
    }
}
