# Fresh Pastes

A native macOS menu-bar clipboard cleaner written in **Swift + SwiftUI**. It watches the
general pasteboard and turns copied rich text (RTF, RTFD, HTML) into clean UTF-8 plain text
so pasting keeps only the words. Plain text is never altered, and clipboards containing
TIFF/image data are left alone.

The interface is built entirely from standard SwiftUI controls — `NavigationStack`,
`List`, `Toggle`, `Button`, `Label`, `Divider` and SF Symbols — so it follows the system
look and accessibility behavior without custom-drawn widgets.

No clipboard content is stored, logged, sent anywhere, or kept as history.

## What is here

- `Package.swift` — the SwiftPM manifest: executable target `FreshPastes` and test target
  `FreshPastesTests`.
- `FreshPastes/Models/` — cleaner catalogue, pasteboard snapshot, cleaning engine
  (`Cleaner.swift`), polling service (`ClipboardService.swift`), preferences and app state
  (`AppModel.swift`), product metadata (`AppInfo.swift`) and constants (`Mechanics.swift`).
- `FreshPastes/Views/` — SwiftUI views: `MainWindowView.swift` (General + Cleaners) and
  `GuideView.swift`.
- `FreshPastes/Controllers/` — app entry (`FreshPastesApp.swift`), `AppDelegate.swift`,
  `WindowManager.swift` and `StatusBarController.swift`.
- `FreshPastesTests/` — XCTest suites covering cleaner rules, snapshot behavior, preferences,
  app state, constants and metadata.

This is a pure Swift package. There is no Xcode project, no build script, no third-party
code, and no Rust or other language shims.

## Build and run

Requires Xcode command-line tools with Swift 5.9+ (built and tested with Swift 6.4.4 on the
macOS 26/27 SDK). Minimum deployment target is macOS 13.0. You can also open `Package.swift`
directly in Xcode.

```sh
swift build
swift run FreshPastes
swift test
```

Screenshot mode (never activates the app or takes key focus):

```sh
./.build/debug/FreshPastes --screenshot /tmp/fresh-pastes.png
# optional screen: preferences (default) or guide
./.build/debug/FreshPastes --screen guide --screenshot /tmp/fresh-pastes-guide.png
```

Normal launch is menu-bar-only: the status item appears and no window opens until you
choose one from the menu. For development, `--show-window` opens the main window
(General and Cleaners) and `--guide` opens the Guide. Menu-bar commands:

- **Clear formatting from clipboard** — clean the clipboard immediately.
- **Automatically clear formatting** — gate the half-second clipboard poll (on by default).
- **Preferences...** (⌘,), **Guide…**, **Quit** (⌘Q).

## How cleaning works

`ClipboardService` polls `NSPasteboard.general` every 0.5 s while auto-clean is on. The
`CleanerRegistry` runs the enabled `ClipboardCleaner`s. One cleaner is active today,
`RichTextCleaner`:

1. Skip when a TIFF flavor is present (images/screenshots untouched).
2. Require at least one of RTF, RTFD, HTML.
3. Require a plain-string flavor for automatic cleaning.
4. Decode `data(forType: .string)` as UTF-8, clear the pasteboard, declare only `.string`,
   and write the string back.
5. Manual **Clean Clipboard** can additionally derive text from RTF/RTFD/HTML via
   `NSAttributedString` if no string flavor was supplied, and still skips TIFF-bearing
   boards.

## Adding a cleaner

Conform a type to `ClipboardCleaner`, append it to `CleanerRegistry.cleaners`, and add its
`CleanerInfo` entry (id, title, blurb, symbol) to `CleanerInfo.all` in
`FreshPastes/Models/Cleaner.swift`. The main window lists every catalogue entry as a native
toggle, and the enabled set is already persisted in `enabledCleaners`.

## Main window

The main window holds both settings and cleaners in one `NavigationStack` list:

- **General → Show icon in dock** (default off) — switches between accessory (menu-bar
  only) and regular activation policy immediately; the toggle is disabled for 0.8 s after a
  change so rapid clicks cannot stack activation transitions.
- **Cleaners** — a switch for each active cleaner plus **Clean Clipboard**, with the live
  status line underneath.
- Cleaning is also controlled from the menu bar and the Guide window.

Registered defaults are `autoClearEnabled=1` and `showDockIcon=0`.

## Project docs

- `README.md` — this product guide.
- `AGENTS.md` — working agreement for contributors and AI coding agents: architecture,
  verification steps, conventions and definition of done.

## Tests

`swift test` runs the `FreshPastesTests` suite: cleaner rules (plain text untouched, rich
text flattened, TIFF-bearing boards skipped, manual RTF derivation), snapshot helpers,
preferences and app state, constants and product metadata. The suite is pure-value and needs
no window or live UI.
