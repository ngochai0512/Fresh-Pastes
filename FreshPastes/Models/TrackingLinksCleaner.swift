import AppKit
import Foundation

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
        cleaningPlainText(snapshot, manual: manual) { Self.removingTrackingParameters(from: $0) }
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
