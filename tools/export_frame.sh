#!/bin/sh
# Imports the project and makes the Steam Frame release build (Linux ARM64) in build/steam_frame/.
# Usage: tools/export_frame.sh     Set GODOT to the editor binary if it is not on PATH as `godot`.
set -e
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
PRESET="Steam Frame (Linux ARM64)"
OUT="build/steam_frame"
BIN="$OUT/vibe_of_rally.arm64"

if ! command -v "$GODOT" >/dev/null 2>&1; then
	echo "error: Godot not found (tried '$GODOT'). Set GODOT=/path/to/godot." >&2
	exit 1
fi

# Export templates are matched by the version without the build suffix: 4.8.stable.official.xxxx -> 4.8.stable.
version=$("$GODOT" --version 2>/dev/null | head -n 1)
version=${version%%.official*}
templates="${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates/$version"
for t in linux_release.arm64 linux_debug.arm64; do
	if [ ! -f "$templates/$t" ]; then
		echo "error: export template missing: $templates/$t" >&2
		echo "Install the Godot $version export templates (Editor > Manage Export Templates), or copy" >&2
		echo "templates/linux_release.arm64 and templates/linux_debug.arm64 from the Godot template archive into that folder." >&2
		exit 1
	fi
done

echo "importing project..."
"$GODOT" --headless --xr-mode off --import >/dev/null 2>&1 || true

mkdir -p "$OUT"
echo "exporting '$PRESET' to $BIN ..."
"$GODOT" --headless --xr-mode off --export-release "$PRESET" "$BIN"

missing=0
for f in "$BIN" "$OUT/vibe_of_rally.pck" "$OUT/vrpreferences.json"; do
	if [ ! -f "$f" ]; then
		echo "error: expected output missing: $f" >&2
		missing=1
	fi
done
[ "$missing" = 0 ] || exit 1
echo "ok: $BIN, $OUT/vibe_of_rally.pck and $OUT/vrpreferences.json are in place"
