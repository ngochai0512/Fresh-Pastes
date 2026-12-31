import AppKit
import XCTest
@testable import FreshPastes

final class DocumentMetadataTests: XCTestCase {
    private let cleaner = DocumentMetadataCleaner()

    private func clean(_ text: String) -> String {
        DocumentMetadataCleaner.cleaning(text)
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

    // MARK: HTML metadata

    func testRemovesMetaTags() {
        let html = "<head><meta name=\"author\" content=\"Jane Doe\"><title>Page</title></head>"
        XCTAssertEqual(clean(html), "<head><title>Page</title></head>")
        XCTAssertEqual(
            clean("A<META charset=\"utf-8\" />B"),
            "AB"
        )
        XCTAssertEqual(
            clean("A<meta\n name=\"description\"\n content=\"Summary\">B"),
            "AB"
        )
    }

    func testRemovesLinkAndBaseTags() {
        XCTAssertEqual(
            clean("A<link rel=\"canonical\" href=\"https://example.com/article\">B"),
            "AB"
        )
        XCTAssertEqual(clean("A<base href=\"https://example.com/\">B"), "AB")
    }

    func testRemovesJSONLDBlocksButKeepsOrdinaryScripts() {
        let jsonLD = "A<script type=\"application/ld+json\">\n{\"@type\":\"Article\"}\n</script>B"
        XCTAssertEqual(clean(jsonLD), "AB")

        let singleQuoted = "A<script type='application/ld+json'>{\"@type\":\"Thing\"}</script>B"
        XCTAssertEqual(clean(singleQuoted), "AB")

        let ordinary = "A<script src=\"app.js\"></script>B"
        XCTAssertEqual(clean(ordinary), ordinary)
        let otherType = "A<script type=\"text/javascript\">x</script>B"
        XCTAssertEqual(clean(otherType), otherType)
    }

    func testKeepsDocumentBody() {
        let html = "<body><h1>Title</h1><p>Hello world</p></body>"
        XCTAssertEqual(clean(html), html)
        XCTAssertNil(cleaner.clean(snapshot(string: html), manual: false))
    }

    // MARK: Markdown front matter

    func testRemovesYAMLFrontMatterAtStart() {
        let text = "---\ntitle: Hello\nauthor: Jane\n---\n# Heading\nBody"
        XCTAssertEqual(clean(text), "# Heading\nBody")
    }

    func testRemovesYAMLFrontMatterWithCRLFAndNoTrailingNewline() {
        XCTAssertEqual(clean("---\r\ntitle: Hello\r\n---\r\nBody"), "Body")
        XCTAssertEqual(clean("---\ntitle: Hello\n---"), "")
    }

    func testRemovesTOMLFrontMatterAtStart() {
        let text = "+++\ntitle = \"Hello\"\ndraft = true\n+++\nBody"
        XCTAssertEqual(clean(text), "Body")
    }

    func testKeepsHorizontalRulesAndFrontMatterLookalikes() {
        let horizontalRule = "---\nThis is just text.\n---\nMore"
        XCTAssertEqual(clean(horizontalRule), horizontalRule)

        let notAtStart = "Intro\n---\ntitle: Hello\n---\nBody"
        XCTAssertEqual(clean(notAtStart), notAtStart)

        let noKeys = "---\nJust a note\n---\nBody"
        XCTAssertEqual(clean(noKeys), noKeys)

        let notTOML = "+++\nJust a note\n+++\nBody"
        XCTAssertEqual(clean(notTOML), notTOML)
    }

    func testCleaningCombinesFrontMatterAndHTMLMetadata() {
        let text = "---\ntitle: Hello\n---\n<meta name=\"author\" content=\"Jane\"><p>Hi</p>"
        XCTAssertEqual(clean(text), "<p>Hi</p>")
    }

    // MARK: Snapshot handling

    func testCleanRemovesDocumentMetadataWithCleanerID() {
        let result = cleaner.clean(
            snapshot(string: "<meta name=\"author\" content=\"Jane\">Hello"),
            manual: true
        )
        XCTAssertEqual(result?.text, "Hello")
        XCTAssertEqual(result?.cleaner, .documentMetadata)
        XCTAssertEqual(result?.automatic, false)
    }

    func testCleanReturnsNilWhenNothingIsRemoved() {
        XCTAssertNil(cleaner.clean(snapshot(string: "Hello world"), manual: false))
    }

    func testSkipsTIFFBearingClipboard() {
        let result = cleaner.clean(
            snapshot(types: [.string, .tiff], string: "<meta name=\"x\">Hello", hasTIFF: true),
            manual: true
        )
        XCTAssertNil(result)
    }

    func testSkipsSnapshotWithoutStringFlavor() {
        let result = cleaner.clean(
            snapshot(types: [.html], string: "<meta name=\"x\">Hello"),
            manual: true
        )
        XCTAssertNil(result)
    }
}
