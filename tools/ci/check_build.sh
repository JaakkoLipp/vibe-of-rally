#!/bin/sh
# Starts an exported build without a screen for 600 frames. Fails on a crash, a hang or any script error.
# Usage: tools/ci/check_build.sh path/to/binary
log=$(mktemp)
timeout -k 5 180 "$1" --headless --xr-mode off --fixed-fps 120 --quit-after 600 >"$log" 2>&1
code=$?
cat "$log"
if [ $code != 0 ]; then
	echo "error: $1 stopped with code $code" >&2
	exit 1
fi
if grep -qE 'SCRIPT ERROR|Parse Error|Failed to load|Failed loading' "$log"; then
	echo "error: $1 printed errors" >&2
	exit 1
fi
echo "ok: $1 ran 600 frames"
