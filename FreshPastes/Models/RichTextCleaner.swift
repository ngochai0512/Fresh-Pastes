import AppKit
import Foundation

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
