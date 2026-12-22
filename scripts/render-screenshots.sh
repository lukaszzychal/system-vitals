#!/bin/bash
# Renders README and portfolio images from the app's real views with made-up data. Nothing is captured
# from the screen and nothing is read from or written to the author's settings, history or browser tabs.
# Usage: bash scripts/render-screenshots.sh [--video] [output folder]
# --video makes demo.mp4 and its poster instead of the images; it needs ffmpeg.
set -euo pipefail
cd "$(dirname "$0")/.."
VIDEO=false
if [ "${1:-}" = --video ]; then VIDEO=true; shift; fi
OUT="$(mkdir -p "${1:-build/screenshots}" && cd "${1:-build/screenshots}" && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "${WORK:?}"' EXIT

# One module out of three targets: drop the imports between them, both entry points and the host.
for file in Sources/SystemVitalsCore/*.swift Sources/SystemVitals/*.swift Sources/SystemVitalsWidget/*.swift; do
    [ "$(basename "$file")" = main.swift ] && continue
    sed -e '/^import SystemVitalsCore$/d' -e '/^@main$/d' "$file" > "$WORK/$(basename "$file")"
done
# Hooks for made-up data: which rows start expanded, icons for apps that are not running, widget size.
hook() {
    grep -qF "$2" "$WORK/$1" || { echo "render-screenshots: '$2' not found in $1" >&2; exit 1; }
    python3 - "$WORK/$1" "$2" "$3" <<'PY'
import sys
path, old, new = sys.argv[1:]
text = open(path).read()
open(path, "w").write(text.replace(old, new))
PY
}
hook AppListSection.swift '@State private var expanded: Set<String> = []' 'private var expanded: Set<String> {
        get { DemoState.shared.expanded }
        nonmutating set { DemoState.shared.expanded = newValue }
    }'
hook AppListSection.swift 'NSRunningApplication(processIdentifier: pid)?.icon' 'Demo.icon(pid)'
hook VitalsWidget.swift '@Environment(\.widgetFamily) private var family' 'var family: WidgetFamily = .systemSmall'

cp scripts/screenshots/*.swift "$WORK/"
xcrun swiftc -swift-version 6 -O -target arm64-apple-macos14 "$WORK"/*.swift -o "$WORK/render"
if $VIDEO; then
    # Raw frames on standard output; the size and rate match Video.swift.
    "$WORK/render" --video -AppleLanguages '(pl)' -AppleLocale pl_PL |
        ffmpeg -hide_banner -loglevel error -y -f rawvideo -pixel_format rgba -video_size 1680x1440 -framerate 24 -i - \
            -c:v libx264 -preset slow -crf 23 -pix_fmt yuv420p -movflags +faststart "$OUT/demo.mp4"
    ffmpeg -hide_banner -loglevel error -y -ss 15 -i "$OUT/demo.mp4" -frames:v 1 "$OUT/demo-poster.png"
    ls -l "$OUT/demo.mp4"
else
    "$WORK/render" "$OUT" -AppleLanguages '(pl)' -AppleLocale pl_PL
fi
