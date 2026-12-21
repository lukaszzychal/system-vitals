# System Vitals

Personal macOS menu bar monitor: system CPU, memory pressure, temperatures, disk and battery, with
per-app totals that group every helper process and instance under its app, threshold alerts with
hysteresis, and short-term history.

Status: stage 1 in progress: live CPU, RAM and temperature, app list with roles; alerts next. Plan and decisions (Polish): `docs/PROPOSAL.md`, `docs/COMPARISON.md`, `docs/adr/`.

## Build and run

Requires macOS 14+ and Xcode 16+ (Swift 6).

```sh
swift test                         # domain tests
bash scripts/build-app.sh          # builds build/System Vitals.app
bash scripts/build-app.sh --install  # also copies it to ~/Applications and starts it
```

If the item does not show up on macOS 26, allow it in System Settings → Menu Bar.

Only one copy runs at a time; launching it again shows the running copy's panel.
For development, `--second-instance` runs a build next to the installed copy, and
`"build/System Vitals.app/Contents/MacOS/SystemVitals" --dump-apps` prints the grouped app list.
