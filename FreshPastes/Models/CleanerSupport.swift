import Foundation

/// Shared regular-expression and UTF-16 range helpers used by metadata cleaners.
enum CleanerSupport {
    /// Whether the text looks like an HTML document rather than a code snippet or
    /// fragment, so HTML-only removals do not rewrite JSX or source code.
    static func looksLikeHTMLDocument(_ text: String) -> Bool {
        guard text.contains("<") else { return false }
        let lowercased = text.lowercased()
        if lowercased.contains("<!doctype html") {
            return true
        }
        return ["html", "head", "body"]
            .contains(where: { containsOpeningTag($0, in: lowercased) })
    }

    /// Whether the text contains `<name>` followed by an attribute separator,
    /// closing slash or tag end; `<header>` does not match `<head`.
    private static func containsOpeningTag(_ name: String, in text: String) -> Bool {
        let prefix = "<" + name
        var searchStart = text.startIndex
        while let range = text.range(of: prefix, range: searchStart..<text.endIndex) {
            let next = range.upperBound
            if next < text.endIndex {
                let character = text[next]
                if character == ">" || character == "/" || character.isWhitespace {
                    return true
                }
            }
            searchStart = text.index(after: range.lowerBound)
        }
        return false
    }

    /// Builds regular expressions from fixed patterns; invalid built-in patterns are
    /// skipped, matching the existing comment-pattern behavior.
    static func regexes(
        _ patterns: [String],
        options: NSRegularExpression.Options = [.dotMatchesLineSeparators]
    ) -> [NSRegularExpression] {
        patterns.compactMap { try? NSRegularExpression(pattern: $0, options: options) }
    }

    /// Returns `text` with UTF-16 ranges removed, merging overlaps and sorting before editing.
    static func removingRanges(_ ranges: [NSRange], from text: String) -> String {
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
}

extension NSRegularExpression {
    /// All matches of the pattern across the whole string.
    func allMatches(in string: String) -> [NSTextCheckingResult] {
        let range = NSRange(location: 0, length: (string as NSString).length)
        return matches(in: string, options: [], range: range)
    }
}

extension Array where Element == NSRegularExpression {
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
