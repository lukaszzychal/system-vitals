# System Vitals

Personal macOS menu bar monitor. Proposal: `docs/PROPOSAL.md`, comparison: `docs/COMPARISON.md`,
decisions: `docs/adr/`, session log: `docs/SESSION-LOG.md` (append after every step).

## Languages

- UI: Polish (personal tool).
- Working docs (`docs/`): Polish. README: English.
- Code, comments, tests, commits, branches: English.

## Layout

- `Sources/SystemVitalsCore`: pure domain, no I/O. Test-first (Swift Testing, Given-When-Then).
- `Sources/SystemVitals`: system adapters (libproc, IOKit, notifications); AppKit `NSStatusItem` with a seeded position (the notch hides new items) and a SwiftUI panel in an `NSPopover`.
- `scripts/build-app.sh [--install]`: builds `build/System Vitals.app` (LSUIElement, ad-hoc signed).

## Checks before every commit

```sh
xcrun swift format lint --strict -r Sources Tests Package.swift
swift test
bash scripts/build-app.sh
```

## Rules

- No network calls by default; ntfy only when the user turns it on.
- No sandbox (it blocks reading other processes); no root helper, no fan control.
- Private sensor APIs stay behind one adapter; a failed read shows "—", never crashes.
- Own overhead target: < 0.5% CPU with the panel closed, < 60 MB RAM.

## Verifying the menu bar item

On macOS 26 status items are not in `CGWindowListCopyWindowInfo`. Check through accessibility:
`osascript -e 'tell application "System Events" to tell process "System Vitals" to get {description, position} of every menu bar item of every menu bar'`
