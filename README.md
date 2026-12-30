# Plain Paste

A native macOS menu-bar clipboard cleaner written in **Swift + SwiftUI**. It watches the
general pasteboard and turns copied rich text (RTF, RTFD, HTML) into clean UTF-8 plain text
so pasting keeps only the words. Plain text is never altered, and clipboards containing
TIFF/image data are left alone.

No clipboard content is stored, logged, sent anywhere, or kept as history.

## What is here

- `Package.swift`, `Sources/PlainPaste/` — the entire app (SwiftUI views plus the AppKit
  shell: menu-bar item, fixed-size preferences window, Guide window, Cleaners window,
  screenshot mode, pasteboard engine and preferences).
- `scripts/package_app.sh` — builds the double-clickable `PlainPaste.app` bundle around the
  release binary (ad-hoc signed).
- `Cargo.toml`, `build.rs`, `src/main.rs` — an optional packaging launcher for environments
  that only recognise Cargo projects: `build.rs` runs `swift build -c release` and copies the
  real Swift executable beside a tiny Rust launcher that simply `exec`s it with the same
  arguments. **No UI, cleaning logic or product state lives in Rust.**
- `shots/` — rendered previews (`welcome`, `preferences`, `about`, `guide`, `cleaners`) and
  cleaning test logs.

## Build and run

Requires Xcode command-line tools with Swift 5.9+ (built and tested with Swift 6.4.4 on the
macOS 26/27 SDK). Minimum deployment target is macOS 13.0.

```sh
# Direct SwiftPM build (the real app)
swift build
swift run PlainPaste

# Build PlainPaste.app
./scripts/package_app.sh

# Optional Cargo launcher
cargo build
./target/debug/plain-paste
```

Screenshot mode (never activates the app or takes key focus):

```sh
./.build/debug/PlainPaste --screenshot shots/now.png
# optional screen: welcome (default), preferences, about, guide, cleaners
./.build/debug/PlainPaste --screen guide --screenshot shots/guide.png
```

Normal launch is menu-bar-only: the status item appears and no window opens until you
choose one from the menu. For development, `--show-window` opens the compact Welcome tab
and `--guide` opens the Guide. Menu-bar commands:

- **Clear formatting from clipboard** — clean the clipboard immediately.
- **Automatically clear formatting** — gate the half-second clipboard poll (on by default).
- **Preferences...** (⌘,), **More... → Guide & Roadmap… / Cleaners… / About Plain Paste**,
  **Quit** (⌘Q).

## How cleaning works

`ClipboardService` polls `NSPasteboard.general` every 0.5 s while auto-clean is on. The
`CleanerRegistry` runs enabled `ClipboardCleaner`s. Today only `RichTextCleaner` is active:

1. Skip when a TIFF flavor is present (images/screenshots untouched).
2. Require at least one of RTF, RTFD, HTML.
3. Require a plain-string flavor for automatic cleaning.
4. Decode `data(forType: .string)` with `NSStringEncoding` 4 (`NSUTF8StringEncoding`), clear
   the pasteboard, declare only `.string`, and write the string back.
5. Manual **Clean Clipboard Now** can additionally derive text from RTF/RTFD/HTML via
   `NSAttributedString` if no string flavor was supplied, and still skips TIFF-bearing boards.

## Later metadata cleaners

The Cleaners window shows one active cleaner and five disabled **Later** cards:

1. Tracking links — strip `utm_*` and click IDs from copied URLs.
2. Image metadata — remove EXIF/GPS/camera details before pasting images.
3. Whitespace & line endings — tidy double spaces, trailing gaps and mixed line endings.
4. Contact & calendar cards — keep only useful names, numbers and dates from vCard/ICS text.
5. Archive & file metadata — drop hidden file attributes and extra archive metadata.

To add one: conform a type to `ClipboardCleaner`, append it to `CleanerRegistry.cleaners`,
flip its `CleanerInfo.status` from `.later` to `.available`, and its card becomes a real
toggle automatically. No polling, menu, persistence or window code needs changing.

## Preferences

- **Start at login** (unchecked on a fresh domain) — uses `SMAppService.mainApp` only when
  running inside a real `.app` bundle; during development the preference is still saved.
- **Hide welcome window at startup** (unchecked on a fresh domain) — stores
  `hideWindowAtStartup`.
- **Show icon in dock** (default off) — switches between accessory (menu-bar only) and
  regular activation policy immediately; the checkbox is disabled for 0.8 s after a toggle
  before it can be clicked again.
- **Manage cleaners…** — opens the Cleaners window (also reachable from the status menu).

Registered defaults are `autoClearEnabled=1`, `firstLaunch=1`, `hideWindowOnStartup=0`,
`isDocked=0`, `showDockIcon=0`. `startAtLogin` and `hideWindowAtStartup` are not registered
defaults and read false on a fresh domain.

## Project docs

- `README.md` — this product guide.
- `AGENTS.md` — working agreement for contributors and AI coding agents: architecture,
  verification steps, conventions and definition of done.
