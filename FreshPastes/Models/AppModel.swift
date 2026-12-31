import Foundation

// MARK: - Preferences

enum DefaultsKey {
    static let autoClearEnabled = "autoClearEnabled"
    static let showDockIcon = "showDockIcon"
    static let enabledCleaners = "enabledCleaners"
}

final class PreferencesStore {
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        // Register the app's defaults plus every cleaner enabled on first launch.
        var registered = Mechanics.registeredDefaults
        registered[DefaultsKey.enabledCleaners] = CleanerID.allCases.map(\.rawValue)
        defaults.register(defaults: registered)
    }

    var autoClearEnabled: Bool {
        get { defaults.bool(forKey: DefaultsKey.autoClearEnabled) }
        set { defaults.set(newValue, forKey: DefaultsKey.autoClearEnabled) }
    }

    var showDockIcon: Bool {
        get { defaults.bool(forKey: DefaultsKey.showDockIcon) }
        set { defaults.set(newValue, forKey: DefaultsKey.showDockIcon) }
    }

    var enabledCleaners: [String] {
        get {
            let stored = defaults.stringArray(forKey: DefaultsKey.enabledCleaners)
                ?? CleanerID.allCases.map(\.rawValue)
            return CleanerID.migratingLegacy(stored).map(\.rawValue)
        }
        set { defaults.set(newValue, forKey: DefaultsKey.enabledCleaners) }
    }
}

// MARK: - App model

/// Single source of truth for UI state. Views observe it through lightweight
/// closure tokens instead of a reactive framework.
final class AppModel {
    var autoClearEnabled: Bool
    var showDockIcon: Bool
    var showDockCheckboxEnabled: Bool = true
    var enabledCleaners: Set<CleanerID>
    var cleanedCount: Int = 0
    var lastCleanedAt: Date?
    var manualStatus: String?

    let store: PreferencesStore
    let registry: CleanerRegistry
    let service: ClipboardService

    var applyDockPolicy: ((Bool) -> Void)?

    private var observers: [UUID: () -> Void] = [:]

    init(store: PreferencesStore = PreferencesStore()) {
        self.store = store
        self.autoClearEnabled = store.autoClearEnabled
        self.showDockIcon = store.showDockIcon
        let ids = store.enabledCleaners.compactMap(CleanerID.init(rawValue:))
        self.enabledCleaners = Set(ids)
        self.registry = CleanerRegistry()
        self.service = ClipboardService(registry: registry)

        service.isAutomaticEnabled = { [weak self] in self?.autoClearEnabled ?? false }
        service.enabledCleanerIDs = { [weak self] in self?.enabledCleaners ?? [] }
        service.onCleaned = { [weak self] result, automatic in
            guard let self else { return }
            self.cleanedCount += 1
            self.lastCleanedAt = Date()
            if automatic {
                self.manualStatus = "Auto-cleaned rich text"
            } else {
                self.manualStatus = "Clipboard cleaned"
            }
            self.notifyObservers()
        }
    }

    // MARK: Observation

    /// Registers a change callback and returns a token for `removeObserver(_:)`.
    func addObserver(_ observer: @escaping () -> Void) -> UUID {
        let token = UUID()
        observers[token] = observer
        return token
    }

    func removeObserver(_ token: UUID) {
        observers[token] = nil
    }

    private func notifyObservers() {
        for observer in observers.values {
            observer()
        }
    }

    // MARK: Lifecycle

    func startMonitoring() {
        service.restartTimer(enabled: autoClearEnabled)
    }

    func stopMonitoring() {
        service.shutdown()
    }

    // MARK: Preferences

    func setAutoClear(_ value: Bool) {
        autoClearEnabled = value
        store.autoClearEnabled = value
        service.restartTimer(enabled: value)
        notifyObservers()
    }

    func toggleAutoClear() {
        setAutoClear(!autoClearEnabled)
    }

    func setShowDockIcon(_ value: Bool) {
        let changed = value != showDockIcon
        showDockIcon = value
        store.showDockIcon = value
        applyDockPolicy?(value)
        guard changed else {
            notifyObservers()
            return
        }
        // Disable the toggle briefly so rapid clicks cannot stack activation changes.
        showDockCheckboxEnabled = false
        notifyObservers()
        DispatchQueue.main.asyncAfter(deadline: .now() + Mechanics.dockCheckboxLockout) { [weak self] in
            self?.showDockCheckboxEnabled = true
            self?.notifyObservers()
        }
    }

    func isCleanerEnabled(_ id: CleanerID) -> Bool {
        enabledCleaners.contains(id)
    }

    func setCleanerEnabled(_ id: CleanerID, _ value: Bool) {
        if value {
            enabledCleaners.insert(id)
        } else {
            enabledCleaners.remove(id)
        }
        // Keep the canonical catalogue order when persisting.
        store.enabledCleaners = CleanerInfo.all.map(\.id).filter { enabledCleaners.contains($0) }.map(\.rawValue)
        service.restartTimer(enabled: autoClearEnabled)
        notifyObservers()
    }

    // MARK: Cleaning

    func cleanNow() {
        if service.cleanNow() != nil {
            return
        }
        if !enabledCleaners.contains(.richText) {
            manualStatus = "Rich text cleaning is off"
        } else {
            manualStatus = "Nothing to clean — plain text and images are left alone"
        }
        notifyObservers()
    }
}
