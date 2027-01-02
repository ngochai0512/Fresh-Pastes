import Foundation

/// Removes invisible Unicode controls that can carry hidden text or watermark
/// payloads. ZWJ, ZWNJ, emoji variation selectors, subdivision flags and
/// Mongolian variation selectors are kept only in their legitimate contexts.
struct InvisibleUnicodeCleaner: ClipboardCleaner {
    let id: CleanerID = .invisibleUnicode

    func clean(_ snapshot: PasteboardSnapshot, manual: Bool) -> CleanedClipboard? {
        cleaningPlainText(snapshot, manual: manual) { Self.cleaning($0) }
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
