import AppKit
import XCTest
@testable import FreshPastes

final class InvisibleUnicodeTests: XCTestCase {
    private let cleaner = InvisibleUnicodeCleaner()

    private func clean(_ text: String) -> String {
        InvisibleUnicodeCleaner.cleaning(text)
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

    // MARK: Removed characters

    func testRemovesCommonInvisibleWatermarkCharacters() {
        let hidden = "\u{200B}\u{2060}\u{FEFF}\u{180E}\u{034F}"
        XCTAssertEqual(clean("Hello\(hidden) world"), "Hello world")
    }

    func testRemovesBidiControlsAndInvisibleOperators() {
        XCTAssertEqual(clean("a\u{202E}b\u{2066}c\u{2062}d\u{200E}e\u{061C}f"), "abcdef")
    }

    func testRemovesTagCharacters() {
        XCTAssertEqual(clean("x\u{E0041}\u{E0042}y"), "xy")
    }

    func testRemovesVariationSelectorSupplement() {
        XCTAssertEqual(clean("x\u{E0100}y"), "xy")
    }

    func testRemovesSoftHyphenAndHangulFillers() {
        XCTAssertEqual(clean("a\u{00AD}b\u{3164}c\u{FFA0}d\u{115F}e\u{1160}f"), "abcdef")
    }

    func testRemovesUnassignedDefaultIgnorableCodePoints() {
        let hidden = "\u{17B4}\u{17B5}\u{2065}\u{FFF0}\u{FFF8}\u{E0080}\u{E01F0}"
        XCTAssertEqual(clean("a\(hidden)b"), "ab")
    }

    func testRemovesUnassignedTagPlaneCodePoints() {
        XCTAssertEqual(clean("a\u{E0000}\u{E001F}\u{E00FF}\u{E0FFF}b"), "ab")
    }

    // MARK: Semantic format controls

    func testKeepsSemanticFormatControls() {
        let text = "a\u{0600}b\u{06DD}c\u{070F}d\u{13430}e\u{1BCA0}f\u{1D173}g"
        XCTAssertEqual(clean(text), text)
    }

    // MARK: Preserved emoji contexts

    func testKeepsEmojiZWJSequence() {
        let family = "👨‍👩‍👧"
        XCTAssertEqual(clean(family), family)
    }

    func testKeepsEmojiZWJSequenceWithVariationSelectorBeforeJoiner() {
        XCTAssertEqual(clean("❤️‍🔥"), "❤️‍🔥")
        XCTAssertEqual(clean("🏳️‍🌈"), "🏳️‍🌈")
        XCTAssertEqual(clean("👩🏽‍💻"), "👩🏽‍💻")
    }

    func testKeepsEmojiVariationSelector() {
        let heart = "❤️"
        XCTAssertEqual(clean(heart), heart)
    }

    func testKeepsKeycapSequences() {
        XCTAssertEqual(clean("1️⃣"), "1️⃣")
        XCTAssertEqual(clean("#️⃣"), "#️⃣")
        XCTAssertEqual(clean("*️⃣"), "*️⃣")
    }

    func testRemovesJoinersAndVariationSelectorsAfterDigits() {
        XCTAssertEqual(clean("1\u{200D}2"), "12")
        XCTAssertEqual(clean("1\u{FE0F}2"), "12")
        XCTAssertEqual(clean("#\u{200D}2"), "#2")
        XCTAssertEqual(clean("1\u{200D}a"), "1a")
    }

    func testNormalizesNarrowNoBreakSpaceToRegularSpace() {
        XCTAssertEqual(clean("Hello\u{202F}world"), "Hello world")
        XCTAssertEqual(clean("100\u{202F}km"), "100 km")
        XCTAssertEqual(clean("Bonjour\u{202F}!"), "Bonjour !")
    }

    func testKeepsSubdivisionFlags() {
        let england = "\u{1F3F4}\u{E0067}\u{E0062}\u{E0065}\u{E006E}\u{E0067}\u{E007F}"
        let scotland = "\u{1F3F4}\u{E0067}\u{E0062}\u{E0073}\u{E0063}\u{E0074}\u{E007F}"
        let wales = "\u{1F3F4}\u{E0067}\u{E0062}\u{E0077}\u{E006C}\u{E0073}\u{E007F}"
        XCTAssertEqual(clean(england), england)
        XCTAssertEqual(clean(scotland), scotland)
        XCTAssertEqual(clean(wales), wales)
    }

    func testRemovesInvalidTagPayloadAfterBlackFlag() {
        XCTAssertEqual(clean("🏴\u{E0041}\u{E0042}\u{E007F}"), "🏴")
    }

    func testRemovesStrayVariationSelectorAfterLatin() {
        XCTAssertEqual(clean("A\u{FE0F}B"), "AB")
    }

    func testKeepsZWNJBetweenArabicLetters() {
        let word = "می\u{200C}خواهم"
        XCTAssertEqual(clean(word), word)
    }

    func testKeepsZWJBetweenArabicLetters() {
        let word = "ب\u{200D}ا"
        XCTAssertEqual(clean(word), word)
    }

    func testRemovesZWNJBetweenLatinLettersIncludingVietnamese() {
        XCTAssertEqual(clean("foo\u{200C}bar"), "foobar")
        XCTAssertEqual(clean("ế\u{200C}n"), "ến")
        XCTAssertEqual(clean("café\u{200C}au"), "caféau")
    }

    func testKeepsJoinersInIndicConjuncts() {
        let withZWJ = "क्\u{200D}ष"
        let withZWNJ = "क्\u{200C}ष"
        XCTAssertEqual(clean(withZWJ), withZWJ)
        XCTAssertEqual(clean(withZWNJ), withZWNJ)
    }

    func testRemovesZWJThatIsNotBetweenEmojiOrScriptLetters() {
        XCTAssertEqual(clean("a\u{200D}b"), "ab")
        XCTAssertEqual(clean("👨\u{200D}abc"), "👨abc")
    }

    func testKeepsMongolianVariationSelectorAfterMongolianLetter() {
        let word = "\u{1820}\u{180B}\u{1830}"
        XCTAssertEqual(clean(word), word)
    }

    func testRemovesMongolianVariationSelectorAfterLatin() {
        XCTAssertEqual(clean("A\u{180B}\u{180F}B"), "AB")
    }

    // MARK: Tag-encoded attribution text

    func testRemovesTagEncodedAttributionMessage() {
        let message = "made by Claude"
        let encoded = message.unicodeScalars.map { Unicode.Scalar($0.value + 0xE0000)! }
        let hidden = String(String.UnicodeScalarView(encoded))
        XCTAssertEqual(clean("Hello\(hidden) world"), "Hello world")
    }

    // MARK: Snapshot handling

    func testCleanReturnsNilWhenNothingIsRemoved() {
        XCTAssertNil(cleaner.clean(snapshot(string: "Hello world"), manual: false))
    }

    func testCleanRemovesHiddenCharactersFromPlainString() {
        let result = cleaner.clean(snapshot(string: "Hi\u{200B}"), manual: false)
        XCTAssertEqual(result?.text, "Hi")
        XCTAssertEqual(result?.cleaner, .invisibleUnicode)
        XCTAssertEqual(result?.automatic, true)
    }

    func testSkipsTIFFBearingClipboard() {
        let result = cleaner.clean(
            snapshot(types: [.string, .tiff], string: "Hi\u{200B}", hasTIFF: true),
            manual: true
        )
        XCTAssertNil(result)
    }

    func testSkipsSnapshotWithoutStringFlavor() {
        let result = cleaner.clean(
            snapshot(types: [.html], string: "Hi\u{200B}"),
            manual: true
        )
        XCTAssertNil(result)
    }
}
