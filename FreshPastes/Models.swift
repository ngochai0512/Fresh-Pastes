import Foundation
import AppKit
import SwiftUI
import Combine

// MARK: - Cleaner catalogue

enum CleanerID: String, CaseIterable, Codable, Hashable {
    case richText
}

struct CleanerInfo: Identifiable, Hashable {
    let id: CleanerID
    let title: String
    let blurb: String
    let symbol: String

    static let all: [CleanerInfo] = [
        CleanerInfo(
            id: .richText,
            title: "Rich text & fonts",
            blurb: "Turns RTF, RTFD and HTML clipboard text into clean UTF-8 plain text.",
            symbol: "textformat"
        )
    ]

    static func info(for id: CleanerID) -> CleanerInfo {
        all.first(where: { $0.id == id }) ?? all[0]
    }
}

// MARK: - Preferences

enum DefaultsKey {
    static let autoClearEnabled = "autoClearEnabled"
    static let showDockIcon = "showDockIcon"
    static let enabledCleaners = "enabledCleaners"
}

final class PreferencesStore {
    private let defaults = UserDefaults.standard

    init() {
        // Register the app's defaults plus the cleaners enabled on first launch.
        var registered = Mechanics.registeredDefaults
        registered[DefaultsKey.enabledCleaners] = [CleanerID.richText.rawValue]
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
        get { defaults.stringArray(forKey: DefaultsKey.enabledCleaners) ?? [CleanerID.richText.rawValue] }
        set { defaults.set(newValue, forKey: DefaultsKey.enabledCleaners) }
    }
}

// MARK: - App model

final class AppModel: ObservableObject {
    @Published var autoClearEnabled: Bool
    @Published var showDockIcon: Bool
    @Published var showDockCheckboxEnabled: Bool = true
    @Published var enabledCleaners: Set<CleanerID>
    @Published var cleanedCount: Int = 0
    @Published var lastCleanedAt: Date?
    @Published var manualStatus: String?

    let store: PreferencesStore
    let registry: CleanerRegistry
    let service: ClipboardService

    var requestOpenCleaners: (() -> Void)?
    var requestOpenGuide: (() -> Void)?
    var applyDockPolicy: ((Bool) -> Void)?

    init(store: PreferencesStore = PreferencesStore()) {
        self.store = store
        self.autoClearEnabled = store.autoClearEnabled
        self.showDockIcon = store.showDockIcon
        let ids = store.enabledCleaners.compactMap(CleanerID.init(rawValue:))
        self.enabledCleaners = Set(ids.isEmpty ? [.richText] : ids)
        self.registry = CleanerRegistry()
        self.service = ClipboardService(registry: registry)

        service.isAutomaticEnabled = { [weak self] in self?.autoClearEnabled ?? false }
        service.enabledCleanerIDs = { [weak self] in self?.enabledCleaners ?? [] }
        service.onCleaned = { [weak self] result, automatic in
            guard let self else { return }
            self.cleanedCount += 1
            self.lastCleanedAt = Date()
            if automatic {
                self.manualStatus = "Auto-cleaned rich text."
            } else {
                self.manualStatus = "Clipboard cleaned. Paste away."
            }
        }
    }

    // MARK: Lifecycle

    func startMonitoring() {
        service.restartTimer(enabled: autoClearEnabled)
    }

    func stopMonitoring() {
        service.shutdown()
    }

    // MARK: Navigation

    func openCleaners() {
        requestOpenCleaners?()
    }

    func openGuide() {
        requestOpenGuide?()
    }

    // MARK: Preferences

    func setAutoClear(_ value: Bool) {
        autoClearEnabled = value
        store.autoClearEnabled = value
        service.restartTimer(enabled: value)
    }

    func toggleAutoClear() {
        setAutoClear(!autoClearEnabled)
    }

    func setShowDockIcon(_ value: Bool) {
        let changed = value != showDockIcon
        showDockIcon = value
        store.showDockIcon = value
        applyDockPolicy?(value)
        guard changed else { return }
        // Disable the toggle briefly so rapid clicks cannot stack activation changes.
        showDockCheckboxEnabled = false
        DispatchQueue.main.asyncAfter(deadline: .now() + Mechanics.dockCheckboxLockout) { [weak self] in
            self?.showDockCheckboxEnabled = true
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
    }

    // MARK: Cleaning

    func cleanNow() {
        if service.cleanNow() != nil {
            return
        }
        if !enabledCleaners.contains(.richText) {
            manualStatus = "Rich text cleaning is turned off in Cleaners."
        } else {
            manualStatus = "Nothing to clean. Plain text and images are left alone."
        }
    }

}
