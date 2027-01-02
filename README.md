# Fresh Pastes

A native macOS menu-bar clipboard cleaner written in **Swift + AppKit**. It watches the
general pasteboard and cleans copied text: rich text (RTF, RTFD, HTML) becomes clean UTF-8
plain text, tracking parameters come off links, invisible Unicode controls are stripped,
hidden comments and markup are removed, and document metadata such as HTML meta tags,
JSON-LD and Markdown front matter is dropped. Each cleaner can be toggled independently,
and clipboards containing TIFF/image data are always left alone.

The interface is built entirely from standard AppKit controls — `NSSwitch`, `NSButton`,
`NSTextField`, `NSImageView`, `NSStackView`, `NSBox` and SF Symbols — with no SwiftUI
runtime loaded, so windows open light and their memory is released when closed.

No clipboard content is stored, logged, sent anywhere, or kept as history.

This app is in early stages of development, therefore there will be a lot of bugs. Use with caution. Do not try on your main machine.

## What is here

- `Package.swift` — the SwiftPM manifest: executable target `FreshPastes` and test target
  `FreshPastesTests`.
- `FreshPastes/Models/` — cleaning contract, catalogue and registry (`Cleaner.swift`),
  pasteboard snapshot (`PasteboardSnapshot.swift`), one file per cleaner
  (`RichTextCleaner.swift`, `TrackingLinksCleaner.swift`, `InvisibleUnicodeCleaner.swift`,
  `HiddenMarkupCleaner.swift`, `DocumentMetadataCleaner.swift`), shared regex/range helpers
  (`CleanerSupport.swift`), polling service (`ClipboardService.swift`), preferences and app
  state (`AppModel.swift`), product metadata (`AppInfo.swift`) and constants
  (`Mechanics.swift`).
- `FreshPastes/Views/` — native AppKit views: `MainWindowView.swift` (General + Cleaners)
  and `GuideView.swift`.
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

`ClipboardService` polls `NSPasteboard.general` every 0.5 s while auto-clean is on, but only
reads the clipboard after its `changeCount` actually changes, so idle ticks allocate nothing.
The `CleanerRegistry` runs the enabled `ClipboardCleaner`s in order; each cleaner's output
feeds the next, and any clipboard containing a TIFF flavor is skipped. Five cleaners ship,
enabled by default:

1. **Rich text & fonts** (`RichTextCleaner`) — requires at least one of RTF, RTFD, HTML;
   automatic cleaning also requires a plain-string flavor, decodes `data(forType: .string)`
   as UTF-8, clears the pasteboard, declares only `.string` and writes the text back.
   Manual **Clean Clipboard** can additionally derive text from RTF/RTFD/HTML via
   `NSAttributedString` when no string flavor was supplied.
2. **Tracking links** (`TrackingLinksCleaner`) — finds HTTP(S) links in the text with
   `NSDataDetector` and removes `utm_*`, `hsa_*`, `mtm_*`, `pk_*` and known click IDs
   (`fbclid`, `gclid`, `msclkid`, `mc_eid`, `igshid`, `_ga`, …), keeping other query items
   and the fragment. Empty queries lose their `?`.
3. **Invisible Unicode** (`InvisibleUnicodeCleaner`) — strips zero-width controls, word
   joiners, BOM, soft hyphen, bidi controls, invisible operators, fillers, tag characters,
   variation selectors and unassigned default-ignorable code points, and normalizes
   `U+202F` narrow no-break spaces to regular spaces. Joiners stay only in legitimate
   contexts: emoji ZWJ sequences (including a variation selector before the joiner),
   Arabic-script and Indic letter/mark pairs (covering Persian ZWNJ and Indic conjuncts),
   keycap offset selectors (`FE0F` before `U+20E3`), emoji variation selectors after real
   emoji bases, the three subdivision flag tag sequences, and Mongolian free variation
   selectors after Mongolian letters. Joiners after digits, ASCII keycap bases outside a
   real keycap, and Latin-script letters (including Vietnamese) are removed. Semantic
   format controls such as Arabic signs, Egyptian hieroglyph controls, shorthand controls
   and musical format controls are left alone.
4. **Document metadata** (`DocumentMetadataCleaner`) — removes lowercase HTML `<meta>`,
   `<link>` and `<base>` tags, JSON-LD (`application/ld+json`) script blocks, and YAML
   (`---`) or TOML (`+++`) front matter at the very start of Markdown when it contains a
   key-value line. HTML metadata is removed only when the text looks like an HTML document
   (`<!DOCTYPE html>`, `<html>`, `<head>` or `<body>`), so JSX components such as `<Link>`
   and code snippets are left alone. Horizontal rules and front matter lookalikes without
   keys are kept.
5. **Hidden markup & comments** (`HiddenMarkupCleaner`) — removes HTML (`<!-- … -->`), JSX
   (`{/* … */}`) and Markdown reference (`[//]: # (…)`, `[comment]: # (…)`, `[//]: <> (…)`)
   comments. In text that looks like an HTML document it also removes non-rendered
   lowercase `<script>`, `<style>`, `<template>` and `<noscript>` blocks, and elements
   hidden by a `hidden` attribute, `type="hidden"` on an input, or inline styles such as
   `display:none`, `visibility:hidden`, `opacity:0`, `font-size:0` and `mso-hide:all`.
   Script blocks and hidden elements in JSX/code snippets are preserved. Ordinary HTML
   comments are removed too, not only AI attribution comments. `aria-hidden` and
   `data-hidden` do not count as visual hiding.

Cleaners saved by older releases under the retired `aiWatermarks` ID are migrated to
**Invisible Unicode** and **Hidden markup & comments**; **Document metadata** starts off
for those saved preference sets and on for fresh installs.

## Adding a cleaner

Conform a type to `ClipboardCleaner` in its own `FreshPastes/Models/<Name>Cleaner.swift`,
append it to `CleanerRegistry.cleaners`, and add its `CleanerInfo` entry (id, title, blurb,
symbol) to `CleanerInfo.all` in `FreshPastes/Models/Cleaner.swift`. Plain-text cleaners can
reuse `cleaningPlainText(_:manual:using:)` from the protocol extension, and regex-based
cleaners can use the `CleanerSupport` helpers. The main window lists every catalogue entry
as a native toggle, the enabled set is persisted in `enabledCleaners`, and new installs
enable every cleaner in `CleanerID.allCases`. Add tests for the new cleaner in
`FreshPastesTests/`.

## Main window

The main window holds both settings and cleaners in one lightweight native view:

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

`swift test` runs the `FreshPastesTests` suite (109 cases, with one HTML-importer test
skipped when the TextKit helper service is unavailable): cleaner rules (rich text
flattened, plain text untouched by the rich-text cleaner, TIFF-bearing boards skipped,
manual RTF derivation), tracking-link stripping, Invisible Unicode removal with emoji,
flag, Mongolian, Arabic and Indic joiner preservation, Vietnamese/Latin joiner stripping,
keycap and digit handling, U+202F normalization, code-safe JSX/HTML handling,
hidden-comment and hidden-element removal, document-metadata removal, legacy preference
migration, registry chaining, snapshot helpers, preferences and app state, constants and
product metadata. The suite is pure-value and needs no window or live UI.

## CI and releases

GitHub Actions runs on every push to `main` and pull request:

- `CI` (`.github/workflows/ci.yml`) builds with warnings as errors, runs `swift test`, does
  a release build, and smoke-tests the `--screenshot` path for the main window and Guide.

Pushing a version tag (`v*`, e.g. `v1.0.0`) runs `Release` (`.github/workflows/release.yml`),
which tests, builds the release executable, signs it ad-hoc, packages
`FreshPastes-<tag>-macOS-<arch>.tar.gz` with a SHA-256 checksum, and publishes a GitHub
Release. Tags containing `beta` (e.g. `v1.1.0-beta.1`) are published as pre-releases. The
release is unsigned and unnotarized, and there is no `.app` bundle.
