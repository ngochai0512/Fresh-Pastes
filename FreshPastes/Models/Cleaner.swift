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

extension ClipboardCleaner {
    /// Applies a pure text transform to a plain-string, non-TIFF clipboard and
    /// returns nil when the transform leaves the text unchanged.
    func cleaningPlainText(
        _ snapshot: PasteboardSnapshot,
        manual: Bool,
        using transform: (String) -> String
    ) -> CleanedClipboard? {
        guard !snapshot.hasTIFF, snapshot.types.contains(.string), let text = snapshot.plainString else {
            return nil
        }
        let cleaned = transform(text)
        guard cleaned != text else { return nil }
        return CleanedClipboard(
            text: cleaned,
            cleaner: id,
            beforeFlavorCount: snapshot.types.count,
            automatic: !manual
        )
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
