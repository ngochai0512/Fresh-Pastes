import AppKit
import XCTest
@testable import FreshPastes

final class CleanerTests: XCTestCase {
    private let cleaner = RichTextCleaner()

    private func snapshot(
        types: [NSPasteboard.PasteboardType] = [],
        string: String? = nil,
        stringData: Data? = nil,
        rtf: Data? = nil,
        rtfd: Data? = nil,
        html: Data? = nil,
        hasTIFF: Bool = false
    ) -> PasteboardSnapshot {
        PasteboardSnapshot(
            changeCount: 1,
            types: types,
            stringData: stringData ?? string?.data(using: .utf8),
            stringFallback: string,
            rtfData: rtf,
            rtfdData: rtfd,
            htmlData: html,
            hasTIFF: hasTIFF
        )
    }

    private func rtfData(_ text: String) -> Data? {
        let attributed = NSAttributedString(string: text)
        return attributed.rtf(
            from: NSRange(location: 0, length: attributed.length),
            documentAttributes: [:]
        )
    }


    // MARK: Rich text cleaning

    func testRichTextWithStringIsCleanedToPlainText() {
        let result = cleaner.clean(
            snapshot(types: [.rtf, .string], string: "Hello"),
            manual: false
        )
        XCTAssertEqual(result?.text, "Hello")
        XCTAssertEqual(result?.cleaner, .richText)
        XCTAssertEqual(result?.beforeFlavorCount, 2)
        XCTAssertEqual(result?.automatic, true)
    }

    func testPlainTextOnlyIsUntouched() {
        let result = cleaner.clean(
            snapshot(types: [.string], string: "  Hello   world  "),
            manual: false
        )
        XCTAssertNil(result)
    }

    func testTIFFBearingClipboardIsUntouched() {
        let result = cleaner.clean(
            snapshot(types: [.rtf, .string, .tiff], string: "Hello", hasTIFF: true),
            manual: false
        )
        XCTAssertNil(result)
    }

    func testAutomaticCleaningRequiresPlainStringFlavor() {
        let snapshot = snapshot(types: [.rtf], rtf: rtfData("Hello"))
        XCTAssertNil(cleaner.clean(snapshot, manual: false))
    }

    func testManualCleaningDerivesTextFromRTF() {
        let result = cleaner.clean(
            snapshot(types: [.rtf], rtf: rtfData("Hello")),
            manual: true
        )
        XCTAssertEqual(result?.text, "Hello")
        XCTAssertEqual(result?.automatic, false)
    }

    func testManualCleaningDerivesTextFromHTMLWhenImporterIsAvailable() throws {
        let snapshot = snapshot(
            types: [.html],
            html: Data("<html><body><p>Hello</p></body></html>".utf8)
        )
        guard let result = cleaner.clean(snapshot, manual: true) else {
            throw XCTSkip("HTML importer unavailable (TextKit helper service blocked)")
        }
        XCTAssertEqual(result.text.trimmingCharacters(in: .whitespacesAndNewlines), "Hello")
        XCTAssertFalse(result.automatic)
    }

    func testInvalidUTF8StringDataReturnsNil() {
        let result = cleaner.clean(
            snapshot(types: [.rtf, .string], stringData: Data([0xFF, 0xFF])),
            manual: false
        )
        XCTAssertNil(result)
    }

    func testFallbackStringIsUsedWhenStringDataIsMissing() {
        let result = cleaner.clean(
            snapshot(types: [.rtf, .string], stringData: nil, rtf: nil),
            manual: false
        )
        XCTAssertNil(result)

        let fallbackSnapshot = PasteboardSnapshot(
            changeCount: 1,
            types: [.rtf, .string],
            stringData: nil,
            stringFallback: "Fallback",
            rtfData: nil,
            rtfdData: nil,
            htmlData: nil,
            hasTIFF: false
        )
        let cleaned = cleaner.clean(fallbackSnapshot, manual: false)
        XCTAssertEqual(cleaned?.text, "Fallback")
    }

    func testMalformedRichDataReturnsNilOnManualCleaning() {
        let result = cleaner.clean(
            snapshot(types: [.rtf], rtf: Data("not rtf".utf8)),
            manual: true
        )
        XCTAssertNil(result)
    }

    // MARK: Snapshot

    func testPlainStringDecodesStringDataBeforeFallback() {
        let snapshot = PasteboardSnapshot(
            changeCount: 1,
            types: [.string],
            stringData: Data("From data".utf8),
            stringFallback: "From fallback",
            rtfData: nil,
            rtfdData: nil,
            htmlData: nil,
            hasTIFF: false
        )
        XCTAssertEqual(snapshot.plainString, "From data")
    }

    func testPlainStringFallsBackWhenDataIsMissing() {
        let snapshot = PasteboardSnapshot(
            changeCount: 1,
            types: [.string],
            stringData: nil,
            stringFallback: "From fallback",
            rtfData: nil,
            rtfdData: nil,
            htmlData: nil,
            hasTIFF: false
        )
        XCTAssertEqual(snapshot.plainString, "From fallback")
    }

    func testReplacingWithPlainTextLeavesOnlyStringFlavor() {
        let original = snapshot(types: [.rtf, .html, .string, .tiff], string: "Hello", hasTIFF: true)
        let replaced = original.replacingWithPlainText("Clean")
        XCTAssertEqual(replaced.types, [.string])
        XCTAssertFalse(replaced.hasTIFF)
        XCTAssertNil(replaced.rtfData)
        XCTAssertNil(replaced.rtfdData)
        XCTAssertNil(replaced.htmlData)
        XCTAssertEqual(replaced.stringData, Data("Clean".utf8))
        XCTAssertNil(replaced.stringFallback)
        XCTAssertEqual(replaced.plainString, "Clean")
        XCTAssertEqual(replaced.changeCount, original.changeCount)
    }

    // MARK: Registry

    func testRegistrySkipsDisabledCleaners() {
        let registry = CleanerRegistry()
        let snapshot = snapshot(types: [.rtf, .string], string: "Hello")
        XCTAssertNil(registry.clean(snapshot: snapshot, enabled: [], manual: false))
    }

    func testRegistryRunsEnabledCleaner() {
        let registry = CleanerRegistry()
        let snapshot = snapshot(types: [.rtf, .string], string: "Hello")
        let result = registry.clean(snapshot: snapshot, enabled: [.richText], manual: false)
        XCTAssertEqual(result?.text, "Hello")
        XCTAssertEqual(result?.cleaner, .richText)
        XCTAssertEqual(result?.automatic, true)
        XCTAssertEqual(result?.beforeFlavorCount, 2)
    }

    func testRegistryManualCleanUsesManualFlag() {
        let registry = CleanerRegistry()
        let snapshot = snapshot(types: [.rtf, .string], string: "Hello")
        let result = registry.clean(snapshot: snapshot, enabled: [.richText], manual: true)
        XCTAssertEqual(result?.text, "Hello")
        XCTAssertEqual(result?.automatic, false)
    }

    func testRegistryChainsAllCleaners() {
        let registry = CleanerRegistry()
        let document = "<!DOCTYPE html><html><head><meta name=\"x\"></head><body>"
            + "See https://example.com/?utm_source=ai now\u{200B}<!-- hidden -->"
            + "</body></html>"
        let input = "---\ntitle: Notes\n---\n\(document)"
        let snapshot = snapshot(types: [.rtf, .string], string: input)
        let result = registry.clean(
            snapshot: snapshot,
            enabled: Set(CleanerID.allCases),
            manual: false
        )
        let expected = "<!DOCTYPE html><html><head></head><body>"
            + "See https://example.com/ now"
            + "</body></html>"
        XCTAssertEqual(result?.text, expected)
        XCTAssertEqual(result?.cleaner, .hiddenMarkup)
        XCTAssertEqual(result?.beforeFlavorCount, 2)
        XCTAssertEqual(result?.automatic, true)
    }

    func testRegistryLetsInvisibleCleanerExposeHiddenMarkup() {
        let registry = CleanerRegistry()
        let input = "<!DOCTYPE html><html><body>"
            + "A<span style=\"display:no\u{200B}ne\">secret</span>B"
            + "</body></html>"
        let snapshot = snapshot(types: [.string], string: input)
        let result = registry.clean(
            snapshot: snapshot,
            enabled: [.invisibleUnicode, .hiddenMarkup],
            manual: true
        )
        XCTAssertEqual(result?.text, "<!DOCTYPE html><html><body>AB</body></html>")
        XCTAssertEqual(result?.cleaner, .hiddenMarkup)
    }

    func testRegistryLeavesJSXCodeSnippetsAlone() {
        let registry = CleanerRegistry()
        let input = "<nav><Link to=\"/home\">Home</Link></nav>\n"
            + "export default () => <div><script>alert('x')</script></div>"
        let snapshot = snapshot(types: [.string], string: input)
        let result = registry.clean(
            snapshot: snapshot,
            enabled: Set(CleanerID.allCases),
            manual: true
        )
        XCTAssertNil(result)
    }

    // MARK: Catalogue

    func testCleanerCatalogueIsConsistent() {
        XCTAssertEqual(
            CleanerID.allCases,
            [.richText, .trackingLinks, .invisibleUnicode, .hiddenMarkup, .documentMetadata]
        )
        XCTAssertEqual(CleanerInfo.all.map(\.id), CleanerID.allCases)
        XCTAssertFalse(CleanerInfo.all.isEmpty)
        for info in CleanerInfo.all {
            XCTAssertFalse(info.title.isEmpty)
            XCTAssertFalse(info.blurb.isEmpty)
            XCTAssertFalse(info.blurb.hasSuffix("."))
            XCTAssertFalse(info.symbol.isEmpty)
            XCTAssertEqual(CleanerInfo.info(for: info.id), info)
        }
    }
}
