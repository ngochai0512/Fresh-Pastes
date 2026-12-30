import AppKit

/// Owns the menu-bar item and rebuilds its menu to reflect current preferences.
final class StatusBarController: NSObject, NSMenuDelegate {
    private let model: AppModel
    private weak var target: AppDelegate?
    private let statusItem: NSStatusItem
    private let menu = NSMenu()

    init(model: AppModel, target: AppDelegate) {
        self.model = model
        self.target = target
        self.statusItem = NSStatusBar.system.statusItem(withLength: 32)
        super.init()

        if let button = statusItem.button {
            let configuration = NSImage.SymbolConfiguration(pointSize: 15, weight: .regular)
            let base = NSImage(systemSymbolName: "doc.on.clipboard", accessibilityDescription: "Fresh Pastes")
                ?? NSImage(systemSymbolName: "doc.on.clipboard.fill", accessibilityDescription: "Fresh Pastes")
            let image = base?.withSymbolConfiguration(configuration) ?? base
            image?.isTemplate = true
            button.image = image
            button.imagePosition = .imageOnly
            button.toolTip = "Fresh Pastes"
            button.setAccessibilityLabel("Fresh Pastes")
        }

        menu.delegate = self
        menu.autoenablesItems = false
        statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        rebuildMenu()
    }

    private func rebuildMenu() {
        menu.removeAllItems()

        menu.addItem(item(
            title: "Clear formatting from clipboard",
            action: #selector(AppDelegate.menuCleanNow(_:))
        ))
        menu.addItem(.separator())

        let auto = item(
            title: "Automatically clear formatting",
            action: #selector(AppDelegate.menuToggleAuto(_:))
        )
        auto.state = model.autoClearEnabled ? .on : .off
        menu.addItem(auto)

        menu.addItem(item(
            title: "Preferences...",
            action: #selector(AppDelegate.menuOpenPreferences(_:)),
            keyEquivalent: ","
        ))

        let more = NSMenuItem(title: "More...", action: nil, keyEquivalent: "")
        let submenu = NSMenu(title: "More...")
        submenu.autoenablesItems = false
        submenu.addItem(item(
            title: "Guide…",
            action: #selector(AppDelegate.menuOpenGuide(_:)),
            targetMenu: submenu
        ))
        submenu.addItem(item(
            title: "Cleaners…",
            action: #selector(AppDelegate.menuOpenCleaners(_:)),
            targetMenu: submenu
        ))
        more.submenu = submenu
        menu.addItem(more)

        menu.addItem(.separator())

        let quit = item(
            title: "Quit",
            action: #selector(AppDelegate.menuQuit(_:)),
            keyEquivalent: "q"
        )
        menu.addItem(quit)
    }

    private func item(
        title: String,
        action: Selector,
        keyEquivalent: String = "",
        targetMenu: NSMenu? = nil
    ) -> NSMenuItem {
        let menuItem = NSMenuItem(title: title, action: action, keyEquivalent: keyEquivalent)
        menuItem.target = target
        menuItem.isEnabled = true
        return menuItem
    }
}
