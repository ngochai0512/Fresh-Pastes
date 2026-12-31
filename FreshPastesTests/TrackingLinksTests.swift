import AppKit
import XCTest
@testable import FreshPastes

final class TrackingLinksTests: XCTestCase {
    private let cleaner = TrackingLinksCleaner()

    private func clean(_ text: String) -> String {
        TrackingLinksCleaner.removingTrackingParameters(from: text)
    }

    private func snapshot(
        types: [NSPasteboard.PasteboardType] = [.string],
        string: String,
        hasTIFF: Bool = false
    ) -> PasteboardSnapshot {
        PasteboardSnapshot(
            changeCount: 1,
            types: types,
            stringData: Data(string.utf8),
            stringFallback: string,
            rtfData: nil,
            rtfdData: nil,
            htmlData: nil,
            hasTIFF: hasTIFF
        )
    }

    // MARK: Query parameters

    func testRemovesUTMParametersAndKeepsOtherQueryItems() {
        let text = "https://example.com/article?utm_source=news&utm_medium=email&id=42#top"
        XCTAssertEqual(clean(text), "https://example.com/article?id=42#top")
    }

    func testRemovesClickIDs() {
        let text = "https://example.com/page?fbclid=abc&gclid=def&msclkid=ghi&keep=1"
        XCTAssertEqual(clean(text), "https://example.com/page?keep=1")
    }

    func testRemovesTrackingPrefixesAndIsCaseInsensitive() {
        let text = "https://example.com/?UTM_Campaign=launch&hsa_cam=1&mtm_source=mail&pk_kwd=x&Ref=home"
        XCTAssertEqual(clean(text), "https://example.com/?Ref=home")
    }

    func testRemovesEmptyQueryAfterStrippingOnlyTrackingParameter() {
        let text = "https://example.com/page?utm_source=newsletter"
        XCTAssertEqual(clean(text), "https://example.com/page")
    }

    func testLeavesLinksWithoutTrackingParametersUnchanged() {
        let text = "https://example.com/article?id=42&ref=home#section"
        XCTAssertEqual(clean(text), text)
        XCTAssertNil(cleaner.clean(snapshot(string: text), manual: true))
    }

    // MARK: Text handling

    func testCleansMultipleLinksInsideASentence() {
        let text = "Read https://a.example/?utm_source=x and https://b.example/?fbclid=y now"
        XCTAssertEqual(clean(text), "Read https://a.example/ and https://b.example/ now")
    }

    func testIgnoresPlainTextThatIsNotALink() {
        let text = "utm_source=news is not a link"
        XCTAssertEqual(clean(text), text)
        XCTAssertNil(cleaner.clean(snapshot(string: text), manual: false))
    }

    func testIgnoresNonHTTPSchemes() {
        let text = "mailto:someone@example.com?subject=hello&utm_source=news"
        XCTAssertEqual(clean(text), text)
    }

    func testTelephoneLinksAreNotChanged() {
        let text = "Call https://example.com/?utm_source=call or tel:+15551234567"
        XCTAssertEqual(clean(text), "Call https://example.com/ or tel:+15551234567")
    }

    // MARK: Snapshot handling

    func testCleanReturnsCleanedClipboardForAutomaticAndManualModes() {
        let automatic = cleaner.clean(
            snapshot(string: "https://example.com/?utm_source=news"),
            manual: false
        )
        XCTAssertEqual(automatic?.text, "https://example.com/")
        XCTAssertEqual(automatic?.cleaner, .trackingLinks)
        XCTAssertEqual(automatic?.automatic, true)

        let manual = cleaner.clean(
            snapshot(string: "https://example.com/?utm_source=news"),
            manual: true
        )
        XCTAssertEqual(manual?.automatic, false)
    }

    func testSkipsTIFFBearingClipboard() {
        let result = cleaner.clean(
            snapshot(types: [.string, .tiff], string: "https://example.com/?utm_source=news", hasTIFF: true),
            manual: true
        )
        XCTAssertNil(result)
    }

    func testSkipsSnapshotWithoutStringFlavor() {
        let result = cleaner.clean(
            snapshot(types: [.rtf], string: "https://example.com/?utm_source=news"),
            manual: true
        )
        XCTAssertNil(result)
    }
}
