import AppKit

/// Owns the menu-bar item and keeps its reusable menu in sync with preferences.
final class StatusBarController: NSObject, NSMenuDelegate {
    private let model: AppModel
    private let statusItem: NSStatusItem
    private let menu = NSMenu()
    private let autoItem = NSMenuItem()

    init(model: AppModel, target: AppDelegate) {
        self.model = model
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

        menu.autoenablesItems = false
        menu.addItem(item(title: "Clear formatting from clipboard", action: #selector(AppDelegate.menuCleanNow(_:)), target: target))
        menu.addItem(.separator())
        autoItem.title = "Automatically clear formatting"
        autoItem.action = #selector(AppDelegate.menuToggleAuto(_:))
        autoItem.target = target
        autoItem.isEnabled = true
        menu.addItem(autoItem)
        menu.addItem(item(title: "Preferences...", action: #selector(AppDelegate.menuOpenPreferences(_:)), key: ",", target: target))
        menu.addItem(item(title: "Guide…", action: #selector(AppDelegate.menuOpenGuide(_:)), target: target))
        menu.addItem(.separator())
        menu.addItem(item(title: "Quit", action: #selector(AppDelegate.menuQuit(_:)), key: "q", target: target))

        menu.delegate = self
        statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        autoItem.state = model.autoClearEnabled ? .on : .off
    }

    private func item(title: String, action: Selector, key: String = "", target: AppDelegate) -> NSMenuItem {
        let menuItem = NSMenuItem(title: title, action: action, keyEquivalent: key)
        menuItem.target = target
        menuItem.isEnabled = true
        return menuItem
    }
}
