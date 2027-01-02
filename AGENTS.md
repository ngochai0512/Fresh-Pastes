# AGENTS.md — Working Agreement

This file instructs AI coding agents working in this repo. Humans: `README.md` is the product doc; this is the collaboration contract. Keep both current — when a rule below is violated and it hurts, fix the code; when a rule is wrong, fix this file.

**Always update the docs when the project changes.** A behavior, layout, file, UI copy or build change is not finished until `README.md` and `AGENTS.md` — whichever describe it — are updated to match.

## Orientation

Read this before exploring; it saves a full README pass.

- Native macOS menu-bar clipboard cleaner written in Swift + AppKit: **Fresh Pastes** turns copied rich text (RTF, RTFD, HTML) into clean UTF-8 plain text, strips tracking parameters from links, cleans invisible Unicode and hidden markup/comments, and removes document metadata such as HTML meta tags, JSON-LD and Markdown front matter. Each cleaner is independently toggleable; clipboards carrying TIFF/image data are always left alone. Built for Apple silicon; macOS 13.0 floor.
- Build system: one source of truth, `Package.swift` (swift-tools-version 5.9), an executable target `FreshPastes` built from the `FreshPastes/` folder at the repo root and a test target `FreshPastesTests` under `FreshPastesTests/`. There is no Xcode project, no xcodegen, no build or packaging script, and no third-party code. Swift is the only language in the repo.
- MVC layout: `FreshPastes/Models/` (domain types, cleaning engine, preferences, state, constants), `FreshPastes/Views/` (AppKit `NSView` classes), `FreshPastes/Controllers/` (app entry, delegate, windows, status menu); tests mirror the model layer in `FreshPastesTests/`.
- Entry point: `@main struct FreshPastesApp` in `FreshPastes/Controllers/FreshPastesApp.swift`. `static main()` starts `NSApplication` with `AppDelegate` and the `.accessory` activation policy. Do not add a `main.swift` or a second `@main`.
- UI rule: build every screen from standard AppKit controls — `NSStackView`, `NSSwitch`, `NSButton`, `NSTextField`, `NSImageView`, `NSBox` separators, Auto Layout constraints, SF Symbols, and system colors/fonts. **No SwiftUI** (it loads a large runtime that never leaves memory) and **no hand-drawn controls**: no custom checkbox/switch/pill shapes, no `CALayer`/CoreGraphics artwork standing in for native controls, no manual frame math where Auto Layout applies. Use the native control.
- State updates are plain closures: `AppModel.addObserver` returns a token that views remove in `deinit`; there is no Combine/SwiftUI observation.
- Layering (MVC), one concern per file:
  - `Controllers/FreshPastesApp.swift` — entry point; wires the delegate and runs the app.
  - `Controllers/AppDelegate.swift` — `NSApplicationDelegate`: launch-option parsing (`LaunchOptions`: `--screenshot`, `--screen`, `--show-window`, `--guide`, `--background`), activation policy, status item wiring, main menu, dock policy, termination. Menu actions forward to `AppModel` and `WindowManager`.
  - `Controllers/WindowManager.swift` — creates and owns every `NSWindow` through `NSViewController`/`NSWindow(contentViewController:)`: the main window (`MainWindowView`) and the Guide (`GuideView`). Uses the fixed sizes in `Mechanics`, centres windows with `NSWindow.center()`, releases windows and their content controllers synchronously in `windowWillClose` (with `malloc_zone_pressure_relief`), and implements the `--screenshot` capture path.
  - `Controllers/StatusBarController.swift` — the menu-bar item (`doc.on.clipboard` SF Symbol) and its menu (`Clear formatting from clipboard`, separator, `Automatically clear formatting` toggle, `Preferences...`, `Guide…`, separator, `Quit`).
  - `Models/AppModel.swift` — `DefaultsKey` (every `UserDefaults` key string), `PreferencesStore` (the only code that reads/writes preferences; injectable `UserDefaults` for tests), and `AppModel` (the single `ObservableObject` holding UI state, status text, enabled cleaners and dock side effects).
  - `Models/Cleaner.swift` — `CleanerID` (with legacy-ID migration), `CleanerInfo` (the cleaner catalogue: title, blurb, symbol), `CleanedClipboard`, the `ClipboardCleaner` protocol, its `cleaningPlainText(_:manual:using:)` default helper for plain-string/non-TIFF cleaners, and `CleanerRegistry`. Registry pipeline order: rich text, tracking links, invisible Unicode, document metadata, then hidden markup.
  - `Models/PasteboardSnapshot.swift` — immutable picture of one pasteboard state, its plain-string decoding and the plain-text snapshot used between chained cleaners.
  - `Models/CleanerSupport.swift` — shared regular-expression construction, overlap-merging UTF-16 range removal and match helpers used by the metadata cleaners.
  - `Models/RichTextCleaner.swift`, `Models/TrackingLinksCleaner.swift`, `Models/InvisibleUnicodeCleaner.swift`, `Models/HiddenMarkupCleaner.swift`, `Models/DocumentMetadataCleaner.swift` — one cleaner per file, each conforming to `ClipboardCleaner`; pipeline order and behavior are documented below.
  - `Models/ClipboardService.swift` — the 0.5 s poll timer and manual `cleanNow()`. No view touches `NSPasteboard` directly.
  - `Models/AppInfo.swift` — product metadata: `name`, bundle `version`, `currentYear`, `copyright`.
  - `Models/Mechanics.swift` — the constants behind behavior and sizing: `pollInterval`, `stringEncoding`, `dockCheckboxLockout`, `registeredDefaults`, and the window sizes. Values here, not literals at call sites.
  - `Views/MainWindowView.swift` — the single main window (`NSView`): a vertical `NSStackView` with a General section (auto-clear and dock-icon `NSSwitch` rows) and a Cleaners section (`NSSwitch` per `CleanerInfo.all` entry plus a `Clipboard` row with a native `Clean Clipboard` button). There are no sidebar tabs or separate Cleaners window.
  - `Views/GuideView.swift` — the Guide window (`NSView`): what the app does, privacy behavior, a `Clean Clipboard` button, an auto-clean checkbox and an `Open Preferences` default button.
- How cleaning works: `ClipboardService` polls `NSPasteboard.general` every 0.5 s while auto-clear is on, but skips reading it unless `changeCount` changed since the last check (the cache resets when the timer restarts or settings change; manual cleaning updates it too). `CleanerRegistry.clean(snapshot:enabled:manual:)` runs each enabled `ClipboardCleaner` in order against the snapshot, feeding each cleaner's plain-text output into the next, and skips any board with a TIFF flavor. `RichTextCleaner` requires at least one of RTF/RTFD/HTML; for automatic cleaning it requires a plain-string flavor, decodes it as UTF-8 (`Mechanics.stringEncoding`), clears the pasteboard, declares only `.string` and writes the text back; manual **Clean Clipboard** (`manual: true`) may additionally derive text from RTF/RTFD/HTML via `NSAttributedString`. `TrackingLinksCleaner` uses `NSDataDetector` to find HTTP(S) links in plain text and removes `utm_*`/`hsa_*`/`mtm_*`/`pk_*` and known click-ID query items, keeping other query items and fragments. `InvisibleUnicodeCleaner` removes zero-width controls, word joiner, BOM, soft hyphen, bidi controls, invisible operators, fillers, Mongolian vowel separator, vari/tag payloads and unassigned default-ignorables (`U+17B4–17B5`, `U+2065`, `U+FFF0–FFFB`, the tag plane `U+E0000–E0FFF`), and normalizes `U+202F` to a regular space; it preserves ZWJ/ZWNJ only in legitimate contexts — emoji ZWJ sequences (including when `FE0F` or a skin-tone modifier precedes the joiner), Arabic-script and Indic letter/mark pairs (including virama before a joiner), keycap `FE0F` only before `U+20E3`, `FE0E`/`FE0F` after real emoji bases, tag sequences for the England/Scotland/Wales subdivision flags, and Mongolian free variation selectors after Mongolian letters; joiners after digits, ASCII keycap bases outside keycaps and Latin-script letters (including Vietnamese) are removed, while semantic `Cf` characters (Arabic signs, Egyptian hieroglyph controls, shorthand and musical controls) stay. `DocumentMetadataCleaner` removes lowercase HTML `<meta>`, `<link>` and `<base>` tags, JSON-LD script blocks, and YAML/TOML front matter at the start of text when a key-value line is present; HTML metadata is only touched when `CleanerSupport.looksLikeHTMLDocument` sees a document-level `<!DOCTYPE html>`, `<html>`, `<head>` or `<body>` marker, so JSX components and code snippets stay intact. `HiddenMarkupCleaner` removes all HTML, JSX and Markdown reference comments, and only for HTML documents also removes lowercase `<script>`/`<style>`/`<template>`/`<noscript>` blocks and elements hidden by a `hidden` attribute, `type="hidden"` input or inline `display:none`/`visibility:hidden`/`opacity:0`/`font-size:0`/`mso-hide:all` style; script blocks and hidden elements in JSX/code snippets are preserved, and `aria-hidden`/`data-hidden` are not treated as visual hiding. Clipboard content is never stored, logged, persisted or sent anywhere.
- Adding a metadata cleaner (the extension point): add a `CleanerID` case, add its `CleanerInfo` entry (title, blurb, symbol) to `CleanerInfo.all` in `Models/Cleaner.swift`, add a `<Name>Cleaner.swift` file under `Models/` with its `ClipboardCleaner` conformance (reusing `cleaningPlainText(_:manual:using:)` and `CleanerSupport` where they fit), and append the cleaner to `CleanerRegistry.cleaners`. The main window's Cleaners section renders a native toggle for every catalogue entry automatically and `enabledCleaners` persistence already carries it; fresh installs default to all `CleanerID.allCases`. Polling, the status menu, `cleanNow` and window code need no change. A cleaner that reads a new pasteboard flavor also extends `PasteboardSnapshot`. Retiring a cleaner ID requires adding a mapping in `CleanerID.migratingLegacy` so saved preferences keep enabling the intended replacement.
- Preferences: all keys are in `DefaultsKey`; registered defaults are `Mechanics.registeredDefaults` (`autoClearEnabled=true`, `showDockIcon=false`), plus `enabledCleaners` (defaults to all `CleanerID.allCases`) added by `PreferencesStore`. `PreferencesStore.enabledCleaners` expands the retired `aiWatermarks` raw value to `.invisibleUnicode` + `.hiddenMarkup` (so older saved sets leave `.documentMetadata` off) and drops unknown IDs. A stored empty cleaner list is respected as "all off". `Show icon in dock` applies the activation policy immediately, then disables its toggle for `Mechanics.dockCheckboxLockout` (0.8 s). There is no "Start at login" control: `SMAppService` needs an app bundle, and this repo ships none — don't add a hand-rolled LaunchAgent in its place.
- Extension points between layers are closures on `AppModel` (`applyDockPolicy`) and on `ClipboardService` (`isAutomaticEnabled`, `enabledCleanerIDs`, `onCleaned`) so the model never reaches up into windows or the app delegate.
- Third-party dependencies: none. Swift standard library, AppKit, CoreGraphics and Foundation only.

### Quick Pre-flight

Before saying "done": build, exercise the screenshot path, confirm zero new warnings, and update the docs for every change they describe (see the rule at the top). Full checklist in section 9.

### Reference Docs

Primary sources for anything unfamiliar. Where a rule below is stricter than a doc, the rule below wins.

| Area | Reference |
| --- | --- |
| Swift language | https://developer.apple.com/documentation/swift |
| API naming & design | https://www.swift.org/documentation/api-design-guidelines/ |
| AppKit (`NSPasteboard`, `NSWindow`, `NSStatusItem`, `NSApplication`) | https://developer.apple.com/documentation/appkit |
| Swift Package Manager | https://www.swift.org/documentation/package-manager/ |
| Human Interface Guidelines | https://developer.apple.com/design/human-interface-guidelines/ |
| XCTest | https://developer.apple.com/documentation/xctest |

Verify API availability against the macOS 13.0 floor (section 5) before using a symbol; ask first if it is newer.

## 0. Clean-Room and Provenance

This project is an independent implementation, not a port. The code and its docs are the record of the behavior this build implements and the values it uses.

- Do not copy code, strings, artwork or other resources from another application into this repo.
- Code, comments and docs describe this app's own behavior and values only. Never cite another product's internals — symbol names, addresses, bundle identifiers or extracted resources — in anything published.
- The repo carries no third-party logos, brand names, promotional copy, links, ads or UI captures. Do not add any. Keep the product name (Fresh Pastes), placeholder icon and copy original to this project.

## 1. Verify, Don't Assume

- Read the code before changing it. Never edit from memory of an earlier turn.
- Use the build paths directly:

  ```sh
  swift build
  swift build -c release
  swift run FreshPastes
  swift test
  ./.build/debug/FreshPastes --screenshot /tmp/fresh-pastes.png
  ./.build/debug/FreshPastes --screen guide --screenshot /tmp/fresh-pastes-guide.png
  ```

  `--screen` takes `preferences` (default, the main window with General and Cleaners) or `guide`. Use `--screenshot` for automated visual checks: it renders the window off-screen without activating the app or taking key focus. A normal `swift run` does activate the app and leaves a menu-bar item running, so don't leave one in a background job.
- `swift test` runs `FreshPastesTests`: pure-value XCTest suites for cleaning rules, snapshot helpers, preferences and `AppModel`, `Mechanics` constants and `AppInfo`. They must not open windows, start timers or write to the real pasteboard. UI and screenshot behavior are verified via `--screenshot`; clipboard behavior beyond the pure engine is verified with a short scripted probe. Do not add test infrastructure that needs a window or a live timer.
- After any change: rebuild and confirm zero new warnings. The warning bar is zero — today's warning is tomorrow's build error.
- If SwiftPM itself cannot launch in a nested sandbox, stop and report it rather than disabling the sandbox. A plain `swiftc -typecheck` or `swiftc` link of `FreshPastes/*.swift` is acceptable as a compile check when SwiftPM is blocked.
- When behavior is in question, the existing code and `README.md` win. Do not quietly substitute "what other clipboard managers do" for the documented rule.
- If a check fails, investigate the failure itself — don't "fix" it by weakening the check, unless it is provably wrong (then say so explicitly).

## 2. Small, Reversible Steps

- **Do not commit or push until the user says so.** Implement, verify, and stop with the working tree dirty. Committing, amending, rebasing, tagging, stashing and pushing all require an explicit instruction in the turn that asks for them; a request to build, fix or refactor something is not permission to commit. When the work is ready, report it and say what the commit would contain — then wait.
- One idea per change. Refactors stay behavior-identical; features stay minimal; never mix the two in one diff.
- Pure moves before behavior edits: relocate code first (build green), then change it (build green again).
- Never commit secrets, credentials, or local-only notes. Respect `.gitignore` (`*.app/` is ignored here; `.build/`, `.swiftpm/` and `.DS_Store` come from the global ignore).
- Never run destructive or irreversible git commands (e.g. `git reset --hard`, `git clean -fd`, `git checkout -- .`, `git push --force`, `git branch -D`, `git stash drop`, `git rebase` on pushed commits or on main). If one seems necessary, stop and ask first, and describe what would be lost.
- Never try to disable, bypass, escape or loosen the sandbox such as "-disable-sandbox" or any equivalent parameters like that.
- Never skip hooks or amend someone else's commit.
- Never run `sudo`, `rm -rf`, or `defaults write` / `defaults delete`. Don't touch system settings or files outside the repo. Note that clipboard probes do write the user's pasteboard; restore or state what was left on it.
- Only touch files/folders explicitly named in the task or a path the user gives you. If a task seems to require anything outside that scope, stop and ask rather than assuming it is in bounds.
- Off-limits without an explicit ask: `Package.swift` (target layout, source path and platform floor) and `.gitignore`. Structural changes here invalidate the build or the record of what was verified.

### File Deletion Policy

- Always ask for permission (via the dialog in OpenCode) before deleting a file that has become unnecessary after a refactor.
- If the user says no, do not delete it.
- If the user says yes, don't hard-delete — move it to the parent folder of the project it came from.
  - *Illustrative example:* a superseded helper file goes to `~/Desktop`, not the bin. Apply the same pattern (project folder → its parent) to whatever project you are in.

## 3. Architecture Hygiene

- **Reuse before writing.** Code should be reusable, and new code must not overlap something that already exists: search first, then call or extend the existing helper, type, switch, formatter or view instead of copying or re-implementing it. If two blocks differ only in a small detail, parameterise the shared one rather than forking the body. One concept has one home (for example `DefaultsKey`, `CleanerInfo.all`, `Mechanics`, `AppInfo`).
- Use native AppKit controls and Auto Layout (`NSStackView`, `NSSwitch`, `NSButton`, `NSTextField`, `NSImageView`, `NSBox`) rather than reconstructing controls from shapes or manual frames. Custom chrome needs a concrete reason; "closer to a mockup" is not one. Do not reintroduce SwiftUI without an explicit request.
- Cleaning logic lives in `Models/Cleaner.swift` (contract and registry), the per-cleaner `Models/*Cleaner.swift` files, `Models/CleanerSupport.swift` and `Models/ClipboardService.swift`, and deals in `PasteboardSnapshot` values. Views never read or write `NSPasteboard`; `WindowManager` never cleans; `ClipboardService` never opens windows. If `AppModel` needs a side effect, route it through the existing closure hooks rather than importing the delegate.
- Every timing, default and window size used for behaviour belongs in `Mechanics.swift` (`pollInterval`, `stringEncoding`, `dockCheckboxLockout`, `registeredDefaults`, `mainWindowSize`, `guideWindowSize`). Never re-derive `0.5`, `0.8` or a hardcoded window frame at a call site. Product name/version/copyright strings come from `AppInfo`.
- Preferences: every key string is a `DefaultsKey` constant. `PreferencesStore` is the only type touching `UserDefaults` for app state; `AppModel.set*` methods write through it and fan out side effects (dock policy, login item, monitoring). Renaming a key silently resets users' settings — add a new key or keep the old one.
- The clipboard is private user data: never log, persist, cache, transmit or display its contents beyond deriving the cleaned string in memory and the generic status line (`manualStatus`). No history, no analytics, no network code.
- Adding a cleaner is a three-place change: a `CleanerID` case, the `CleanerInfo.all` entry (title, blurb, symbol), and a `<Name>Cleaner.swift` file with its `ClipboardCleaner` conformance appended to `CleanerRegistry.cleaners` — plus a `PasteboardSnapshot` extension only if it reads a new flavor. Reuse `cleaningPlainText(_:manual:using:)` for plain-string/non-TIFF cleaners and `CleanerSupport` for regex/range work. `MainWindowView` renders the catalogue automatically. Add a matching case to `FreshPastesTests/CleanerTests.swift` and a rule-level suite mirroring the cleaner name.
- `--screenshot` (with `--screen`) is the automated visual contract: it must keep rendering without activating the app or stealing focus, and write a non-empty PNG. The normal launch path stays menu-bar-only (status item, no window) until `--show-window`, `--guide` or a menu command opens one.
- Memory discipline: keep the footprint flat. The pasteboard is only read when `changeCount` changes, `PasteboardSnapshot` reads each flavor once (no duplicate string/fallback copies), the shared `NSDataDetector` is built once, closed windows are released rather than hidden, polling bodies sit in `autoreleasepool`, and no SwiftUI/Combine runtime is linked or loaded.
- AppKit windows are created and kept in `WindowManager`; views are `NSView` subclasses fed by `AppModel` or explicit parameters that subscribe with `addObserver` and unsubscribe in `deinit`. Don't create `NSWindow`s in views or keep product UI state in the delegate.
- No dead code, no commented-out code, no "temporary" hacks without a one-line note saying when they go away. Delete rather than comment out.

## 4. Dependencies

- The project has no third-party dependencies, and that is a feature: it builds with Xcode command-line tools alone. A new SPM dependency requires explicit approval before adding — propose it with a one-line reason, don't add one silently while solving an unrelated problem.
- Prefer the standard library or system frameworks. Pin any approved dependency to an exact version range; never "latest" or unbounded.
- Removing a dependency is its own reviewable step — don't bundle it with a feature or refactor commit.

## 5. Toolchain

- `swift-tools-version: 5.9`; minimum deployment target macOS 13.0 (`platforms: [.macOS(.v13)]`); `Package.swift` declares one executable target `FreshPastes` with `path: "FreshPastes"`, linking AppKit only. Keep the floor unless asked: `NSSwitch` and the other AppKit APIs used by the views must stay available.
- Built and tested with Swift 6.4.4 on macOS 26/27 SDK (README). If local Xcode and the command line differ, say which one you built with rather than silently reporting a result from the other.
- There is no app bundle, packaging script or Info.plist in the repo: `swift build` and `swift run FreshPastes` produce and launch the bare executable. The app is not sandboxed, signed or notarized; don't claim otherwise. Because there is no bundle, features that require one (such as `SMAppService` login items) are intentionally absent rather than reimplemented by hand.

## 6. Conventions

- **Indentation:** 4 spaces, one level per nesting. No tabs, no trailing whitespace.
- **No one-line code** where it hurts readability. Chains of modifiers, multiple statements, and closures with a real body go multi-line, one modifier per line.
- **Exceptions — one-line is allowed only for these:**
  - A single trailing closure with a short body, e.g. `.filter { !$0.isLocked }`.
  - Subscript or optional-chaining access, e.g. `item?.position ?? .zero`.
- **Auto Layout:** pin views with `translatesAutoresizingMaskIntoConstraints = false` and explicit `NSLayoutConstraint`s or `NSStackView`; never position controls with magic frames.
- **Style for conditional statements and control flows if there are more than 3 conditions**:
```swift
if condition1,
   condition2,
   condition3,
   condition4 {
    // ...
} else {
    // ...
}
```
- **Style for enum cases:**
  Good:
```swift
    case richText
    case trackingLinks
    case imageMetadata
```
  Bad:
```swift
    case richText, trackingLinks, imageMetadata
```
- **Style for computed variables with switch-statement:**
```swift
var symbol: String {
    switch self {
    case .richText:
        return "textformat"
    }
}
```
- **Files and types:** `UpperCamelCase` types, one primary type per file where the file is named after it. A new subsystem gets its own file under `FreshPastes/`. Views do not call services directly; services do not mutate the model.
- **Comments:** every non-trivial function, method and initializer has a `///` doc comment that says what it does in plain language: a short summary, then how only where that helps the reader. Aim for 1–3 lines; a genuinely complex function may use up to 4. Keep the technical values a reader needs (units, limits, named constants), drop the rest. Block-level `// MARK: -` sections and short `//` notes before a non-obvious block are welcome. Never restate a line of code, and never cite another product's symbols or addresses (section 0). No process markers (`NEW`, ownerless `TODO`, conditional-free `FIXME`).
  Each file header contains a small comment that covers what the file does.
- **Magic numbers:** name them in `Mechanics` (timings, sizes, defaults) or derive them from `AppInfo` (product strings). A literal is acceptable only where the surrounding expression is the definition.
- **Accessibility:** prefer native controls so labels, roles and keyboard focus come from the system. Keep accessibility labels on icon-only controls (the status item), hide decorative symbols with `.accessibilityHidden(true)`, and never rely on color alone.
- **UI text:** user-facing copy is product copy — don't "improve" wording unprompted; flag inaccuracies instead. Keep the product name **Fresh Pastes** and neutral copy in every new string. No promotional, cross-marketing or "coming soon" copy.
- **API currency:** do not use deprecated or soon-to-be-deprecated (`API_TO_BE_DEPRECATED`) APIs. Prefer current alternatives; check the symbol against macOS 13 availability. Use `NSApp.activate()` on macOS 14+ and keep `activate(ignoringOtherApps:)` only in the macOS 13 fallback in `WindowManager.present`; use `NSButton.bezelStyle = .push`, not `.rounded`.

## 7. Error Handling

- Never crash and never fail silently. Pasteboard writes happen only after a successful clean; if decoding or writing fails, leave the clipboard untouched and report a generic status through `manualStatus` (e.g. nothing to clean / could not clean).
- `try?` and empty `catch` blocks require a one-line comment explaining why ignoring the error is safe.
- No force-unwraps or `try!` in model, service or window code. `!` is acceptable only where the invariant is local and obvious within a few lines.
- Don't dump raw `localizedDescription` into the UI without review; it is technical text, not product copy. Login-item log lines may use `NSLog`.
- Preferences writes must not loop: `set*` methods save, update published state, then trigger side effects once; views must not write back into the same preference from an observer.

## 8. Testing

- The test target is `FreshPastesTests` (XCTest), built from `FreshPastesTests/` and linked with `@testable import FreshPastes`. Run it with `swift test`. Do not add a second test target without a reason.
- Keep the suites pure-value: `CleanerTests` (rich text flattened, plain text untouched, TIFF-bearing boards skipped, automatic vs manual rules, snapshot helpers, registry enable/disable and full chaining, catalogue consistency), `TrackingLinksTests` (UTM/click-ID removal, empty queries, multiple links, non-HTTP and plain-text safety, snapshot guards), `InvisibleUnicodeTests` (hidden and unassigned default-ignorables removed, U+202F normalized to a space, semantic formats kept, tag-encoded attribution removed, emoji/keycap/variation-selector/flag/Mongolian/Arabic/Indic joiner preservation, digit and Vietnamese/Latin joiner stripping, snapshot guards), `HiddenMarkupTests` (HTML/JSX/Markdown comments removed, HTML-only script/style/template/noscript blocks and hidden elements removed, JSX/code snippets including `<Link>`, `<Script>` and hidden props kept, `aria-hidden`/`data-hidden` and ordinary HTML kept, snapshot guards), `DocumentMetadataTests` (HTML meta/link/base/JSON-LD removed only from HTML documents, JSX `<Link>`/`<Meta>`/`<Base>` and lowercase code tags kept, YAML and TOML front matter removed while horizontal rules are kept, snapshot guards), `AppModelTests` (preferences defaults and round-trip, stored state loading, legacy `aiWatermarks` migration, auto-clear and cleaner persistence, dock policy lockout, clean-now status) and `MechanicsTests` (constants, registered defaults, window sizes, `AppInfo`). Construct `PasteboardSnapshot` values directly; never write to the real pasteboard in tests.
- Inject a throwaway `UserDefaults(suiteName:)` through `PreferencesStore(defaults:)` and remove the persistent domain in `tearDown`; never touch `UserDefaults.standard` in tests.
- No windows, no live timers, no wall-clock waits beyond the short `dockCheckboxLockout` expectation, no filesystem or network. UI behavior is verified with `--screenshot`, never by adding test infrastructure that needs a window.
- A new pure type or cleaning rule arrives with a test in the matching suite that fails before the change and passes after.
- HTML import through `NSAttributedString` needs the TextKit helper service; the HTML derivation test skips when that service is unavailable, and manual-derivation assertions for other formats stay on RTF/RTFD data, which parse in-process.
- Rendering is verified with `--screenshot` and an eyeball check (fixed sizes in `Mechanics`: main window 480×480, Guide 640×400), never with pixel assertions or performance timing.
- `--screen` screenshots must be non-empty PNGs and must not activate the app; a check that steals focus from the user is a failure.

## 9. Definition of Done

Before reporting a change as finished, confirm all of the following:

- [ ] `swift build` succeeds with zero new warnings.
- [ ] `swift test` passes all `FreshPastesTests` suites.
- [ ] The screenshot path still runs: `./.build/debug/FreshPastes --screenshot /tmp/fresh-pastes.png` (and `--screen <screen>` for each screen touched) writes non-empty PNGs without activating the app.
- [ ] Cleaning changes pass the `CleanerTests` suite: rich text + string is flattened to `.string` only; plain text is byte-identical; TIFF-bearing boards are untouched; auto-clear off leaves the board alone until manual clean.
- [ ] No dead code, commented-out code, or unexplained temporary hacks left behind.
- [ ] New code calls or extends existing helpers instead of duplicating them (see §3 "Reuse before writing").
- [ ] UI uses native AppKit controls only — no SwiftUI, no hand-built checkboxes, switches, buttons, icons or manual frame layouts (see Orientation).
- [ ] No new dependency added without approval (section 4).
- [ ] No deprecated API introduced (section 6).
- [ ] No third-party internals, bundle identifiers, captured resources, ads or promotional copy added to code, comments or docs (section 0).
- [ ] Docs updated for every change they describe (`README.md`, `AGENTS.md`) — always update the docs when the project changes.
- [ ] Nothing committed, amended, tagged or pushed unless the user asked for it in this turn (section 2).
- [ ] Commit message follows the Conventional style in section 11 — drafted in the report, not applied until asked.

If any box can't be checked, say so explicitly in the report rather than omitting or hiding it.

## 10. Communication

- Plan mode means read-only: observe, analyze, propose. Never edit, run write-shaped commands, or change configs while planning.
- Ask when scope is ambiguous (granularity, defaults, irreversible choices); otherwise decide and state assumptions briefly.
- If stuck on a requirement that can't be resolved by stating an assumption — especially anything irreversible or security-relevant — stop and ask rather than guessing.
- Report in this shape: what changed (files), why, how verified (build result, screenshot path, pasteboard probe result), what's left. Short and factual.
- Push back when asked to do something harmful — deleting or weakening checks to go green, committing secrets or local-only notes, copying another app's assets in, or adding ads/promotional copy. Explain why, and offer the safe alternative instead of just refusing.

## 11. Commits & PRs

- Nothing here happens until the user asks. Prepare the change, leave it uncommitted, and offer the message (section 2).
- Suggesting is not committing. When the user says 'suggest commit message', it means suggesting.
- Conventional style: `type(scope): imperative summary` — e.g. `refactor(ui): use native AppKit controls across all windows`.
- Types: `feat`, `fix`, `refactor`, `test`, `docs`, `chore`.
- Body (when non-trivial): what moved, why, verification line. Pure refactors state "no behavior change" explicitly (or name the intentional behavior change).
- One logical change per commit — don't bundle a refactor and a feature, and don't spread one change across unrelated commits. You need to split commits when there are features and refactors mixed together.
- PRs: one logical change, targeting `main`, with what/why/how-verified and any unchecked DoD boxes.

## 12. Shipping Status

The public repo is `FreshPastes`; the app builds and runs with `swift build` / `swift run FreshPastes` (or by opening `Package.swift` in Xcode): one executable target, version string from the bundle with a `1.0` fallback. `swift test` runs the pure-value `FreshPastesTests` XCTest suites under `FreshPastesTests/`. CI (`.github/workflows/ci.yml`) builds with `-warnings-as-errors`, runs `swift test`, makes a release build and smoke-tests the `--screenshot` path (main and Guide) on `macos-latest`. Pushing a `v*` tag runs `.github/workflows/release.yml`, which tests, builds, ad-hoc signs and packages `FreshPastes-<tag>-macOS-<arch>.tar.gz` with a `.sha256` file and publishes a GitHub Release via `gh`; tags containing `beta` are marked as pre-releases. There is no app bundle target, no notarization, no Sparkle updater and no signing secrets are required (releases are unsigned apart from the ad-hoc binary signature). Five cleaners are active (rich text & fonts, tracking links, invisible Unicode, hidden markup & comments, document metadata); there are no planned-cleaner cards, ads or promotional surfaces in the UI. The placeholder icon and copy are provisional; the product name, icon and marketing copy still need their own trademark and legal review before distribution.
