import Foundation

/// Removes markup that is hidden from rendered output: HTML, JSX and Markdown
/// comments, non-rendered HTML blocks, and elements marked hidden or styled invisible.
struct HiddenMarkupCleaner: ClipboardCleaner {
    let id: CleanerID = .hiddenMarkup

    func clean(_ snapshot: PasteboardSnapshot, manual: Bool) -> CleanedClipboard? {
        cleaningPlainText(snapshot, manual: manual) { Self.cleaning($0) }
    }

    /// Returns `text` with hidden markup blocks, comments and hidden elements removed.
    static func cleaning(_ text: String) -> String {
        removingHiddenMarkup(from: text)
    }

    /// Removes comments everywhere, then removes non-rendered HTML blocks and
    /// hidden elements only when the text looks like an HTML document rather than
    /// JSX or another code snippet.
    static func removingHiddenMarkup(from text: String) -> String {
        guard text.contains("<")
            || (text.contains("{") && text.contains("/*"))
            || text.contains("[//]:")
            || text.range(of: "[comment]:", options: .caseInsensitive) != nil else {
            return text
        }

        let isHTMLDocument = CleanerSupport.looksLikeHTMLDocument(text)
        let withoutBlocks = isHTMLDocument ? removingMatches(of: rawBlockRegexes, from: text) : text
        let withoutComments = removingMatches(of: commentRegexes, from: withoutBlocks)
        return isHTMLDocument ? removingHiddenElements(from: withoutComments) : withoutComments
    }

    /// Removes all matches of the given patterns, merging overlapping ranges.
    private static func removingMatches(of patterns: [NSRegularExpression], from text: String) -> String {
        let ranges = patterns.flatMap { pattern in
            pattern.allMatches(in: text).map(\.range)
        }
        return CleanerSupport.removingRanges(ranges, from: text)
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

        return CleanerSupport.removingRanges(rangesToRemove, from: text)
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

    /// Lowercase raw-text blocks whose contents are not rendered as ordinary page
    /// text; uppercase JSX components such as `<Script>` are left alone.
    private static let rawBlockRegexes = CleanerSupport.regexes([
        "(?s)<(script|style|template|noscript)\\b[^>]*>.*?</\\1\\s*>",
        "(?s)<(?:script|style|template|noscript)\\b[^>]*/>"
    ])

    /// HTML, JSX and Markdown reference-style comments.
    private static let commentRegexes = CleanerSupport.regexes([
        "(?is)<!--.*?-->",
        "(?is)\\{\\s*/\\*.*?\\*/\\s*\\}",
        "(?im)^[ \\t]*\\[(?:\\/\\/|comment)\\]:[ \\t]*(?:#|<>)[ \\t]*(?:\\([^\\n]*\\)|\"[^\"\\n]*\"|'[^'\\n]*')?[ \\t]*(?:\\r?\\n|$)"
    ])

    /// Start and end tags, with the tag name and attribute text captured.
    private static let tagRegexes = CleanerSupport.regexes([
        "<(/?)([A-Za-z][A-Za-z0-9:-]*)\\b([^>]*)>"
    ], options: [])

    /// Inline style declarations that hide the element or its text.
    private static let hiddenStyleRegexes = CleanerSupport.regexes([
        "(?i)display\\s*:\\s*none",
        "(?i)visibility\\s*:\\s*(?:hidden|collapse)",
        "(?i)opacity\\s*:\\s*0(?:\\.0+)?\\s*(?:;|!|$)",
        "(?i)font-size\\s*:\\s*0(?:\\.0+)?(?:[a-z%]+)?\\s*(?:;|!|$)",
        "(?i)mso-hide\\s*:\\s*all"
    ], options: [])
}
