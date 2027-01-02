import Foundation

/// Removes document-level metadata that is invisible in rendered text: HTML meta,
/// link and base tags, JSON-LD blocks, and Markdown YAML or TOML front matter.
struct DocumentMetadataCleaner: ClipboardCleaner {
    let id: CleanerID = .documentMetadata

    func clean(_ snapshot: PasteboardSnapshot, manual: Bool) -> CleanedClipboard? {
        cleaningPlainText(snapshot, manual: manual) { Self.cleaning($0) }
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

    /// Removes HTML meta, link and base tags plus JSON-LD script blocks, but only
    /// from text that looks like an HTML document so JSX components stay intact.
    static func removingHTMLMetadata(from text: String) -> String {
        guard CleanerSupport.looksLikeHTMLDocument(text) else { return text }
        let ranges = htmlMetadataRegexes.flatMap { pattern in
            pattern.allMatches(in: text).map(\.range)
        }
        return CleanerSupport.removingRanges(ranges, from: text)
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
    private static let yamlFrontMatterRegexes = CleanerSupport.regexes([
        "\\A---[ \\t]*\\r?\\n(.*?)\\r?\\n---[ \\t]*(?:\\r?\\n|\\z)"
    ])

    /// TOML front matter delimited by `+++` at the start of the text.
    private static let tomlFrontMatterRegexes = CleanerSupport.regexes([
        "\\A\\+\\+\\+[ \\t]*\\r?\\n(.*?)\\r?\\n\\+\\+\\+[ \\t]*(?:\\r?\\n|\\z)"
    ])

    /// At least one top-level YAML-style `key:` line inside front matter.
    private static let yamlKeyRegexes = CleanerSupport.regexes([
        "(?m)^[ \\t]*[A-Za-z0-9_.-]+[ \\t]*:"
    ], options: [])

    /// At least one top-level TOML-style `key =` line inside front matter.
    private static let tomlKeyRegexes = CleanerSupport.regexes([
        "(?m)^[ \\t]*[A-Za-z0-9_.-]+[ \\t]*="
    ], options: [])

    /// Lowercase document-level HTML tags and JSON-LD blocks. Uppercase tags are
    /// left alone so JSX components such as `<Link>` are not mistaken for HTML.
    private static let htmlMetadataRegexes = CleanerSupport.regexes([
        "(?s)<meta\\b[^>]*>",
        "(?s)<link\\b[^>]*>",
        "(?s)<base\\b[^>]*>",
        "(?s)<script\\b(?=[^>]*\\b(?i:type)\\s*=\\s*[\"']?(?i:application/ld\\+json)[\"']?)[^>]*>.*?</script\\s*>"
    ])
}
