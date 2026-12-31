import AppKit
import Foundation

// MARK: - Pasteboard service

/// Polls the general pasteboard on a timer and asks the registry to clean it.
final class ClipboardService {
    private let pasteboard = NSPasteboard.general
    private let registry: CleanerRegistry
    private var timer: Timer?
    private var lastChangeCount: Int?

    var isAutomaticEnabled: (() -> Bool)?
    var enabledCleanerIDs: (() -> Set<CleanerID>)?
    var onCleaned: ((CleanedClipboard, Bool) -> Void)?

    init(registry: CleanerRegistry) {
        self.registry = registry
    }

    /// Replaces any running timer with a repeating poll at `Mechanics.pollInterval`
    /// plus one immediate poll.
    func restartTimer(enabled: Bool) {
        timer?.invalidate()
        timer = nil
        // Settings may have changed, so re-check the current clipboard on the next poll.
        lastChangeCount = nil
        guard enabled else { return }

        let newTimer = Timer(timeInterval: Mechanics.pollInterval, repeats: true) { [weak self] _ in
            self?.pollAutomatic()
        }
        newTimer.tolerance = Mechanics.pollInterval / 4
        RunLoop.main.add(newTimer, forMode: .common)
        timer = newTimer
        pollAutomatic()
    }

    func shutdown() {
        timer?.invalidate()
        timer = nil
        lastChangeCount = nil
    }

    private func pollAutomatic() {
        guard isAutomaticEnabled?() ?? false else { return }

        autoreleasepool {
            // Do nothing until another app changes the pasteboard. This keeps
            // steady-state allocations near zero between copies.
            let changeCount = pasteboard.changeCount
            guard changeCount != lastChangeCount else { return }

            let snapshot = PasteboardSnapshot(pasteboard: pasteboard)
            let enabled = enabledCleanerIDs?() ?? []
            guard let result = registry.clean(snapshot: snapshot, enabled: enabled, manual: false) else {
                lastChangeCount = changeCount
                return
            }
            writePlainText(result.text)
            lastChangeCount = pasteboard.changeCount
            onCleaned?(result, true)
        }
    }

    @discardableResult
    func cleanNow() -> CleanedClipboard? {
        let snapshot = PasteboardSnapshot(pasteboard: pasteboard)
        let enabled = enabledCleanerIDs?() ?? []
        guard let result = registry.clean(snapshot: snapshot, enabled: enabled, manual: true) else {
            lastChangeCount = snapshot.changeCount
            return nil
        }
        writePlainText(result.text)
        lastChangeCount = pasteboard.changeCount
        onCleaned?(result, false)
        return result
    }

    private func writePlainText(_ text: String) {
        pasteboard.clearContents()
        pasteboard.declareTypes([.string], owner: nil)
        pasteboard.setString(text, forType: .string)
    }
}
