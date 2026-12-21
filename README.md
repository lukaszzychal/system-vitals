# System Vitals

Personal macOS menu bar monitor: system CPU, memory pressure, temperatures, disk and battery, with
per-app totals that group every helper process and instance under its app, threshold alerts with
hysteresis, and short-term history.

Status: stage 0 (skeleton). The menu bar item shows `CPU — · RAM — · —°` until the readers land in
stage 1. Plan and decisions (Polish): `docs/PROPOSAL.md`, `docs/COMPARISON.md`, `docs/adr/`.

## Build and run

Requires macOS 14+ and Xcode 16+ (Swift 6).

```sh
swift test                         # domain tests
bash scripts/build-app.sh          # builds build/System Vitals.app
bash scripts/build-app.sh --install  # also copies it to ~/Applications and starts it
```

If the item does not show up on macOS 26, allow it in System Settings → Menu Bar.
