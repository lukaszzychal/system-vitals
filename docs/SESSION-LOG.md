# Session log

## 2026-12-21
- Created the project folder `~/Projects/system-vitals`.
- Probed this Mac: Apple Silicon, macOS 26.6, ~1100 processes, Brave ~300 processes,
  `thermalState` works, IOHID sensor API available without root, `powermetrics` needs sudo.
- Wrote `docs/PROPOSAL.md`: metrics and sources, browser-window limitation, variants A/B/C
  (recommended A: Swift + SwiftUI), stages, risks, open decisions.
- Author decisions: variant A (Swift + SwiftUI), menu bar shows CPU, RAM and temperature,
  widget in stage 2, name `system-vitals` kept, browser-tab breakdown (extension) later.
- Compared Stats, MissionBar and iStat Menus in `docs/COMPARISON.md`; adopted combined
  menu bar item, E/P cores, duration-based alert rules, search, quit/force quit, 1 h history.
- Stage 0: created private repo lukaszzychal/system-vitals (main = docs only), branch
  `feat/stage-0-skeleton`: SwiftPM package (Core + app), `MenuBarLabel` test-first (red → green),
  swift-format config, `scripts/build-app.sh`, CI (lint, test, app build), ADR 0001, CLAUDE.md.
- Found: a SwiftUI `MenuBarExtra` item was not visible (full menu bar, new items start under the
  notch). Switched to `NSStatusItem` with a seeded position, like Agent Status. Verified through
  accessibility: item at x=1063 pt next to Agent Status, click opens the panel, 0.1% CPU, ~50 MB RSS.
- macOS 26 does not list status items in `CGWindowListCopyWindowInfo`; use System Events instead.
- PR #1 still open on GitHub when stage 1 started: stage 1a branches from `feat/stage-0-skeleton`.
- Stage 1 split into PRs: 1a live readings + label style, 1b per-app list, 1c alerts.
- Probed this Mac (M2 Max, 64 GB): 63 IOHID temperature sensors readable without root in ~78 ms
  ("PMU tdie*" = die, "PMU tdev*", "gas gauge battery", "PMU tcal" = calibration constant);
  the kernel lists 4 E cores first, then 8 P cores (checked with 8 busy `yes` processes).
- Stage 1a: Core (test-first, 18 tests): CPU load with E/P clusters and UInt32 wrap, Activity Monitor
  memory formula, pressure levels, temperature zones; label segments and `LabelStyle` (text/icons).
  App: readers (host_processor_info, host_statistics64, sysctl, IOHID via dlsym), background sampler
  (CPU/RAM 2 s, sensors 6 s), panel with details, label style picker (Tekst / Ikony), saved in defaults.
- Verified live: CPU matched `top` within normal drift, RAM 87–88% = 56 GB (compressed 32 GB + wired
  6 GB + apps), 50 °C, panel and both label styles render; own cost 0.0% CPU, ~42 MB RSS.
- Noted on this Mac: memory pressure "warning", swap 34.6 of 36 GB used.
- PR #1 and #2 merged (2026-12-21). Branch `fix/panel-readability`: opaque panel background (glass
  washed out grey text), `ByteFormat` (one decimal in GB, whole MB below 1 GB, integer maths,
  test-first), E/P core bars grouped and labelled with tooltips, pressure tooltip. 21 tests.
- Stage 1b (`feat/stage-1b-app-list`, on top of `fix/panel-readability`): probe showed the
  responsibility API works (Brave helpers → Brave), rusage CPU times are Mach ticks (125/3 ns on M2),
  ~1214 processes in ~36 ms, ~230 root processes unreadable without privileges.
  Core (test-first, 31 tests): `ProcessCPU.shares`, `AppGrouping` (self → responsible → parent chain →
  outer .app bundle → same name; instances per running copy), `AppListQuery` (sort, search ignoring
  case and Polish diacritics incl. "ł"). App: `ProcessReader`, `ProcessSampler` (only while the panel is
  open), `AppActions` (quit / force quit), app list with search, sort, expand, inline quit confirmation.
- Verified live: 960 processes in 269 groups, 235 without access; Brave 335 processes and 76.4 GB,
  confirmed independently by `top` (331 processes, 76.5 GB): footprint includes compressed and
  swapped memory, which explains the 44 GB swap. Instances shown (an app with ×7).
- Not verified by automation: search typing and quit from the context menu (the transient popover
  closes when the user works on the Mac); search logic is unit-tested; quit left for the author.
- PR #3 and #4 merged. The failed CI run the author linked (50868857573) was #3 before the fix
  (slow type-check on the runner's older Swift); later runs and main are green. CI now prints the toolchain.
- Branch `feat/process-roles-and-info`: single instance (flock in Application Support, second launch
  shows the first one's panel; `--second-instance` for development), info bubbles with definitions
  (`Glossary`, `InfoButton`), process roles from the command line (Chromium/Electron `--type`, interpreter
  script or module, inline code), secrets masked in command lines, per-role totals per app,
  `--dump-apps` for checks without the UI. 39 tests.
- Verified: one copy after `open -n` twice and a direct launch; two only with `--second-instance`.
  Dump: Brave 313 tab/frame renderers = 73.2 GB of 78.2 GB; Antigravity's servers named (server.py,
  codegraph.js, blender-mcp); node `-e` shown as "kod z polecenia".
- Limit stated to the author: which tab a renderer serves is not visible from outside the browser.
- Branch `fix/single-info-bubble`: the "i" showed the definition twice (bubble on click + hover tooltip a moment later); now click only, no focus ring on panel open; core bar tooltips shortened to the group name.
- Branch `docs/build-and-install`: README rewritten in English with requirements, build, install, first run, login items, update, uninstall, troubleshooting and development; checked on a clean clone (39 tests, app bundle built).
- CI on PR #7 did not start: GitHub Actions billing (failed payment or spending limit). CI now skips docs-only changes.
- Branch `fix/webkit-grouping`: macOS lists WebKit XPC services (com.apple.WebKit.*, one per window/web view) as running apps, so Grammarly Desktop windows showed as "Superhuman Web UI (Window) ×7" with a blank icon, and WebKit windows of different apps could merge. Such entries are no longer owners; the process joins the app macOS holds responsible. WebKit roles added; the app list "i" now explains "N proc." and "×N". On this Mac: Grammarly Desktop ×1, 12 proc., 1.7 GB (7 WebKit windows). 42 tests.
- Branch `feat/stage-1c-alerts` (2026-12-22): alerts. Core: `AlertTracker` (duration, hysteresis 0.9, notify once, 1 h cooldown), `AlertSignals` + `AlertRules.defaults` (pressure yellow 5 min / red now; swap 75% 10 min / 90% 5 min; CPU 90% 2 min; thermal serious/critical; app memory 25% RAM 10 min / 50% 1 min; app CPU > 1 core 5 min; app growth > 4 GB/h), `MemoryGrowth`. App: `AlertMonitor` walks processes every 15 s (~0.06% CPU measured), `AlertNotifier` (UserNotifications, asks only when enabled), "Alerty" section with a notifications switch, orange/red values in the menu bar, generated glossary, `--dump-alerts`. 58 tests.
- Live check: after 100 s 1 alert (Brave 87 GB), after 5.5 min 3-4 (swap 98%, pressure, Antigravity 121% CPU). The panel got taller than the screen and lost its top: alert rows are now one line (detail on hover) and the app list shrinks to fit. Found that `-notificationsEnabled NO` came in as a string and was read as "on": the test copy may have asked the author for notification permission and sent real banners; fixed with `bool(forKey:)`.
- 2026-12-22: Actions quota (private repos ~14 of 12 USD) caused the earlier CI blocks. Fix PRs in other repos: portfel-scanner #4, smartlister-ai #34, cyfromat #55 (not this repo).
- Branch `feat/alert-settings` (2026-12-22): part 1d. Core `AlertSettings` (rules, switched-off kinds, muted apps; JSON with field-by-field fallback to defaults, `sanitized()`), `AlertSignals.make(settings:)` skips muted apps and switched-off kinds. App: "Ustawienia alertów" window (gear in the panel, `--open-alert-settings` for screenshots), right-click "Wycisz alerty tej aplikacji" and a bell.slash mark, the info bubble shows the current values. 6 new tests (seen failing first), 64 pass. Window checked on screenshots (first too short, values far from steppers; fixed). Settings are shared with the installed copy (same bundle id), so the test copy changed nothing.
- Branch `fix/release-closed-views` (2026-12-22): after installing 1d the author's copy idled at ~3% of a core and 112 MB. Measured on a test copy (settled, 40 s windows): never opened 0.7% / 50 MB; after opening and closing the settings window 1.5% / 75-83 MB; the closed window's SwiftUI view kept re-rendering on every reading (`NSHostingView` in `sample`). Fix: the settings window drops its content on close; the panel keeps one hosting controller but shows an empty view while closed (rebuilding the controller made NSPopover open at zero size). After settings + 4 panel openings, all closed: 0.5% of a core. RSS stays ~95 MB (freed pages not returned at once). Note: AX clicks on the status item always open (the transient popover closes itself first); one test sent Escape via System Events to the front app, not to be repeated.
- Branch `feat/history` (2026-12-22), stage 2a: history. Core `History.swift` (HistoryPoint, AppHistorySample, `HistorySeries.downsample` into 240 buckets, `HistorySeries.segments` to break lines over gaps, `TopConsumers.rank` averaging over every recorded minute, `HistoryRecording.appSamples` keeping the 15 heaviest by CPU and by memory); 8 new tests written first and run red (72 in total). `MemoryPressure.level` moved to one place (alerts and history). App: `HistoryStore` (SQLite via the system `SQLite3` module, WAL, one serial queue, 7-day pruning every hour), `HistoryRecorder` hooked to the 15-second alert check (system point every check, apps every 4th), "Historia" window with Swift Charts (CPU, RAM, swap, temperature; 1 h / 24 h / 7 days) and a top-consumers table; window code shared with the settings window (both release their content on close). A `--second-instance` copy writes `history-dev.sqlite`. Verified: recording on a test copy (2 points in 40 s, 24 apps in the first minute, Brave 83.2 GB), window on seeded synthetic data (screenshot deleted), idle with recording 0.57% of a core. Estimated size: about 20-25 MB for a full week. A SQL `DELETE` on the dev database was stopped by a safety check; the gap logic is covered by a test instead.
- Branch `feat/widget` (2026-12-22), stage 2b: desktop widget and 15-second refresh of the open history window. No Xcode project or XcodeGen needed: the widget is a SwiftPM executable target (`SystemVitalsWidget`, WidgetKit, `@main WidgetBundle`) that `scripts/build-app.sh` packs as `Contents/PlugIns/SystemVitalsWidget.appex` (NSExtension `com.apple.widgetkit-extension`), signed ad-hoc with `scripts/widget.entitlements` (sandbox + read-only temporary exception for `~/Library/Application Support/SystemVitals/`), then the app without `--deep`. A probe with a separate `.probe` bundle id proved that pluginkit registers an ad-hoc signed widget; it was unregistered and deleted. Data: core `WidgetSnapshot` (latest point, 30-slot one-hour trends, three heaviest apps by memory, alert count, stale after 2 min; 4 tests written first and run red, 76 in total) written by `WidgetPublisher` to `widget.json` every check, `WidgetCenter.reloadTimelines` at most once a minute; the widget reads the file via the real home from `getpwuid` (sandbox home is the container). A second instance writes it only with `--publish-widget`. Verified the JSON from a test copy (4 s old, CPU 24%, RAM 61%, 54°, Brave 50.1 GB). Not verified: the widget on the desktop (chronod starts it only when added; needs the author).
- Branch `fix/widget-entry-point` (2026-12-22): after installing #13 the widget was missing from Edit Widgets. pluginkit had it, but chronod's `getAllDescriptors` failed: the extension exited with exit(0) after ~20-35 ms. Widgets built by Xcode (Microsoft Office, Calendar) use the entry point `_NSExtensionMain`; ours used the plain `main`. Fix: link the widget target with `-e _NSExtensionMain` (`unsafeFlags` in Package.swift, allowed for a root package). After installing the fixed build and restarting chronod: `getAllDescriptors result`, descriptor cache updated, the widget listed among the cached descriptors. Notes: `log` is shadowed in this zsh, use `/usr/bin/log`; chronod purges ("shouldn't cache it") widgets from apps outside the usual places, so a probe in a temp folder proves nothing; reloads requested by the app are logged as "Ignoring restricted or unknown extension dev.lukaszzychal.system-vitals" (to check later; the widget's own 5-minute timeline still applies).
- Branch `feat/widget-pressure` (2026-12-22): memory pressure in the widget (coloured dot and word, same colours as the panel). `MemoryPressure.displayName` and `init(level:)` moved to the core (2 tests written first and run red, 78 in total); the panel uses the same names. The system ProgressView rendered as "unsupported" in an offline ImageRenderer check, so the bars are plain capsules now. Offline render of both sizes (small 170x170, medium 364x170) checked; "podwyższone" was cut off in the small size, fixed with a scale factor. Installed: chronod renders the author's small widget (164x164); the widget process idles at 0.0% CPU, ~35 MB while macOS keeps it alive.
- Branch `fix/widget-stale-reloads` (2026-12-22): the widget showed "Alerty: 2" and CPU 9% while the panel had no alerts and 27%. `widget.json` was correct (5 s old, 0 alerts); every widget reload failed with `WidgetArchiver.ValidationError.bundleStubNotSupported` ("Bundle version did not match; LaunchServices DB may need to be rebuilt"), because LaunchServices still had build copies (`build/`, a temp worktree build) with other build numbers. Unregistered them and re-registered the installed app: reloads succeed for both of the author's widgets. Prevention: `build-app.sh` unregisters the build copy and registers the installed one on `--install`; the widget shows "Dane z HH:MM" before the alert count when data is older than 2 min; `--install` also stops a widget process of the old version (it kept running and its reloads were rejected too). Verified: a fresh `--install` followed by a successful widget reload with no manual steps. README troubleshooting line added.
