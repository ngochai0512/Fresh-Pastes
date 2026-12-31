import AppKit
import Foundation

// MARK: - Cleaner catalogue

enum CleanerID: String, CaseIterable, Codable, Hashable {
    case richText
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
        self.stringData = pasteboardTypes.contains(.string) ? pasteboard.data(forType: .string) : nil
        self.stringFallback = pasteboardTypes.contains(.string) ? pasteboard.string(forType: .string) : nil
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
            stringFallback: text,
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

// MARK: - Registry

final class CleanerRegistry {
    /// Ordered pipeline of active cleaners.
    let cleaners: [ClipboardCleaner] = [RichTextCleaner()]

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
