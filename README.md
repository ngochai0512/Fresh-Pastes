# Fresh Pastes

A native macOS menu-bar clipboard cleaner written in **Swift + SwiftUI**. It watches the
general pasteboard and turns copied rich text (RTF, RTFD, HTML) into clean UTF-8 plain text
so pasting keeps only the words. Plain text is never altered, and clipboards containing
TIFF/image data are left alone.

The interface is built entirely from standard SwiftUI controls — `NavigationSplitView`,
`List`, `Form`, `Toggle`, `Button`, `Label`, `Divider` and SF Symbols — so it follows the
system look and accessibility behavior without custom-drawn widgets.

No clipboard content is stored, logged, sent anywhere, or kept as history.

## What is here

- `Package.swift`, `Sources/PlainPaste/` — the entire app in Swift: SwiftUI views plus the
  AppKit shell (menu-bar item, `AppDelegate`, window management and the off-screen
  screenshot path), the pasteboard cleaning engine, preferences and shared constants.
- `scripts/package_app.sh` — builds the double-clickable `PlainPaste.app` bundle around the
  release binary (ad-hoc signed).

This is a pure Swift package. There is no Xcode project, no third-party code, and no Rust
or other language shims.

## Build and run

Requires Xcode command-line tools with Swift 5.9+ (built and tested with Swift 6.4.4 on the
macOS 26/27 SDK). Minimum deployment target is macOS 13.0.

```sh
# Direct SwiftPM build
swift build
swift run PlainPaste

# Build PlainPaste.app
./scripts/package_app.sh
```

Screenshot mode (never activates the app or takes key focus):

```sh
./.build/debug/PlainPaste --screenshot /tmp/fresh-pastes.png
# optional screen: welcome (default), preferences, about, guide, cleaners
./.build/debug/PlainPaste --screen guide --screenshot /tmp/fresh-pastes-guide.png
```

Normal launch is menu-bar-only: the status item appears and no window opens until you
choose one from the menu. For development, `--show-window` opens the Welcome tab and
`--guide` opens the Guide. Menu-bar commands:

- **Clear formatting from clipboard** — clean the clipboard immediately.
- **Automatically clear formatting** — gate the half-second clipboard poll (on by default).
- **Preferences...** (⌘,), **More... → Guide… / Cleaners… / About Fresh Pastes**,
  **Quit** (⌘Q).

## How cleaning works

`ClipboardService` polls `NSPasteboard.general` every 0.5 s while auto-clean is on. The
`CleanerRegistry` runs the enabled `ClipboardCleaner`s. One cleaner is active today,
`RichTextCleaner`:

1. Skip when a TIFF flavor is present (images/screenshots untouched).
2. Require at least one of RTF, RTFD, HTML.
3. Require a plain-string flavor for automatic cleaning.
4. Decode `data(forType: .string)` as UTF-8, clear the pasteboard, declare only `.string`,
   and write the string back.
5. Manual **Clean Clipboard Now** can additionally derive text from RTF/RTFD/HTML via
   `NSAttributedString` if no string flavor was supplied, and still skips TIFF-bearing
   boards.

## Adding a cleaner

Conform a type to `ClipboardCleaner`, append it to `CleanerRegistry.cleaners`, and add its
`CleanerInfo` entry (id, title, blurb, symbol) to `CleanerInfo.all` in `Models.swift`. The
Cleaners window lists every catalogue entry as a native toggle, and the enabled set is
already persisted in `enabledCleaners`.

## Preferences

- **Start at login** (unchecked on a fresh domain) — uses `SMAppService.mainApp` only when
  running inside a real `.app` bundle; during development the preference is still saved.
- **Hide welcome window at startup** (unchecked on a fresh domain) — stores
  `hideWindowAtStartup`.
- **Show icon in dock** (default off) — switches between accessory (menu-bar only) and
  regular activation policy immediately; the toggle is disabled for 0.8 s after a change
  so rapid clicks cannot stack activation transitions.
- **Manage cleaners…** — opens the Cleaners window (also reachable from the status menu).

Registered defaults are `autoClearEnabled=1`, `firstLaunch=1`, `hideWindowOnStartup=0`,
`isDocked=0`, `showDockIcon=0`. `startAtLogin` and `hideWindowAtStartup` are not registered
defaults and read false on a fresh domain.

## Project docs

- `README.md` — this product guide.
- `AGENTS.md` — working agreement for contributors and AI coding agents: architecture,
  verification steps, conventions and definition of done.
