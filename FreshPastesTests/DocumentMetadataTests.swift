import AppKit
import XCTest
@testable import FreshPastes

final class DocumentMetadataTests: XCTestCase {
    private let cleaner = DocumentMetadataCleaner()

    private func clean(_ text: String) -> String {
        DocumentMetadataCleaner.cleaning(text)
    }

    private func document(head: String = "", body: String = "") -> String {
        "<!DOCTYPE html><html><head>\(head)</head><body>\(body)</body></html>"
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
        let head = "<meta name=\"author\" content=\"Jane Doe\"><title>Page</title>"
        XCTAssertEqual(clean(document(head: head)), document(head: "<title>Page</title>"))
        XCTAssertEqual(
            clean(document(head: "<meta charset=\"utf-8\" />")),
            document()
        )
        XCTAssertEqual(
            clean(document(head: "<meta\n name=\"description\"\n content=\"Summary\">")),
            document()
        )
    }

    func testRemovesLinkAndBaseTags() {
        XCTAssertEqual(
            clean(document(head: "<link rel=\"canonical\" href=\"https://example.com/article\">")),
            document()
        )
        XCTAssertEqual(clean(document(head: "<base href=\"https://example.com/\">")), document())
    }

    func testRemovesJSONLDBlocksButKeepsOrdinaryScripts() {
        let jsonLD = document(head: "<script type=\"application/ld+json\">\n{\"@type\":\"Article\"}\n</script>")
        XCTAssertEqual(clean(jsonLD), document())

        let singleQuoted = document(head: "<script type='application/ld+json'>{\"@type\":\"Thing\"}</script>")
        XCTAssertEqual(clean(singleQuoted), document())

        let ordinary = document(head: "<script src=\"app.js\"></script>")
        XCTAssertEqual(clean(ordinary), ordinary)
        let otherType = document(head: "<script type=\"text/javascript\">x</script>")
        XCTAssertEqual(clean(otherType), otherType)
    }

    func testKeepsJSXComponentsAndCodeSnippets() {
        let linkComponent = "<nav><Link to=\"/home\">Home</Link></nav>"
        XCTAssertEqual(clean(linkComponent), linkComponent)
        XCTAssertNil(cleaner.clean(snapshot(string: linkComponent), manual: false))

        let lowercaseCode = "const head = <link rel=\"stylesheet\" href=\"app.css\" />"
        XCTAssertEqual(clean(lowercaseCode), lowercaseCode)

        let metaComponent = "const page = <><Meta name=\"author\" content=\"Jane\" /><Base href=\"/\" /></>"
        XCTAssertEqual(clean(metaComponent), metaComponent)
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
        let html = document(head: "<meta name=\"author\" content=\"Jane\">", body: "<p>Hi</p>")
        let text = "---\ntitle: Hello\n---\n\(html)"
        XCTAssertEqual(clean(text), document(body: "<p>Hi</p>"))
    }

    // MARK: Snapshot handling

    func testCleanRemovesDocumentMetadataWithCleanerID() {
        let html = document(head: "<meta name=\"author\" content=\"Jane\">", body: "Hello")
        let result = cleaner.clean(snapshot(string: html), manual: true)
        XCTAssertEqual(result?.text, document(body: "Hello"))
        XCTAssertEqual(result?.cleaner, .documentMetadata)
        XCTAssertEqual(result?.automatic, false)
    }

    func testCleanReturnsNilWhenNothingIsRemoved() {
        XCTAssertNil(cleaner.clean(snapshot(string: "Hello world"), manual: false))
    }

    func testSkipsTIFFBearingClipboard() {
        let html = document(head: "<meta name=\"x\">", body: "Hello")
        let result = cleaner.clean(
            snapshot(types: [.string, .tiff], string: html, hasTIFF: true),
            manual: true
        )
        XCTAssertNil(result)
    }

    func testSkipsSnapshotWithoutStringFlavor() {
        let html = document(head: "<meta name=\"x\">", body: "Hello")
        let result = cleaner.clean(
            snapshot(types: [.html], string: html),
            manual: true
        )
        XCTAssertNil(result)
    }
}
