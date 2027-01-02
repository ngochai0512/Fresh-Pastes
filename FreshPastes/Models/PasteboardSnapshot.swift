import AppKit
import Foundation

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
