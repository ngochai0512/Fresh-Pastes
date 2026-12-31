import Combine
import XCTest
@testable import FreshPastes

final class AppModelTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "FreshPastesTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    private func makeStore() -> PreferencesStore {
        PreferencesStore(defaults: defaults)
    }

    // MARK: Preferences

    func testFreshPreferencesHaveExpectedDefaults() {
        let store = makeStore()
        XCTAssertTrue(store.autoClearEnabled)
        XCTAssertFalse(store.showDockIcon)
        XCTAssertEqual(store.enabledCleaners, [CleanerID.richText.rawValue])
    }

    func testPreferencesRoundTrip() {
        let store = makeStore()
        store.autoClearEnabled = false
        store.showDockIcon = true
        store.enabledCleaners = []

        let reloaded = makeStore()
        XCTAssertFalse(reloaded.autoClearEnabled)
        XCTAssertTrue(reloaded.showDockIcon)
        XCTAssertEqual(reloaded.enabledCleaners, [])
    }

    // MARK: AppModel

    func testModelLoadsStoredPreferences() {
        let store = makeStore()
        store.autoClearEnabled = false
        store.showDockIcon = true

        let model = AppModel(store: store)
        XCTAssertFalse(model.autoClearEnabled)
        XCTAssertTrue(model.showDockIcon)
        XCTAssertEqual(model.enabledCleaners, [.richText])
        XCTAssertTrue(model.isCleanerEnabled(.richText))
    }

    func testModelFallsBackToRichTextCleanerWhenStoredListIsEmpty() {
        let store = makeStore()
        store.enabledCleaners = []
        let model = AppModel(store: store)
        XCTAssertEqual(model.enabledCleaners, [.richText])
    }

    func testSetAutoClearPersistsValue() {
        let store = makeStore()
        let model = AppModel(store: store)

        model.setAutoClear(false)
        XCTAssertFalse(model.autoClearEnabled)
        XCTAssertFalse(store.autoClearEnabled)
        XCTAssertFalse(makeStore().autoClearEnabled)
    }

    func testToggleAutoClearFlipsAndPersistsValue() {
        let store = makeStore()
        store.autoClearEnabled = false
        let model = AppModel(store: store)
        model.setCleanerEnabled(.richText, false)

        model.toggleAutoClear()
        XCTAssertTrue(model.autoClearEnabled)
        XCTAssertTrue(store.autoClearEnabled)

        model.toggleAutoClear()
        XCTAssertFalse(model.autoClearEnabled)
        XCTAssertFalse(store.autoClearEnabled)
        model.stopMonitoring()
    }

    func testShowDockIconAppliesPolicyAndLocksOutToggle() {
        let store = makeStore()
        let model = AppModel(store: store)
        var policies: [Bool] = []
        model.applyDockPolicy = { policies.append($0) }

        model.setShowDockIcon(true)
        XCTAssertTrue(model.showDockIcon)
        XCTAssertTrue(store.showDockIcon)
        XCTAssertEqual(policies, [true])
        XCTAssertFalse(model.showDockCheckboxEnabled)

        let unlocked = expectation(description: "toggle lockout ends")
        DispatchQueue.main.asyncAfter(deadline: .now() + Mechanics.dockCheckboxLockout + 0.1) {
            unlocked.fulfill()
        }
        wait(for: [unlocked], timeout: 1.5)
        XCTAssertTrue(model.showDockCheckboxEnabled)
    }

    func testUnchangedShowDockIconDoesNotLockOutToggle() {
        let store = makeStore()
        store.showDockIcon = true
        let model = AppModel(store: store)
        var policies: [Bool] = []
        model.applyDockPolicy = { policies.append($0) }

        model.setShowDockIcon(true)
        XCTAssertEqual(policies, [true])
        XCTAssertTrue(model.showDockCheckboxEnabled)
    }

    func testCleanerTogglePersistsSelection() {
        let store = makeStore()
        store.autoClearEnabled = false
        let model = AppModel(store: store)

        model.setCleanerEnabled(.richText, false)
        XCTAssertFalse(model.isCleanerEnabled(.richText))
        XCTAssertTrue(model.enabledCleaners.isEmpty)
        XCTAssertEqual(store.enabledCleaners, [])
        XCTAssertEqual(makeStore().enabledCleaners, [])

        model.setCleanerEnabled(.richText, true)
        XCTAssertTrue(model.isCleanerEnabled(.richText))
        XCTAssertEqual(store.enabledCleaners, [CleanerID.richText.rawValue])
        XCTAssertEqual(makeStore().enabledCleaners, [CleanerID.richText.rawValue])
    }

    func testCleanNowReportsWhenCleanerIsDisabled() {
        let store = makeStore()
        store.autoClearEnabled = false
        let model = AppModel(store: store)
        model.setCleanerEnabled(.richText, false)

        model.cleanNow()
        XCTAssertEqual(model.manualStatus, "Rich text cleaning is off")
    }
}
