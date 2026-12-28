# System Vitals

Personal macOS menu bar monitor. It shows CPU, RAM and the chip temperature in the menu bar, and a panel
with details and a list of apps, where every app is the sum of all its processes (browser tabs, helpers,
XPC services) and every running copy is shown as a separate instance.

<img src="docs/images/demo.webp" alt="Demo: live readings, an alert when the browser takes too much memory, putting its unused tabs to sleep, and the history window" width="720">

<p>
  <img src="docs/images/panel.webp" alt="Menu bar item and panel: an alert for one app, CPU with per-core bars, memory, pressure, swap, temperature, battery, free disk space and the app list sorted by memory" width="270">
  <img src="docs/images/browser-tabs.webp" alt="The browser's row expanded: tabs with an estimated weight and a button that puts unused tabs to sleep" width="270">
</p>
<p>
  <img src="docs/images/history.webp" alt="History window: one hour of CPU, memory, swap in GB, temperature and battery, and the apps that used the most" width="400">
  <img src="docs/images/alert-settings.webp" alt="Alert settings: a threshold and a duration for every kind of alert" width="308">
</p>
<img src="docs/images/widget.webp" alt="Small and medium desktop widgets" width="480">

The interface is in Polish. The images come from the app's real views with made-up data
(`scripts/render-screenshots.sh`).

**Works today:** CPU (all cores, E/P clusters, per-core bars), memory (used, available, compressed,
pressure, swap), temperatures (chip, battery, thermal state), battery (level, time left, health and cycles
with a colour and an explanation, one notification when it gets worn, and which apps used the most CPU since
unplugging, as an estimate), free disk space, app list with search, sorting, process roles, quit and force
quit, info bubbles with definitions, text or icon labels in the menu bar, threshold alerts (memory pressure,
swap, CPU, heat, low battery, low disk space, and per app: memory, CPU, memory growth) with a duration,
hysteresis and macOS notifications; values under an alert turn orange or red in the menu bar.
Menu bar: choose from CPU, RAM, temperature, battery and free disk space, and how they are shown (panel,
"Pasek menu"): all of them; only values under an alert; or a compact form with one to four values at a time,
either the most needed ones or all in turns every 4 seconds. A pinned value stays visible next to the
changing ones. When macOS hides the item for lack of room it shows fewer values, down to a small icon.
Thresholds, durations and each kind of alert can be changed in the alert settings window (gear icon in the
panel); a single app can be muted from its right-click menu.
History: the last 7 days of CPU, memory, swap, temperature and battery (every 15 s) and the heaviest apps (every
minute) are kept in a local SQLite file; the "Historia" window shows charts for 1 hour, 24 hours or 7 days
and the apps that used the most (refreshed every 15 s while open). Nothing leaves the Mac.
Desktop widget (small and medium): CPU, memory, temperature, battery, the last hour and the three heaviest apps.
Browser extension (Brave, Chrome, Edge): tabs with an estimated weight inside the browser's row, and
putting tabs to sleep one by one or all unused for over 30 minutes.

Plan and decisions (in Polish): `docs/PROPOSAL.md`, `docs/COMPARISON.md`, `docs/adr/`.

## Requirements

- macOS 14 (Sonoma) or newer. Apple Silicon is the main target: temperatures come from Apple Silicon
  sensors, so on Intel Macs they may show "—".
- Xcode 16 or newer (Swift 6). Install it from the App Store, open it once to accept the license, then
  check the active toolchain:

  ```sh
  xcode-select -p          # should print /Applications/Xcode.app/Contents/Developer
  swift --version          # Swift 6.0 or newer
  ```

  If `xcode-select -p` points to the Command Line Tools, switch to Xcode:
  `sudo xcode-select -s /Applications/Xcode.app/Contents/Developer`.

Tested with Xcode 27.3 (Swift 6.4) on macOS 26, and with Swift 6.1 in CI.

## Build

```sh
git clone https://github.com/lukaszzychal/system-vitals.git
cd system-vitals
swift test                   # run the tests (optional)
bash scripts/build-app.sh    # builds "build/System Vitals.app"
```

The script builds a release binary, wraps it in an app bundle (menu bar only, no Dock icon) and signs it
ad hoc, which is enough to run it on the Mac that built it.

## Install

```sh
bash scripts/build-app.sh --install
```

This builds the app, copies it to `~/Applications/System Vitals.app` (replacing an older copy, which it
stops first) and starts it. No administrator password is needed.

### First run

- Look for `CPU 12% · RAM 64% · 54°` near the right end of the menu bar. Click it to open the panel.
- On macOS 26, if the item does not appear, allow it in **System Settings → Menu Bar**.
- On a MacBook with a notch and a full menu bar, macOS hides items that do not fit. Hold **⌘** and drag
  the item to the right to give it a better place; macOS remembers it.
- macOS asks once whether System Vitals may send notifications (alerts). Notifications can be switched off
  in the panel; alerts still show there and in the menu bar colours.
- No other permissions are requested. Processes of root and other users (system daemons) cannot be read
  without administrator rights, so the panel counts them as "without access" instead of guessing.

### Start at login

Switch on **Uruchamiaj przy logowaniu** at the bottom of the panel. The app then appears in **System
Settings → General → Login Items & Extensions → Open at Login**, where it can be switched off too. If macOS
asks for a confirmation, the panel shows a link to that page.

## Update

```sh
cd system-vitals
git pull
bash scripts/build-app.sh --install    # stops the running copy, installs and starts the new one
```

Settings (label style, sort order) are kept.

## Desktop widget

After installing, right-click the desktop → **Edit Widgets…**, search for **System Vitals** and drag the
small or medium widget onto the desktop (or into Notification Center).

- The app writes `widget.json` next to the history every 15 seconds; the widget only reads that file. It
  runs in the macOS sandbox with read access to that one folder (`scripts/widget.entitlements`).
- macOS decides how often a widget redraws (usually every few minutes), so the menu bar stays the live
  view. When the app is not running, the widget shows the time of the last data.
- If the widget is missing from the gallery, start the app once from `~/Applications` and reopen
  **Edit Widgets…**.
- If the widget shows old values and does not change, macOS may still know an older copy of the app.
  Re-register the installed one and restart the widget service:
  `/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f ~/Applications/"System Vitals.app" && killall chronod`

## Browser extension

Shows the browser's tabs in its expanded row (heaviest first) and puts tabs to sleep (Brave, Chrome, Edge,
Vivaldi, Chromium).

1. Install and start the app once: it registers its native messaging host with the browsers it finds.
2. Open `brave://extensions` (or `chrome://extensions`), switch on **Developer mode**, click **Load unpacked**,
   press ⌘⇧G and paste `~/Applications/System Vitals.app/Contents/Resources/browser-extension`.
3. Open the panel and expand the browser's row. The first list appears within 30 seconds.

What it can and cannot show:

- Extensions in a normal browser get no per-tab memory or CPU. The weight is an estimate measured inside
  each page: JavaScript heap (`performance.memory`; pages of one site may share it), element count and the
  share of time the page blocked its main thread. Exact numbers: the browser's Task Manager (⇧⎋).
- The extension sends only those numbers plus each tab's title and address to the host on this Mac, which
  writes `tabs-<browser>.json` next to the history. Nothing goes online. Sleep requests travel back as
  small files in `tab-commands/`.
- Optional automatic sleep: **Ustawienia alertów → Karty przeglądarki**. While the browser's "app memory"
  alert is on, its tabs unused for longer than the chosen time (default 30 minutes) go to sleep, at most
  once every 2 minutes. Off by default.
- Putting a tab to sleep is the browser's own "discard": the tab stays in the tab strip and reloads when
  clicked. The active, pinned and playing tabs are never put to sleep in bulk.
- After updating the app, click **Reload** on the extension in `brave://extensions`.

## Uninstall

```sh
pkill -x SystemVitals
rm -rf ~/Applications/"System Vitals.app"
rm -rf ~/Library/"Application Support"/SystemVitals      # lock file, history, widget and tab files
rm -f ~/Library/"Application Support"/{BraveSoftware/Brave-Browser,Google/Chrome}/NativeMessagingHosts/dev.lukaszzychal.system_vitals.json
defaults delete dev.lukaszzychal.system-vitals           # settings
```

Remove it from Login Items as well if you added it there.

## Troubleshooting

| Problem | What to do |
|---|---|
| The menu bar item is missing | macOS 26: System Settings → Menu Bar. Notch: free some space or ⌘-drag the item. |
| Launching the app does nothing | Only one copy runs; a second launch opens the panel of the running one. Check with `pgrep -lx SystemVitals`. |
| Temperature shows "—" | The sensor interface is private and may differ on new chips or on Intel Macs; everything else keeps working. |
| `swift test` fails with "no such module 'Testing'" | The Command Line Tools are active instead of Xcode; see Requirements. |
| A copied app will not open on another Mac | It is signed ad hoc for the Mac that built it. Build it on that Mac, or allow it once in System Settings → Privacy & Security → Open Anyway. |

## Development

```sh
swift test                                              # domain tests (Swift Testing)
xcrun swift format lint --strict -r Sources Tests Package.swift scripts/screenshots
bash scripts/render-screenshots.sh                      # README images as PNG in build/screenshots, made-up data
bash scripts/render-screenshots.sh --video              # the demo video as MP4 (needs ffmpeg)
bash scripts/build-app.sh
"build/System Vitals.app/Contents/MacOS/SystemVitals" --dump-apps          # grouped app list in the terminal
"build/System Vitals.app/Contents/MacOS/SystemVitals" --dump-alerts        # alerts the current state would raise
"build/System Vitals.app/Contents/MacOS/SystemVitals" --second-instance --open-alert-settings  # opens the settings window
"build/System Vitals.app/Contents/MacOS/SystemVitals" --second-instance --open-history  # history window; a second instance uses history-dev.sqlite
"build/System Vitals.app/Contents/MacOS/SystemVitals" --second-instance --publish-widget  # a second instance writes widget.json only with this flag
"build/System Vitals.app/Contents/MacOS/SystemVitals" --second-instance -notificationsEnabled NO &  # next to the installed copy, silent
```

`Sources/SystemVitalsCore` is the pure domain (no system calls, tested first); `Sources/SystemVitals` holds
the readers (libproc, IOKit, sysctl) and the AppKit/SwiftUI app. CI runs lint, tests and the app build on
every push and pull request.

## Author

**Łukasz Zychal** · [lukaszzychal.dev](https://lukaszzychal.dev/en/) · [LinkedIn](https://www.linkedin.com/in/lukaszzychal/)

Built with help from Claude Code.

## Licence

[GNU GPL v3.0](LICENSE) with one additional term (see [NOTICE](NOTICE)): you may use, copy and change the app for free; a changed version you share must stay under the same licence, with its source, and must keep the author's name and a link to this repository.
