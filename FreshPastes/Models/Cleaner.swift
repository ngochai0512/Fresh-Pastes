import AppKit
import Foundation

// MARK: - Cleaner catalogue

enum CleanerID: String, CaseIterable, Codable, Hashable {
    case richText
    case trackingLinks
    case aiWatermarks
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
            id: .aiWatermarks,
            title: "AI watermarks",
            blurb: "Removes hidden AI attribution comments and invisible Unicode watermarks",
            symbol: "eye.slash"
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

// MARK: - AI watermarks cleaner

/// Removes hidden text that attributes content to AI: invisible Unicode watermark
/// payloads (zero-width encodings, tag characters, variation selectors and other
/// format controls) plus HTML, Markdown and JSX comments that mention AI use.
/// Joiners and variation selectors that belong to emoji or non-Latin scripts are kept.
struct AIWatermarkCleaner: ClipboardCleaner {
    let id: CleanerID = .aiWatermarks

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

    /// Returns `text` with hidden watermark characters and AI attribution comments removed.
    static func cleaning(_ text: String) -> String {
        let withoutInvisibles = removingInvisibleCharacters(from: text)
        return removingHiddenAIAttribution(from: withoutInvisibles)
    }

    /// Returns `text` without hidden watermark characters. Zero-width joiners are
    /// kept between emoji, non-joiner is kept inside non-Latin words, and the two
    /// text/emoji variation selectors are kept only after an emoji.
    static func removingInvisibleCharacters(from text: String) -> String {
        guard containsCandidateScalar(in: text) else { return text }

        var result = String.UnicodeScalarView()
        result.reserveCapacity(text.unicodeScalars.count)
        var iterator = text.unicodeScalars.makeIterator()
        var previous: Unicode.Scalar?
        var current = iterator.next()

        while let scalar = current {
            let next = iterator.next()
            let keep: Bool
            switch scalar.value {
            case 0x200D:
                keep = previous?.properties.isEmoji == true && next?.properties.isEmoji == true
            case 0x200C:
                keep = previous?.properties.isAlphabetic == true
                    && next?.properties.isAlphabetic == true
                    && ((previous?.value ?? 0) > 0x7F || (next?.value ?? 0) > 0x7F)
            case 0xFE0E, 0xFE0F:
                keep = previous?.properties.isEmoji == true
            default:
                keep = !isHiddenScalar(scalar.value)
            }
            if keep {
                result.append(scalar)
            }
            previous = scalar
            current = next
        }

        return String(result)
    }

    /// Removes HTML (`<!-- … -->`), JSX (`{/* … */}`) and Markdown reference
    /// (`[//]: # (…)`) comments when their text mentions AI attribution.
    static func removingHiddenAIAttribution(from text: String) -> String {
        guard text.contains("<!--") || text.contains("{/*") || text.contains("[//]:") else {
            return text
        }

        let original = text as NSString
        var rangesToRemove: [NSRange] = []
        let fullRange = NSRange(location: 0, length: original.length)

        for regex in commentRegexes {
            for match in regex.matches(in: text, options: [], range: fullRange) {
                let contentRange = match.numberOfRanges > 1 ? match.range(at: 1) : match.range
                guard contentRange.location != NSNotFound else { continue }
                let content = original.substring(with: contentRange)
                if mentionsAI(content) {
                    rangesToRemove.append(match.range)
                }
            }
        }

        guard !rangesToRemove.isEmpty else { return text }
        let mutable = NSMutableString(string: text)
        for range in rangesToRemove.sorted(by: { $0.location > $1.location }) {
            mutable.replaceCharacters(in: range, with: "")
        }
        return mutable as String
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

    /// Whether a scalar is an invisible format control, filler, variation
    /// selector or tag character removed as a watermark.
    private static func isHiddenScalar(_ value: UInt32) -> Bool {
        switch value {
        case 0x00AD, 0x034F, 0x061C, 0x115F, 0x1160, 0x180E, 0x200B,
             0x200E, 0x200F, 0x3164, 0xFEFF, 0xFFA0, 0xFFF9, 0xFFFA, 0xFFFB:
            return true
        case 0x202A...0x202E, // bidi embedding and override controls
             0x2060...0x2064, // word joiner and invisible math operators
             0x2066...0x206F, // bidi isolates and deprecated format controls
             0xFE00...0xFE0D, // variation selectors 1-14
             0xE0000...0xE007F, // tag characters
             0xE0100...0xE01EF: // variation selectors supplement
            return true
        default:
            return false
        }
    }

    /// Compiled comment patterns; created once on first text that contains comment markup.
    private static let commentRegexes: [NSRegularExpression] = [
        "<!--(.*?)-->",
        "\\{/\\*(.*?)\\*/\\}",
        "(?m)^[ \\t]*\\[//\\]:[ \\t]*#?[ \\t]*\\(([^\\n]*)\\)[ \\t]*\\n?"
    ].compactMap { try? NSRegularExpression(pattern: $0, options: [.dotMatchesLineSeparators]) }

    /// Whether a hidden comment reads as an AI attribution or watermark.
    private static func mentionsAI(_ text: String) -> Bool {
        let lowercased = text.lowercased()
        for marker in attributionMarkers where lowercased.contains(marker) {
            return true
        }
        return false
    }

    private static let attributionMarkers = [
        "claude", "anthropic", "chatgpt", "openai", "gpt", "gemini", "copilot",
        "ai-generated", "ai generated", "generated by ai", "made by ai",
        "written by ai", "assisted by ai", "llm"
    ]
}

// MARK: - Registry

final class CleanerRegistry {
    /// Ordered pipeline of active cleaners.
    let cleaners: [ClipboardCleaner] = [
        RichTextCleaner(),
        TrackingLinksCleaner(),
        AIWatermarkCleaner()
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
