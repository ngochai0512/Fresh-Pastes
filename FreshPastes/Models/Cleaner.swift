import AppKit
import Foundation

// MARK: - Cleaner catalogue

enum CleanerID: String, CaseIterable, Codable, Hashable {
    case richText
    case trackingLinks
    case invisibleUnicode
    case hiddenMarkup
    case documentMetadata

    /// Cleaner IDs stored by earlier releases and the current cleaners that replace them.
    private static let legacyMappings: [String: [CleanerID]] = [
        "aiWatermarks": [.invisibleUnicode, .hiddenMarkup]
    ]

    /// Expands retired cleaner IDs from saved preferences and drops unknown values.
    static func migratingLegacy(_ rawValues: [String]) -> [CleanerID] {
        var seen: Set<CleanerID> = []
        var result: [CleanerID] = []
        for rawValue in rawValues {
            let ids: [CleanerID]
            if let mapped = legacyMappings[rawValue] {
                ids = mapped
            } else if let id = CleanerID(rawValue: rawValue) {
                ids = [id]
            } else {
                ids = []
            }
            for id in ids where seen.insert(id).inserted {
                result.append(id)
            }
        }
        return result
    }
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
            blurb: "Turns RTF, RTFD and HTML clipboard text into clean UTF-8 plain text",
            symbol: "textformat"
        ),
        CleanerInfo(
            id: .trackingLinks,
            title: "Tracking links",
            blurb: "Strips utm_* and click IDs from links in copied text",
            symbol: "link"
        ),
        CleanerInfo(
            id: .invisibleUnicode,
            title: "Invisible Unicode",
            blurb: "Removes zero-width, bidi, tag and other hidden Unicode characters",
            symbol: "eye.slash"
        ),
        CleanerInfo(
            id: .hiddenMarkup,
            title: "Hidden markup & comments",
            blurb: "Strips hidden comments, invisible HTML elements and script blocks",
            symbol: "chevron.left.forwardslash.chevron.right"
        ),
        CleanerInfo(
            id: .documentMetadata,
            title: "Document metadata",
            blurb: "Removes HTML meta tags, JSON-LD and Markdown front matter",
            symbol: "doc.text"
        )
    ]

    static func info(for id: CleanerID) -> CleanerInfo {
        all.first(where: { $0.id == id }) ?? all[0]
    }
}

// MARK: - Clipboard snapshot

/// Immutable picture of the general pasteboard at one moment. Only the flavors the
/// current cleaner family can use are read; the text never leaves this process.
struct PasteboardSnapshot {
    let changeCount: Int
    let types: [NSPasteboard.PasteboardType]
    let stringData: Data?
    let stringFallback: String?
    let rtfData: Data?
    let rtfdData: Data?
    let htmlData: Data?
    let hasTIFF: Bool

    init(pasteboard: NSPasteboard) {
        let pasteboardTypes = pasteboard.types ?? []
        self.changeCount = pasteboard.changeCount
        self.types = pasteboardTypes
        self.hasTIFF = pasteboardTypes.contains(.tiff)

        // Read the plain string once; only fall back to the string accessor when
        // no data representation is available. This avoids holding two copies.
        let hasString = pasteboardTypes.contains(.string)
        let data = hasString ? pasteboard.data(forType: .string) : nil
        self.stringData = data
        self.stringFallback = hasString && data == nil ? pasteboard.string(forType: .string) : nil

        self.rtfData = pasteboardTypes.contains(.rtf) ? pasteboard.data(forType: .rtf) : nil
        self.rtfdData = pasteboardTypes.contains(.rtfd) ? pasteboard.data(forType: .rtfd) : nil
        self.htmlData = pasteboardTypes.contains(.html) ? pasteboard.data(forType: .html) : nil
    }

    init(
        changeCount: Int,
        types: [NSPasteboard.PasteboardType],
        stringData: Data?,
        stringFallback: String?,
        rtfData: Data?,
        rtfdData: Data?,
        htmlData: Data?,
        hasTIFF: Bool
    ) {
        self.changeCount = changeCount
        self.types = types
        self.stringData = stringData
        self.stringFallback = stringFallback
        self.rtfData = rtfData
        self.rtfdData = rtfdData
        self.htmlData = htmlData
        self.hasTIFF = hasTIFF
    }

    var plainString: String? {
        if let stringData, let decoded = String(data: stringData, encoding: Mechanics.stringEncoding) {
            return decoded
        }
        return stringFallback
    }

    /// Snapshot for the next cleaner in a chain: only a plain UTF-8 string remains.
    func replacingWithPlainText(_ text: String) -> PasteboardSnapshot {
        PasteboardSnapshot(
            changeCount: changeCount,
            types: [.string],
            stringData: text.data(using: .utf8),
            stringFallback: nil,
            rtfData: nil,
            rtfdData: nil,
            htmlData: nil,
            hasTIFF: false
        )
    }
}

// MARK: - Cleaner protocol

struct CleanedClipboard {
    let text: String
    let cleaner: CleanerID
    let beforeFlavorCount: Int
    let automatic: Bool
}

/// One metadata cleaning rule. To add a cleaner, implement this protocol, append the
/// cleaner to `CleanerRegistry.cleaners`, and add its catalogue entry to
/// `CleanerInfo.all`; polling, manual cleaning, UI and persistence follow automatically.
protocol ClipboardCleaner {
    var id: CleanerID { get }
    func clean(_ snapshot: PasteboardSnapshot, manual: Bool) -> CleanedClipboard?
}

// MARK: - Rich text cleaner

struct RichTextCleaner: ClipboardCleaner {
    let id: CleanerID = .richText

    private static let richTypes: Set<NSPasteboard.PasteboardType> = [.rtf, .rtfd, .html]

    func clean(_ snapshot: PasteboardSnapshot, manual: Bool) -> CleanedClipboard? {
        // Leave TIFF-bearing clipboards (screenshots, images, rich content carrying a
        // preview bitmap) completely untouched.
        guard !snapshot.hasTIFF else { return nil }
        guard snapshot.types.contains(where: { Self.richTypes.contains($0) }) else { return nil }

        // Automatic cleaning requires a plain-string flavor and decodes it as UTF-8;
        // plain text is never altered.
        if snapshot.types.contains(.string) {
            if let data = snapshot.stringData {
                guard let text = String(data: data, encoding: Mechanics.stringEncoding) else { return nil }
                return CleanedClipboard(
                    text: text,
                    cleaner: id,
                    beforeFlavorCount: snapshot.types.count,
                    automatic: !manual
                )
            }
            if let fallback = snapshot.stringFallback {
                return CleanedClipboard(
                    text: fallback,
                    cleaner: id,
                    beforeFlavorCount: snapshot.types.count,
                    automatic: !manual
                )
            }
        }

        // Manual cleaning can additionally derive plain text from rich data when no
        // string flavor was offered; automatic polling keeps the stricter rule above.
        guard manual else { return nil }
        let derived: String?
        if let rtfdData = snapshot.rtfdData {
            derived = attributedString(from: rtfdData, type: .rtfd)?.string
        } else if let rtfData = snapshot.rtfData {
            derived = attributedString(from: rtfData, type: .rtf)?.string
        } else if let htmlData = snapshot.htmlData {
            derived = attributedString(from: htmlData, type: .html)?.string
        } else {
            derived = nil
        }
        guard let derived else { return nil }
        return CleanedClipboard(
            text: derived,
            cleaner: id,
            beforeFlavorCount: snapshot.types.count,
            automatic: false
        )
    }

    private func attributedString(from data: Data, type: NSAttributedString.DocumentType) -> NSAttributedString? {
        // Malformed rich text is simply skipped and the clipboard stays unchanged.
        try? NSAttributedString(
            data: data,
            options: [.documentType: type],
            documentAttributes: nil
        )
    }
}

// MARK: - Tracking links cleaner

/// Removes marketing and click-tracking query parameters from HTTP(S) links found
/// in plain clipboard text.
struct TrackingLinksCleaner: ClipboardCleaner {
    let id: CleanerID = .trackingLinks

    /// Exact query parameter names stripped regardless of case.
    private static let trackingNames: Set<String> = [
        "fbclid", "gclid", "dclid", "gbraid", "wbraid", "msclkid", "twclid", "ttclid",
        "li_fat_id", "mc_cid", "mc_eid", "mkt_tok", "igshid", "yclid", "rb_clickid",
        "s_cid", "vero_id", "vero_conv", "wickedid", "oly_enc_id", "oly_anon_id",
        "_openstat", "__hstc", "__hssc", "__hsfp", "hsctatracking", "_ga", "_gl",
        "sc_cid"
    ]

    /// Query parameter prefixes that mark tracking fields.
    private static let trackingPrefixes = ["utm_", "hsa_", "mtm_", "pk_"]

    /// Shared link detector; building one per clean would allocate on every paste.
    private static let linkDetector = try? NSDataDetector(
        types: NSTextCheckingResult.CheckingType.link.rawValue
    )

    func clean(_ snapshot: PasteboardSnapshot, manual: Bool) -> CleanedClipboard? {
        guard !snapshot.hasTIFF, snapshot.types.contains(.string), let text = snapshot.plainString else {
            return nil
        }
        let cleaned = Self.removingTrackingParameters(from: text)
        guard cleaned != text else { return nil }
        return CleanedClipboard(
            text: cleaned,
            cleaner: id,
            beforeFlavorCount: snapshot.types.count,
            automatic: !manual
        )
    }

    /// Returns `text` with tracked query parameters removed from every detected
    /// HTTP(S) link, or the same text when nothing changed.
    static func removingTrackingParameters(from text: String) -> String {
        // Tracking parameters only exist in a query string, so skip the detector
        // (and its framework load) for text with no question mark.
        guard text.contains("?") else { return text }
        guard let detector = linkDetector else { return text }
        let range = NSRange(location: 0, length: (text as NSString).length)
        let matches = detector.matches(in: text, options: [], range: range)

        var replacements: [(range: NSRange, text: String)] = []
        for match in matches {
            guard let url = match.url,
                  let scheme = url.scheme?.lowercased(),
                  scheme == "http" || scheme == "https",
                  let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
                  let items = components.queryItems,
                  !items.isEmpty else {
                continue
            }

            let kept = items.filter { item in
                let name = item.name.lowercased()
                return !Self.trackingNames.contains(name)
                    && !Self.trackingPrefixes.contains(where: { name.hasPrefix($0) })
            }
            guard kept.count != items.count else { continue }

            var cleaned = components
            cleaned.queryItems = kept.isEmpty ? nil : kept
            guard let replacement = cleaned.string, replacement != url.absoluteString else { continue }
            replacements.append((match.range, replacement))
        }

        guard !replacements.isEmpty else { return text }
        let mutable = NSMutableString(string: text)
        for replacement in replacements.reversed() {
            mutable.replaceCharacters(in: replacement.range, with: replacement.text)
        }
        return mutable as String
    }
}

// MARK: - Invisible Unicode cleaner

/// Removes invisible Unicode controls that can carry hidden text or watermark
/// payloads. ZWJ, ZWNJ, emoji variation selectors, subdivision flags and
/// Mongolian variation selectors are kept only in their legitimate contexts.
struct InvisibleUnicodeCleaner: ClipboardCleaner {
    let id: CleanerID = .invisibleUnicode

    func clean(_ snapshot: PasteboardSnapshot, manual: Bool) -> CleanedClipboard? {
        guard !snapshot.hasTIFF, snapshot.types.contains(.string), let text = snapshot.plainString else {
            return nil
        }
        let cleaned = Self.cleaning(text)
        guard cleaned != text else { return nil }
        return CleanedClipboard(
            text: cleaned,
            cleaner: id,
            beforeFlavorCount: snapshot.types.count,
            automatic: !manual
        )
    }

    /// Returns `text` without hidden Unicode characters, preserving valid emoji,
    /// script and Mongolian variation contexts.
    static func cleaning(_ text: String) -> String {
        removingInvisibleCharacters(from: text)
    }

    /// Returns `text` without invisible or default-ignorable code points. A ZWJ
    /// stays inside emoji sequences, ZWNJ stays between non-Latin letters, and
    /// selectors and tags stay only when part of a valid emoji or Mongolian sequence.
    static func removingInvisibleCharacters(from text: String) -> String {
        guard containsCandidateScalar(in: text) else { return text }

        let scalars = text.unicodeScalars
        var result = String.UnicodeScalarView()
        result.reserveCapacity(scalars.count)
        var index = scalars.startIndex
        var previous: Unicode.Scalar?
        var previousBase: Unicode.Scalar?
        var flagTagEnd: String.UnicodeScalarView.Index?

        while index < scalars.endIndex {
            let scalar = scalars[index]
            let nextIndex = scalars.index(after: index)
            let next = nextIndex < scalars.endIndex ? scalars[nextIndex] : nil
            let keep: Bool

            switch scalar.value {
            case 0x200D:
                // A preceding emoji variation selector does not change the base emoji.
                keep = previousBase?.properties.isEmoji == true && next?.properties.isEmoji == true
            case 0x200C:
                keep = previous?.properties.isAlphabetic == true
                    && next?.properties.isAlphabetic == true
                    && ((previous?.value ?? 0) > 0x7F || (next?.value ?? 0) > 0x7F)
            case 0xFE0E, 0xFE0F:
                keep = previous?.properties.isEmoji == true
            case 0x180B...0x180D, 0x180F:
                keep = isMongolianLetter(previous)
            case 0xE0020...0xE007F:
                if let flagTagEnd, index < flagTagEnd {
                    keep = true
                } else {
                    keep = false
                }
            default:
                keep = !isHiddenScalar(scalar.value)
            }

            if keep {
                result.append(scalar)
            }
            if scalar.value == 0x1F3F4,
               let end = subdivisionFlagEnd(startingAt: nextIndex, in: scalars) {
                flagTagEnd = end
            }
            previous = scalar
            if scalar.value != 0xFE0E && scalar.value != 0xFE0F {
                previousBase = scalar
            }
            index = nextIndex
        }

        return String(result)
    }

    /// Fast pre-scan so ordinary text skips building a new string at all.
    private static func containsCandidateScalar(in text: String) -> Bool {
        for scalar in text.unicodeScalars {
            let value = scalar.value
            if isHiddenScalar(value) || value == 0x200C || value == 0x200D || value == 0xFE0E || value == 0xFE0F {
                return true
            }
        }
        return false
    }

    /// Whether a scalar is invisible, a format control, a filler, a variation
    /// selector, a tag character or an unassigned default-ignorable code point.
    private static func isHiddenScalar(_ value: UInt32) -> Bool {
        switch value {
        case 0x00AD, 0x034F, 0x061C, 0x115F, 0x1160, 0x17B4, 0x17B5,
             0x180E, 0x200B, 0x200E, 0x200F, 0x3164, 0xFEFF, 0xFFA0:
            return true
        case 0x180B...0x180D, // Mongolian free variation selectors, kept after Mongolian letters
             0x180F,
             0x202A...0x202E, // bidi embedding and override controls
             0x2060...0x206F, // word joiner, invisible operators, bidi isolates, deprecated controls
             0xFE00...0xFE0D, // variation selectors 1-14
             0xFFF0...0xFFFB, // unassigned default-ignorables and annotation controls
             0xE0000...0xE0FFF: // tag characters, variation selectors supplement and unassigned ranges
            return true
        default:
            return false
        }
    }

    /// Whether a scalar is a Mongolian letter that may carry free variation selectors.
    private static func isMongolianLetter(_ scalar: Unicode.Scalar?) -> Bool {
        guard let scalar, scalar.properties.isAlphabetic else { return false }
        return scalar.properties.name?.hasPrefix("MONGOLIAN") == true
    }

    /// Returns the index just past a valid England, Scotland or Wales tag sequence
    /// immediately following a black flag; other tag payloads are removed.
    private static func subdivisionFlagEnd(
        startingAt start: String.UnicodeScalarView.Index,
        in scalars: String.UnicodeScalarView
    ) -> String.UnicodeScalarView.Index? {
        for tagSequence in subdivisionFlagTags {
            var index = start
            var matches = true
            for value in tagSequence {
                guard index < scalars.endIndex, scalars[index].value == value else {
                    matches = false
                    break
                }
                index = scalars.index(after: index)
            }
            if matches, index < scalars.endIndex, scalars[index].value == 0xE007F {
                return scalars.index(after: index)
            }
        }
        return nil
    }

    /// Tag-letter payloads for the three RGI subdivision flags: England, Scotland, Wales.
    private static let subdivisionFlagTags: [[UInt32]] = [
        [0xE0067, 0xE0062, 0xE0065, 0xE006E, 0xE0067],
        [0xE0067, 0xE0062, 0xE0073, 0xE0063, 0xE0074],
        [0xE0067, 0xE0062, 0xE0077, 0xE006C, 0xE0073]
    ]
}

// MARK: - Hidden markup cleaner

/// Removes markup that is hidden from rendered output: HTML, JSX and Markdown
/// comments, non-rendered HTML blocks, and elements marked hidden or styled invisible.
struct HiddenMarkupCleaner: ClipboardCleaner {
    let id: CleanerID = .hiddenMarkup

    func clean(_ snapshot: PasteboardSnapshot, manual: Bool) -> CleanedClipboard? {
        guard !snapshot.hasTIFF, snapshot.types.contains(.string), let text = snapshot.plainString else {
            return nil
        }
        let cleaned = Self.cleaning(text)
        guard cleaned != text else { return nil }
        return CleanedClipboard(
            text: cleaned,
            cleaner: id,
            beforeFlavorCount: snapshot.types.count,
            automatic: !manual
        )
    }

    /// Returns `text` with hidden markup blocks, comments and hidden elements removed.
    static func cleaning(_ text: String) -> String {
        removingHiddenMarkup(from: text)
    }

    /// Removes non-rendered HTML blocks first, then comments, then elements whose
    /// `hidden` attribute, hidden input type or inline style makes them invisible.
    static func removingHiddenMarkup(from text: String) -> String {
        guard text.contains("<")
            || (text.contains("{") && text.contains("/*"))
            || text.contains("[//]:")
            || text.range(of: "[comment]:", options: .caseInsensitive) != nil else {
            return text
        }

        let withoutBlocks = removingMatches(of: rawBlockRegexes, from: text)
        let withoutComments = removingMatches(of: commentRegexes, from: withoutBlocks)
        return removingHiddenElements(from: withoutComments)
    }

    /// Removes all matches of the given patterns, merging overlapping ranges.
    private static func removingMatches(of patterns: [NSRegularExpression], from text: String) -> String {
        let ranges = patterns.flatMap { pattern in
            pattern.allMatches(in: text).map(\.range)
        }
        return removingRanges(ranges, from: text)
    }

    /// Scans HTML-style tags and removes paired hidden elements, hidden void tags
    /// and explicitly hidden input elements.
    private static func removingHiddenElements(from text: String) -> String {
        guard text.contains("<"), let tagPattern = tagRegexes.first else { return text }

        let original = text as NSString
        var stack: [OpenElement] = []
        var rangesToRemove: [NSRange] = []

        for match in tagPattern.allMatches(in: text) {
            let nameRange = match.range(at: 2)
            guard nameRange.location != NSNotFound else { continue }
            let name = original.substring(with: nameRange).lowercased()
            let rawAttributes = original.substring(with: match.range(at: 3))
            let attributes = parsedAttributes(from: rawAttributes)
            let isClosing = match.range(at: 1).length > 0

            if isClosing {
                guard let matchingIndex = stack.lastIndex(where: { $0.name == name }) else { continue }
                while stack.count > matchingIndex {
                    let frame = stack.removeLast()
                    if frame.isHidden {
                        let end = NSMaxRange(match.range)
                        rangesToRemove.append(
                            NSRange(location: frame.tagRange.location, length: end - frame.tagRange.location)
                        )
                    }
                }
                continue
            }

            let trimmedAttributes = rawAttributes.trimmingCharacters(in: .whitespacesAndNewlines)
            let isSelfContained = voidElements.contains(name) || trimmedAttributes.hasSuffix("/")
            let isHidden = isHiddenElement(tag: name, attributes: attributes)

            if isSelfContained {
                if isHidden {
                    rangesToRemove.append(match.range)
                }
            } else {
                stack.append(OpenElement(name: name, tagRange: match.range, isHidden: isHidden))
            }
        }

        // An unclosed hidden tag still hides its own tag, but its text is kept
        // because removing everything to the end of the text would be destructive.
        for frame in stack where frame.isHidden {
            rangesToRemove.append(frame.tagRange)
        }

        return removingRanges(rangesToRemove, from: text)
    }

    /// Whether an element is hidden by its `hidden` attribute, `type="hidden"` on
    /// an input, or an inline style that makes content invisible.
    private static func isHiddenElement(tag: String, attributes: [String: String]) -> Bool {
        if attributes["hidden"] != nil {
            return true
        }
        if tag == "input", attributes["type"]?.lowercased() == "hidden" {
            return true
        }
        guard let style = attributes["style"] else { return false }
        return hiddenStyleRegexes.containsMatch(in: style)
    }

    /// Parses tag attribute names and values, ignoring lookalikes inside quoted
    /// values; boolean attributes map to an empty string.
    private static func parsedAttributes(from attributes: String) -> [String: String] {
        var result: [String: String] = [:]
        let characters = Array(attributes)
        var index = characters.startIndex

        while index < characters.endIndex {
            while index < characters.endIndex, characters[index].isWhitespace || characters[index] == "/" {
                index += 1
            }
            guard index < characters.endIndex else { break }

            let nameStart = index
            while index < characters.endIndex,
                  !characters[index].isWhitespace,
                  characters[index] != "=",
                  characters[index] != "/" {
                index += 1
            }
            let name = String(characters[nameStart..<index]).lowercased()
            while index < characters.endIndex, characters[index].isWhitespace {
                index += 1
            }

            var value = ""
            if index < characters.endIndex, characters[index] == "=" {
                index += 1
                while index < characters.endIndex, characters[index].isWhitespace {
                    index += 1
                }
                if index < characters.endIndex, characters[index] == "\"" || characters[index] == "'" {
                    let quote = characters[index]
                    index += 1
                    let valueStart = index
                    while index < characters.endIndex, characters[index] != quote {
                        index += 1
                    }
                    value = String(characters[valueStart..<index])
                    if index < characters.endIndex {
                        index += 1
                    }
                } else {
                    let valueStart = index
                    while index < characters.endIndex, !characters[index].isWhitespace {
                        index += 1
                    }
                    value = String(characters[valueStart..<index])
                    if index == characters.endIndex, value.hasSuffix("/") {
                        value.removeLast()
                    }
                }
            }

            if !name.isEmpty, result[name] == nil {
                result[name] = value
            }
        }
        return result
    }

    /// An open non-void element tracked while matching closing tags.
    private struct OpenElement {
        let name: String
        let tagRange: NSRange
        let isHidden: Bool
    }

    /// HTML void elements that never take a closing tag.
    private static let voidElements: Set<String> = [
        "area", "base", "br", "col", "embed", "hr", "img", "input",
        "link", "meta", "param", "source", "track", "wbr"
    ]

    /// Raw-text blocks whose contents are not rendered as ordinary page text.
    private static let rawBlockRegexes = makeRegexes([
        "(?is)<(script|style|template|noscript)\\b[^>]*>.*?</\\1\\s*>",
        "(?is)<(?:script|style|template|noscript)\\b[^>]*/>"
    ])

    /// HTML, JSX and Markdown reference-style comments.
    private static let commentRegexes = makeRegexes([
        "(?is)<!--.*?-->",
        "(?is)\\{\\s*/\\*.*?\\*/\\s*\\}",
        "(?im)^[ \\t]*\\[(?:\\/\\/|comment)\\]:[ \\t]*(?:#|<>)[ \\t]*(?:\\([^\\n]*\\)|\"[^\"\\n]*\"|'[^'\\n]*')?[ \\t]*(?:\\r?\\n|$)"
    ])

    /// Start and end tags, with the tag name and attribute text captured.
    private static let tagRegexes = makeRegexes([
        "<(/?)([A-Za-z][A-Za-z0-9:-]*)\\b([^>]*)>"
    ], options: [])

    /// Inline style declarations that hide the element or its text.
    private static let hiddenStyleRegexes = makeRegexes([
        "(?i)display\\s*:\\s*none",
        "(?i)visibility\\s*:\\s*(?:hidden|collapse)",
        "(?i)opacity\\s*:\\s*0(?:\\.0+)?\\s*(?:;|!|$)",
        "(?i)font-size\\s*:\\s*0(?:\\.0+)?(?:[a-z%]+)?\\s*(?:;|!|$)",
        "(?i)mso-hide\\s*:\\s*all"
    ], options: [])
}

// MARK: - Document metadata cleaner

/// Removes document-level metadata that is invisible in rendered text: HTML meta,
/// link and base tags, JSON-LD blocks, and Markdown YAML or TOML front matter.
struct DocumentMetadataCleaner: ClipboardCleaner {
    let id: CleanerID = .documentMetadata

    func clean(_ snapshot: PasteboardSnapshot, manual: Bool) -> CleanedClipboard? {
        guard !snapshot.hasTIFF, snapshot.types.contains(.string), let text = snapshot.plainString else {
            return nil
        }
        let cleaned = Self.cleaning(text)
        guard cleaned != text else { return nil }
        return CleanedClipboard(
            text: cleaned,
            cleaner: id,
            beforeFlavorCount: snapshot.types.count,
            automatic: !manual
        )
    }

    /// Returns `text` with Markdown front matter and HTML metadata tags removed.
    static func cleaning(_ text: String) -> String {
        let withoutFrontMatter = removingMarkdownFrontMatter(from: text)
        return removingHTMLMetadata(from: withoutFrontMatter)
    }

    /// Removes YAML (`---`) or TOML (`+++`) front matter at the very start of the
    /// text when it contains at least one key-value line, preserving horizontal rules.
    static func removingMarkdownFrontMatter(from text: String) -> String {
        if text.hasPrefix("---"),
           let pattern = yamlFrontMatterRegexes.first,
           let keyPattern = yamlKeyRegexes.first,
           let result = removingFrontMatter(matching: pattern, keyPattern: keyPattern, from: text) {
            return result
        }
        if text.hasPrefix("+++"),
           let pattern = tomlFrontMatterRegexes.first,
           let keyPattern = tomlKeyRegexes.first,
           let result = removingFrontMatter(matching: pattern, keyPattern: keyPattern, from: text) {
            return result
        }
        return text
    }

    /// Removes HTML meta, link and base tags plus JSON-LD script blocks.
    static func removingHTMLMetadata(from text: String) -> String {
        guard text.contains("<") else { return text }
        let ranges = htmlMetadataRegexes.flatMap { pattern in
            pattern.allMatches(in: text).map(\.range)
        }
        return removingRanges(ranges, from: text)
    }

    /// Returns the text without a matching front-matter block when its body has a key line.
    private static func removingFrontMatter(
        matching pattern: NSRegularExpression,
        keyPattern: NSRegularExpression,
        from text: String
    ) -> String? {
        let original = text as NSString
        let fullRange = NSRange(location: 0, length: original.length)
        guard let match = pattern.firstMatch(in: text, options: [], range: fullRange) else {
            return nil
        }
        let contentRange = match.range(at: 1)
        guard contentRange.location != NSNotFound else { return nil }
        let content = original.substring(with: contentRange)
        let contentRangeInContent = NSRange(location: 0, length: (content as NSString).length)
        guard keyPattern.firstMatch(in: content, options: [], range: contentRangeInContent) != nil else {
            return nil
        }
        return original.replacingCharacters(in: match.range, with: "")
    }

    /// YAML front matter delimited by `---` at the start of the text.
    private static let yamlFrontMatterRegexes = makeRegexes([
        "\\A---[ \\t]*\\r?\\n(.*?)\\r?\\n---[ \\t]*(?:\\r?\\n|\\z)"
    ])

    /// TOML front matter delimited by `+++` at the start of the text.
    private static let tomlFrontMatterRegexes = makeRegexes([
        "\\A\\+\\+\\+[ \\t]*\\r?\\n(.*?)\\r?\\n\\+\\+\\+[ \\t]*(?:\\r?\\n|\\z)"
    ])

    /// At least one top-level YAML-style `key:` line inside front matter.
    private static let yamlKeyRegexes = makeRegexes([
        "(?m)^[ \\t]*[A-Za-z0-9_.-]+[ \\t]*:"
    ], options: [])

    /// At least one top-level TOML-style `key =` line inside front matter.
    private static let tomlKeyRegexes = makeRegexes([
        "(?m)^[ \\t]*[A-Za-z0-9_.-]+[ \\t]*="
    ], options: [])

    /// Document-level HTML tags and JSON-LD script blocks.
    private static let htmlMetadataRegexes = makeRegexes([
        "(?is)<meta\\b[^>]*>",
        "(?is)<link\\b[^>]*>",
        "(?is)<base\\b[^>]*>",
        "(?is)<script\\b(?=[^>]*\\btype\\s*=\\s*[\"']?application/ld\\+json[\"']?)[^>]*>.*?</script\\s*>"
    ])
}

// MARK: - Shared regex helpers

/// Builds regular expressions from fixed patterns; invalid built-in patterns are
/// skipped, matching the existing comment-pattern behavior.
private func makeRegexes(
    _ patterns: [String],
    options: NSRegularExpression.Options = [.dotMatchesLineSeparators]
) -> [NSRegularExpression] {
    patterns.compactMap { try? NSRegularExpression(pattern: $0, options: options) }
}

/// Returns `text` with UTF-16 ranges removed, merging overlaps and sorting before editing.
private func removingRanges(_ ranges: [NSRange], from text: String) -> String {
    guard !ranges.isEmpty else { return text }
    let sorted = ranges.sorted { $0.location < $1.location }
    var merged: [NSRange] = []
    for range in sorted {
        if let last = merged.last, range.location <= NSMaxRange(last) {
            let end = max(NSMaxRange(last), NSMaxRange(range))
            merged[merged.count - 1] = NSRange(location: last.location, length: end - last.location)
        } else {
            merged.append(range)
        }
    }

    let mutable = NSMutableString(string: text)
    for range in merged.reversed() {
        mutable.replaceCharacters(in: range, with: "")
    }
    return mutable as String
}

private extension NSRegularExpression {
    /// All matches of the pattern across the whole string.
    func allMatches(in string: String) -> [NSTextCheckingResult] {
        let range = NSRange(location: 0, length: (string as NSString).length)
        return matches(in: string, options: [], range: range)
    }
}

private extension Array where Element == NSRegularExpression {
    /// All matches from every pattern, in pattern order.
    func allMatches(in string: String) -> [NSTextCheckingResult] {
        flatMap { $0.allMatches(in: string) }
    }

    /// First match from the first pattern that matches anywhere in the string.
    func firstMatch(in string: String) -> NSTextCheckingResult? {
        let range = NSRange(location: 0, length: (string as NSString).length)
        for regex in self {
            if let match = regex.firstMatch(in: string, options: [], range: range) {
                return match
            }
        }
        return nil
    }

    /// Whether any pattern matches anywhere in the string.
    func containsMatch(in string: String) -> Bool {
        firstMatch(in: string) != nil
    }
}

// MARK: - Registry

final class CleanerRegistry {
    /// Ordered pipeline of active cleaners.
    let cleaners: [ClipboardCleaner] = [
        RichTextCleaner(),
        TrackingLinksCleaner(),
        InvisibleUnicodeCleaner(),
        DocumentMetadataCleaner(),
        HiddenMarkupCleaner()
    ]

    func clean(snapshot: PasteboardSnapshot, enabled: Set<CleanerID>, manual: Bool) -> CleanedClipboard? {
        var current = snapshot
        var finalText: String?
        var lastCleaner: CleanerID?
        var changed = false

        for cleaner in cleaners where enabled.contains(cleaner.id) {
            guard let result = cleaner.clean(current, manual: manual) else { continue }
            current = current.replacingWithPlainText(result.text)
            finalText = result.text
            lastCleaner = cleaner.id
            changed = true
        }

        guard changed, let finalText, let lastCleaner else { return nil }
        return CleanedClipboard(
            text: finalText,
            cleaner: lastCleaner,
            beforeFlavorCount: snapshot.types.count,
            automatic: !manual
        )
    }
}
