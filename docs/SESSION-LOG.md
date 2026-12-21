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
