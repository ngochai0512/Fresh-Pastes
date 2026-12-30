# AGENTS.md — Working Agreement

This file instructs AI coding agents working in this repo. Humans: `README.md` is the product doc; this is the collaboration contract. Keep both current — when a rule below is violated and it hurts, fix the code; when a rule is wrong, fix this file.

**Always update the docs when the project changes.** A behavior, layout, file, UI copy or build change is not finished until `README.md` and `AGENTS.md` — and the local-only notes when a timing, default, geometry or palette value moves — are updated to match.

## Orientation

Read this before exploring; it saves a full README pass.

- Native macOS menu-bar clipboard cleaner in Swift + SwiftUI, with SwiftUI views hosted in AppKit windows: **Plain Paste** turns copied rich text (RTF, RTFD, HTML) into clean UTF-8 plain text so pasting keeps only the words. Plain text is never altered, and clipboards carrying TIFF/image data are left alone. Built for Apple silicon; macOS 13.0 floor.
- Build system: one source of truth, `Package.swift` (swift-tools-version 5.9), an executable target `PlainPaste` built from `Sources/PlainPaste`. There is no Xcode project and no xcodegen. `scripts/package_app.sh` assembles and ad-hoc signs the double-clickable `PlainPaste.app` around the SwiftPM release binary; the bundle is gitignored.
- `Cargo.toml`, `build.rs` and `src/main.rs` are an optional packaging shim for environments that do not recognise SwiftPM packages: `build.rs` runs `swift build -c release`, copies the binary beside a tiny Rust launcher, and the launcher `exec`s it with the same arguments. **No UI, cleaning logic or product state lives in Rust.** The SwiftPM build is the real build.
- Entry point: `Sources/PlainPaste/PlainPasteApp.swift` → `PlainPasteApp.main()` starts `NSApplication` with `AppDelegate`. This is not a SwiftUI `App` lifecycle — it must not gain `@main`, and no second `@main` may appear.
- Layering (view–model–controller–service), one concern per file:
  - `PlainPasteApp.swift` — entry point; wires the delegate and starts the run loop.
  - `AppDelegate.swift` — `NSApplicationDelegate`: launch-option parsing (`LaunchOptions`: `--screenshot`, `--screen`, `--tab`, `--show-window`/`--welcome`, `--guide`, `--background`), activation policy, status item, app menu, wiring `AppModel`/`WindowManager`/`StatusBarController`, termination.
  - `Models.swift` — `MainTab` (titles, pane and window sizes), `CleanerID`, `CleanerStatus`, `CleanerInfo` (the cleaner catalogue and card copy), `DefaultsKey` (every `UserDefaults` key string), `PreferencesStore` (the only code that reads/writes preferences), and `AppModel` (the single `ObservableObject` holding UI state, status text, enabled cleaners, dock/login side effects).
  - `Cleaners.swift` — the clipboard engine: `PasteboardSnapshot` (immutable picture of one pasteboard state), `ClipboardCleaner` protocol, `RichTextCleaner` (the one active cleaner), `CleanerRegistry`, and `ClipboardService` (the 0.5 s poll timer and manual `cleanNow()`). No view touches `NSPasteboard` directly.
  - `WindowManager.swift` — owns every `NSWindow`: the main preferences window (three modules), the Guide window and the Cleaners window; fixed sizes, titlebar styling, centering, close behaviour, and the `--screenshot` capture path.
  - `StatusBarController.swift` — the menu-bar item and its menu (`Clear formatting from clipboard`, auto-clear toggle, `Preferences…`, `More…` submenu, `Quit`).
  - `MainWindowView.swift` — the preferences window UI: `MainWindowView` (sidebar + module switch), `WelcomePane`, `PreferencesPane`, `AboutPane`.
  - `CleanersView.swift` — the Cleaners window UI: active cleaner toggle and the five disabled **Later** cards.
  - `GuideView.swift` — the Guide/Roadmap window: a neutral tour of the active cleaner and the planned metadata cleaners.
  - `Theme.swift` — `Palette` (every colour), `AppIconView` (the placeholder app icon artwork), reusable controls (`CheckboxView`, `PreferenceCheckRow`, `SwitchToggle`, `PillButton`, `CleanerGlyph`, `StatusPill`) and `Formatters`.
  - `Mechanics.swift` — the numeric constants behind behavior and layout (poll interval, string encoding, dock toggle lockout, registered defaults, sidebar/window geometry). Values here, not literals at call sites.
- How cleaning works: `ClipboardService` polls `NSPasteboard.general` every 0.5 s while auto-clear is on. `CleanerRegistry.clean(snapshot:enabled:manual:)` runs each enabled `ClipboardCleaner` in order against the snapshot. `RichTextCleaner` skips any board with a TIFF flavor; requires at least one of RTF/RTFD/HTML; for automatic cleaning requires a plain-string flavor, then decodes it as UTF-8 (`Mechanics.stringEncoding`), clears the pasteboard, declares only `.string` and writes the text back. Manual **Clean Clipboard Now** (`manual: true`) may additionally derive text from RTF/RTFD/HTML via `NSAttributedString` when no string flavor exists, and still skips TIFF-bearing boards. Clipboard content is never stored, logged, persisted or sent anywhere.
- Adding a metadata cleaner (the planned extension point): conform a type to `ClipboardCleaner`, append it to `CleanerRegistry.cleaners`, and flip its `CleanerInfo.status` from `.later` to `.available` in `Models.swift`. The Cleaners card becomes a real toggle automatically and `enabledCleaners` persistence already carries it. Polling, the status menu, `cleanNow` and window code need no change. A cleaner that targets a new pasteboard flavor also extends `PasteboardSnapshot`.
- Preferences: all keys are in `DefaultsKey`; registered defaults are `Mechanics.registeredDefaults` (`autoClearEnabled=true`, `firstLaunch=true`, `hideWindowOnStartup=false`, `isDocked=false`, `showDockIcon=false`). `startAtLogin` and `hideWindowAtStartup` are not registered defaults and read false on a fresh domain. `startAtLogin` uses `SMAppService.mainApp` only when running inside a real `.app` bundle; during development the preference is still saved.
- Extension points between layers are closures on `AppModel` (`requestOpenCleaners`, `requestOpenGuide`, `applyDockPolicy`) and on `ClipboardService` (`isAutomaticEnabled`, `enabledCleanerIDs`, `onCleaned`) so the model never reaches up into windows or the app delegate.
- Third-party dependencies: none. Swift standard library, AppKit, SwiftUI, Combine, CoreGraphics, Foundation and ServiceManagement only.

### Quick Pre-flight

Before saying "done": build, exercise the screenshot path, confirm zero new warnings, and update the docs for every change they describe (see the rule at the top). Full checklist in section 9.

### Reference Docs

Primary sources for anything unfamiliar. Where a rule below is stricter than a doc, the rule below wins.

| Area | Reference |
| --- | --- |
| Swift language | https://developer.apple.com/documentation/swift |
| API naming & design | https://www.swift.org/documentation/api-design-guidelines/ |
| SwiftUI | https://developer.apple.com/documentation/swiftui |
| AppKit (`NSPasteboard`, `NSWindow`, `NSStatusItem`, `NSApplication`) | https://developer.apple.com/documentation/appkit |
| ServiceManagement (`SMAppService`) | https://developer.apple.com/documentation/servicemanagement |
| Swift Package Manager | https://www.swift.org/documentation/package-manager/ |
| Human Interface Guidelines | https://developer.apple.com/design/human-interface-guidelines/ |
| Swift Testing (when a test target exists) | https://developer.apple.com/documentation/testing |

Verify API availability against the macOS 13.0 floor (section 5) before using a symbol; ask first if it is newer.

## 0. Clean-Room and Provenance

This project is an independent implementation, not a port. The code and its docs are the record of the behavior this build implements and the values it uses.

- Do not copy code, strings, artwork or other resources from another application into this repo.
- Code, comments and docs describe this app's own behavior and values only. Never cite another product's internals — symbol names, addresses, bundle identifiers or extracted resources — in anything published.
- `MECHANICS.md` and `mechanics.json` are local-only working notes and are listed in `.gitignore`. Never commit them, paste them into README/AGENTS, or quote their contents in code comments.
- The public repo carries no third-party logos, brand names, promotional copy, links or UI captures. Keep the product name (Plain Paste), placeholder icon and Guide copy original to this project.

## 1. Verify, Don't Assume

- Read the code before changing it. Never edit from memory of an earlier turn.
- Use the build paths directly:

  ```sh
  # Real app: SwiftPM
  swift build
  swift build -c release
  swift run PlainPaste
  ./.build/debug/PlainPaste --screenshot /tmp/plain-paste.png
  ./.build/debug/PlainPaste --screen guide --screenshot /tmp/plain-paste-guide.png
  ./.build/debug/PlainPaste --screen cleaners --screenshot /tmp/plain-paste-cleaners.png

  # Double-clickable bundle (ad-hoc signed, gitignored output)
  ./scripts/package_app.sh

  # Optional Cargo packaging shim
  cargo build
  ./target/debug/plain-paste --screenshot /tmp/plain-paste.png
  ```

  `--screen` takes `welcome` (default), `preferences`, `about`, `guide` or `cleaners`; `--tab` takes `welcome`, `preferences` or `about`. Use `--screenshot` for automated visual checks: it renders the window off-screen without activating the app or taking key focus. A normal `swift run` or a bundle launch does activate the app and leaves a menu-bar item running, so don't leave one in a background job.
- There is no test target yet. Verify the clipboard engine with `swift build` plus a short scripted pasteboard probe (rich RTF/HTML + string gets flattened to `.string`; plain text stays byte-identical; TIFF-bearing boards are untouched; with auto-clear off nothing changes until manual **Clean Clipboard Now**). Do not add test infrastructure that needs a window or a live timer.
- After any change: rebuild and confirm zero new warnings. The warning bar is zero — today's warning is tomorrow's build error.
- When behavior is in question, the existing code wins, then the local working notes. Do not quietly substitute "what other clipboard managers do" for the documented rule.
- If a check fails, investigate the failure itself — don't "fix" it by weakening the check, unless it is provably wrong (then say so explicitly).

## 2. Small, Reversible Steps

- **Do not commit or push until the user says so.** Implement, verify, and stop with the working tree dirty. Committing, amending, rebasing, tagging, stashing and pushing all require an explicit instruction in the turn that asks for them; a request to build, fix or refactor something is not permission to commit. When the work is ready, report it and say what the commit would contain — then wait.
- One idea per change. Refactors stay behavior-identical; features stay minimal; never mix the two in one diff.
- Pure moves before behavior edits: relocate code first (build green), then change it (build green again).
- Never commit secrets, credentials, or local-only notes. Respect `.gitignore` (`MECHANICS.md`, `mechanics.json`, `*.app/` are ignored here; `.build/`, `.swiftpm/`, `target/` and `.DS_Store` come from the global ignore).
- Never run destructive or irreversible git commands (e.g. `git reset --hard`, `git clean -fd`, `git checkout -- .`, `git push --force`, `git branch -D`, `git stash drop`, `git rebase` on pushed commits or on main). If one seems necessary, stop and ask first, and describe what would be lost.
- Never try to disable, bypass, escape or loosen the sandbox such as "-disable-sandbox" or any equivalent parameters like that.
- Never skip hooks or amend someone else's commit.
- Never run `sudo`, `rm -rf`, or `defaults write` / `defaults delete`. Don't touch system settings or files outside the repo. Note that clipboard probes do write the user's pasteboard; restore or state what was left on it.
- Only touch files/folders explicitly named in the task or a path the user gives you. If a task seems to require anything outside that scope, stop and ask rather than assuming it is in bounds.
- Off-limits without an explicit ask: `Package.swift` (target layout and platform floor), `.gitignore`, `scripts/package_app.sh` (bundle identity, `Info.plist`, version, copyright) and the Cargo shim files. Structural changes here invalidate the build or the record of what was verified.

### File Deletion Policy

- Always ask for permission (via the dialog in OpenCode) before deleting a file that has become unnecessary after a refactor.
- If the user says no, do not delete it.
- If the user says yes, don't hard-delete — move it to the parent folder of the project it came from.
  - *Illustrative example:* a superseded helper file goes to `~/Desktop`, not the bin. Apply the same pattern (project folder → its parent) to whatever project you are in.

## 3. Architecture Hygiene

- **Reuse before writing.** Code should be reusable, and new code must not overlap something that already exists: search first, then call or extend the existing helper, type, switch, formatter or view instead of copying or re-implementing it. If two blocks differ only in a small detail, parameterise the shared one rather than forking the body. One concept has one home (for example `DefaultsKey`, `Palette`, `CleanerInfo.all`, `Mechanics`).
- Cleaning logic lives in `Cleaners.swift` and deals in `PasteboardSnapshot` values. Views never read or write `NSPasteboard`; `WindowManager` never cleans; `ClipboardService` never opens windows. If `AppModel` needs a side effect, route it through the existing closure hooks rather than importing the delegate.
- Every timing, tolerance, default and layout constant used for behaviour belongs in `Mechanics.swift` (`pollInterval`, `stringEncoding`, `dockCheckboxLockout`, `registeredDefaults`, sidebar/titlebar metrics); colours belong in `Palette`; sizes for the three main tabs belong in `MainTab.paneSize`/`windowSize`. Never re-derive `0.5`, `0.8` or a hex palette value at a call site.
- Preferences: every key string is a `DefaultsKey` constant. `PreferencesStore` is the only type touching `UserDefaults` for app state; `AppModel.set*` methods write through it and fan out side effects (dock policy, login item, monitoring). Renaming a key silently resets users' settings — add a new key or keep the old one.
- The clipboard is private user data: never log, persist, cache, transmit or display its contents beyond deriving the cleaned string in memory and the generic status line (`manualStatus`). No history, no analytics, no network code.
- Adding a cleaner is a four-place change: a `CleanerID` case, the `CleanerInfo.all` entry (title, blurb, symbol, tint, status), a `ClipboardCleaner` conformance appended to `CleanerRegistry.cleaners`, and — only if it reads a flavor the snapshot does not carry — `PasteboardSnapshot`. Flip `status` to `.available` only when the cleaner actually works and is tested.
- `--screenshot` (with `--screen`) is the automated visual contract: it must keep rendering without activating the app or stealing focus, and write a non-empty PNG. The normal launch path stays menu-bar-only (status item, no window) until `--show-window`, `--guide` or a menu command opens one.
- AppKit windows are created and kept in `WindowManager`; SwiftUI views are stateless presentations fed by `AppModel` or explicit parameters. Don't create `NSWindow`s in views or `@State` in the delegate.
- No dead code, no commented-out code, no "temporary" hacks without a one-line note saying when they go away. Delete rather than comment out.

## 4. Dependencies

- The project has no third-party dependencies, and that is a feature: it builds with Xcode command-line tools alone. A new SPM dependency requires explicit approval before adding — propose it with a one-line reason, don't add one silently while solving an unrelated problem.
- Prefer the standard library or system frameworks. Pin any approved dependency to an exact version range; never "latest" or unbounded.
- Removing a dependency is its own reviewable step — don't bundle it with a feature or refactor commit.

## 5. Toolchain

- `swift-tools-version: 5.9`; minimum deployment target macOS 13.0 (`platforms: [.macOS(.v13)]`); `Package.swift` declares one executable target `PlainPaste` under `Sources/PlainPaste`, linking AppKit, SwiftUI and ServiceManagement. Keep the floor unless asked: `MainTab`/`WindowManager` and `SMAppService.mainApp` must stay available.
- Built and tested with Swift 6.4.4 on the macOS 26/27 SDK (README). If local Xcode and the command line differ, say which one you built with rather than silently reporting a result from the other.
- The Cargo shim (`Cargo.toml`, `build.rs`, `src/main.rs`) exists only for environments that do not recognise SwiftPM packages. It compiles the Swift release build and `exec`s it; keep it in sync with the SwiftPM binary name/paths, never move product logic into Rust.
- `scripts/package_app.sh` builds `PlainPaste.app` with `Info.plist` (`CFBundleIdentifier` `local.plainpaste`, display name Plain Paste, version 1.0, `LSUIElement` true, minimum macOS 13.0) and ad-hoc signs it with `codesign --force --deep --sign -`. There are no entitlements and no App Sandbox. Notarization is not set up. Do not claim the app is sandboxed, signed with a Developer ID or notarized.
- `SMAppService.mainApp` for "Start at login" only takes effect from a real `.app` bundle; under `swift run` the preference is saved but has no login-item effect. That limitation is documented, not a bug to paper over.

## 6. Conventions

- **Indentation:** 4 spaces, one level per nesting. No tabs, no trailing whitespace.
- **No one-line code** where it hurts readability. Chains of modifiers, multiple statements, and closures with a real body go multi-line, one modifier per line.
- **Exceptions — one-line is allowed only for these:**
  - A single trailing closure with a short body, e.g. `.filter { !$0.isLocked }`.
  - Subscript or optional-chaining access, e.g. `item?.position ?? .zero`.
- **Style for SwiftUI properties:**

  Good:
  ```swift
  Image(nsImage: icon)
      .resizable()
      .frame(width: 96, height: 96)
      .clipShape(RoundedRectangle(cornerRadius: 20))
  ```

  Bad:
  ```swift
  Image(nsImage: icon).resizable().frame(width: 96, height: 96).clipShape(RoundedRectangle(cornerRadius: 20))
  ```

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
var title: String {
    switch self {
    case .richText:
        return "Rich text & fonts"
    case .trackingLinks:
        return "Tracking links"
    }
}
```
Exception: if multiple cases return the same value, comma-separate them:
```swift
var isActive: Bool {
    switch status {
    case .available:
        return true
    case .later:
        return false
    }
}
```

- **Files and types:** `UpperCamelCase` types, one primary type per file where the file is named after it (existing views and helpers in `Theme.swift` are the established exception; new windows get their own `SomethingView.swift`). A new subsystem gets its own file under `Sources/PlainPaste/`. Views do not import or call services directly; services do not mutate the model.
- **Comments:** every function, method and initializer that isn't a trivial SwiftUI `body` has a `///` doc comment that says what it does in plain language: a short summary, then how only where that helps the reader. Aim for 1–3 lines; a genuinely complex function may use up to 4. Keep the technical values a reader needs (units, limits, named constants), drop the rest. Block-level `// MARK: -` sections and short `//` notes before a non-obvious block are welcome. Never restate a line of code, and never cite another product's symbols or addresses (section 0). No process markers (`NEW`, ownerless `TODO`, conditional-free `FIXME`).
  Each file header contains a small comment that covers what the file does.
- **Magic numbers:** name them in `Mechanics` or `Palette`. A literal is acceptable only where the surrounding expression is the definition.
- **Accessibility:** icon-only controls (the status item) keep their accessibility label and tooltip; selection state is exposed; nothing clips at larger text sizes — prefer minimum sizes over fixed frames unless the fixed geometry is the documented contract (`MainTab.paneSize`, Cleaners/Guide window sizes).
- **UI text:** user-facing copy is product copy — don't "improve" wording unprompted; flag inaccuracies instead. Keep the product name **Plain Paste** and neutral copy in every new string.
- **API currency:** do not use deprecated or soon-to-be-deprecated APIs. Prefer current alternatives; check the symbol against macOS 13 availability, and guard newer symbols with `@available`/`if #available` rather than raising the floor.

## 7. Error Handling

- Never crash and never fail silently. Pasteboard writes happen only after a successful clean; if decoding or writing fails, leave the clipboard untouched and report a generic status through `manualStatus` (e.g. nothing to clean / could not clean).
- `try?` and empty `catch` blocks require a one-line comment explaining why ignoring the error is safe (e.g. optional icon lookup falling back to a system symbol).
- No force-unwraps or `try!` in model, service or window code. `!` is acceptable only where the invariant is local and obvious within a few lines (e.g. a known system symbol name).
- Don't dump raw `localizedDescription` into the UI without review; it is technical text, not product copy. Login-item log lines may use `NSLog`.
- Preferences writes must not loop: `set*` methods save, update published state, then trigger side effects once; observers from AppKit/SwiftUI must not write back into the same preference.

## 8. Testing

- There is no test target yet. Verification is `swift build` (zero new warnings), the `--screenshot` path for every screen touched, and scripted pasteboard probes for cleaning changes. If a test target is added, it is `PlainPasteTests` using Swift Testing and stays pure-value (snapshot → cleaned text, `Mechanics` constants, `CleanerInfo` catalogue); no windows, timers, wall-clock or filesystem.
- Keep clipboard probes deterministic: set the pasteboard explicitly, wait on the known `Mechanics.pollInterval` with margin, assert on `NSPasteboard.PasteboardType`s and the resulting string. Restore or report what was left on the pasteboard.
- A new pure type or cleaning rule arrives with a probe/test that fails before the change and passes after.
- Rendering is verified with `--screenshot` and an eyeball check (logical sizes: main window is a 160 pt sidebar plus the active pane — Welcome 584×235, Preferences 481×178, About 524×271 — Guide 744×483, Cleaners 620×584; see `Models.swift`/`WindowManager.swift`), never with pixel assertions or performance timing.
- `--screen` screenshots must be non-empty PNGs and must not activate the app; a check that steals focus from the user is a failure.

## 9. Definition of Done

Before reporting a change as finished, confirm all of the following:

- [ ] `swift build` succeeds with zero new warnings.
- [ ] The screenshot path still runs: `./.build/debug/PlainPaste --screenshot /tmp/plain-paste.png` (and `--screen <screen>` for each screen touched) writes non-empty PNGs without activating the app.
- [ ] Cleaning changes pass a pasteboard probe: rich text + string is flattened to `.string` only; plain text is byte-identical; TIFF-bearing boards are untouched; auto-clear off leaves the board alone until manual clean.
- [ ] No dead code, commented-out code, or unexplained temporary hacks left behind.
- [ ] New code calls or extends existing helpers instead of duplicating them (see §3 "Reuse before writing").
- [ ] No new dependency added without approval (section 4).
- [ ] No deprecated API introduced (section 6).
- [ ] No third-party internals, bundle identifiers or captured resources added to code, comments or docs; local-only notes remain untracked (section 0).
- [ ] Docs updated for every change they describe (`README.md`, `AGENTS.md`, and local notes if a value moved) — always update the docs when the project changes.
- [ ] Nothing committed, amended, tagged or pushed unless the user asked for it in this turn (section 2).
- [ ] Commit message follows the Conventional style in section 11 — drafted in the report, not applied until asked.

If any box can't be checked, say so explicitly in the report rather than omitting or hiding it.

## 10. Communication

- Plan mode means read-only: observe, analyze, propose. Never edit, run write-shaped commands, or change configs while planning.
- Ask when scope is ambiguous (granularity, defaults, irreversible choices); otherwise decide and state assumptions briefly.
- If stuck on a requirement that can't be resolved by stating an assumption — especially anything irreversible or security-relevant — stop and ask rather than guessing.
- Report in this shape: what changed (files), why, how verified (build result, screenshot path, pasteboard probe result), what's left. Short and factual.
- Push back when asked to do something harmful — deleting or weakening checks to go green, committing secrets or local-only notes, or copying another app's assets in. Explain why, and offer the safe alternative instead of just refusing.

## 11. Commits & PRs

- Nothing here happens until the user asks. Prepare the change, leave it uncommitted, and offer the message (section 2).
- Suggesting is not committing. When the user says 'suggest commit message', it means suggesting.
- Conventional style: `type(scope): imperative summary` — e.g. `feat(cleaners): add tracking-link cleaner card`.
- Types: `feat`, `fix`, `refactor`, `test`, `docs`, `chore`.
- Body (when non-trivial): what moved, why, verification line. Pure refactors state "no behavior change" explicitly.
- One logical change per commit — don't bundle a refactor and a feature, and don't spread one change across unrelated commits. You need to split commits when there are features and refactors mixed together.
- PRs: one logical change, targeting `main`, with what/why/how-verified and any unchecked DoD boxes.

## 12. Shipping Status

The public repo is `FreshPastes`; the app builds with `swift build` and packages locally with `scripts/package_app.sh` (ad-hoc signed `PlainPaste.app`, version 1.0, bundle identifier `local.plainpaste` stamped in `scripts/package_app.sh`). There is no CI, no release workflow, no notarization, no Sparkle updater and no test target yet. The bundle identifier, placeholder icon and marketing copy are provisional; the product name, icon and marketing copy still need their own trademark and legal review before distribution. Five metadata cleaners (tracking links, image metadata, whitespace & line endings, contact & calendar cards, archive & file metadata) are visible as disabled **Later** cards — they are roadmap, not shipped features; don't describe them as working until they clean.
