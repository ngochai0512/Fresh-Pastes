import Foundation

/// Removes invisible Unicode controls that can carry hidden text or watermark
/// payloads. Joiners, variation selectors, subdivision flags and Mongolian
/// variation selectors are kept only in their legitimate script or emoji contexts;
/// narrow no-break spaces are normalized to regular spaces.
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

    /// Returns `text` without invisible or default-ignorable code points. Joiners
    /// stay inside emoji or Arabic/Indic script contexts, selectors and tags stay
    /// only in valid emoji, flag or Mongolian contexts, and U+202F becomes a space.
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
                keep = keepsZeroWidthJoiner(previousBase: previousBase, previous: previous, next: next)
            case 0x200C:
                keep = isScriptJoiner(previous: previous, next: next)
            case 0xFE0E, 0xFE0F:
                keep = keepsVariationSelector(selector: scalar, previous: previous, next: next)
            case 0x180B...0x180D, 0x180F:
                keep = isMongolianLetter(previous)
            case 0x202F:
                keep = true
            case 0xE0020...0xE007F:
                if let flagTagEnd, index < flagTagEnd {
                    keep = true
                } else {
                    keep = false
                }
            default:
                keep = !isHiddenScalar(scalar.value)
            }

            if scalar.value == 0x202F {
                result.append(regularSpace)
            } else if keep {
                result.append(scalar)
            }
            if scalar.value == 0x1F3F4,
               let end = subdivisionFlagEnd(startingAt: nextIndex, in: scalars) {
                flagTagEnd = end
            }
            previous = scalar
            // A variation selector or skin-tone modifier does not replace the emoji base.
            if scalar.value != 0xFE0E && scalar.value != 0xFE0F && !isEmojiModifier(scalar) {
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
            if isHiddenScalar(value)
                || value == 0x200C
                || value == 0x200D
                || value == 0x202F
                || value == 0xFE0E
                || value == 0xFE0F {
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

    /// Whether a joiner is inside a valid emoji ZWJ sequence or a script that uses
    /// joiners for shaping, such as Arabic or an Indic script.
    private static func keepsZeroWidthJoiner(
        previousBase: Unicode.Scalar?,
        previous: Unicode.Scalar?,
        next: Unicode.Scalar?
    ) -> Bool {
        let emojiSequence = isEmojiBase(previousBase) && isEmojiBase(next)
        return emojiSequence || isScriptJoiner(previous: previous, next: next)
    }

    /// Whether a variation selector belongs to an emoji base or a keycap sequence.
    private static func keepsVariationSelector(
        selector: Unicode.Scalar,
        previous: Unicode.Scalar?,
        next: Unicode.Scalar?
    ) -> Bool {
        guard let previous else { return false }
        if isKeycapBase(previous) {
            return selector.value == 0xFE0F && next?.value == 0x20E3
        }
        return isEmojiBase(previous)
    }

    /// Whether adjacent scalars are letters or marks in the same Arabic-script or
    /// Indic script range, where ZWJ and ZWNJ can control shaping.
    private static func isScriptJoiner(previous: Unicode.Scalar?, next: Unicode.Scalar?) -> Bool {
        guard let previous,
              let next,
              isScriptCharacter(previous),
              isScriptCharacter(next),
              let script = joinerScript(for: previous) else {
            return false
        }
        return joinerScript(for: next) == script
    }

    /// Whether a scalar is a letter or combining mark eligible for joiner context.
    private static func isScriptCharacter(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter,
             .nonspacingMark, .spacingMark, .enclosingMark:
            return true
        default:
            return false
        }
    }

    /// Script family for joiners that control Arabic shaping or Indic conjuncts.
    private static func joinerScript(for scalar: Unicode.Scalar?) -> JoinerScript? {
        guard let value = scalar?.value else { return nil }
        switch value {
        case 0x0600...0x06FF, 0x0750...0x077F, 0x0870...0x089F, 0x08A0...0x08FF,
             0xFB50...0xFDFF, 0xFE70...0xFEFF, 0x10EC0...0x10EFF:
            return .arabic
        case 0x0900...0x097F, 0x0980...0x09FF, 0x0A00...0x0A7F, 0x0A80...0x0AFF,
             0x0B00...0x0B7F, 0x0B80...0x0BFF, 0x0C00...0x0C7F, 0x0C80...0x0CFF,
             0x0D00...0x0D7F, 0x0D80...0x0DFF, 0xA8E0...0xA8FF, 0x11B00...0x11B5F:
            return .indic
        default:
            return nil
        }
    }

    /// Whether a scalar is an emoji base rather than a digit, keycap component or
    /// skin-tone modifier that can appear next to an emoji.
    private static func isEmojiBase(_ scalar: Unicode.Scalar?) -> Bool {
        guard let scalar else { return false }
        return scalar.properties.isEmoji
            && !isKeycapBase(scalar)
            && !isEmojiModifier(scalar)
            && scalar.value != 0x20E3
    }

    /// Whether a scalar is one of the ASCII keycap bases `0–9`, `#` or `*`.
    private static func isKeycapBase(_ scalar: Unicode.Scalar?) -> Bool {
        guard let value = scalar?.value else { return false }
        return value == 0x23 || value == 0x2A || (0x30...0x39).contains(value)
    }

    /// Whether a scalar is a Fitzpatrick skin-tone modifier.
    private static func isEmojiModifier(_ scalar: Unicode.Scalar?) -> Bool {
        guard let value = scalar?.value else { return false }
        return (0x1F3FB...0x1F3FF).contains(value)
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

    /// Script families whose letters may legitimately surround a zero-width joiner.
    private enum JoinerScript {
        case arabic
        case indic
    }

    /// Replacement for U+202F NARROW NO-BREAK SPACE so words do not concatenate.
    private static let regularSpace = Unicode.Scalar(UInt8(0x20))

    /// Tag-letter payloads for the three RGI subdivision flags: England, Scotland, Wales.
    private static let subdivisionFlagTags: [[UInt32]] = [
        [0xE0067, 0xE0062, 0xE0065, 0xE006E, 0xE0067],
        [0xE0067, 0xE0062, 0xE0073, 0xE0063, 0xE0074],
        [0xE0067, 0xE0062, 0xE0077, 0xE006C, 0xE0073]
    ]
}
