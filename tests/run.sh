#!/bin/sh
# Runs all test files at the same time, one Godot process each. Usage: tests/run.sh [name part ...]
cd "$(dirname "$0")/.." || exit 1
GODOT="${GODOT:-godot}"
"$GODOT" --headless --xr-mode off --import >/dev/null 2>&1
out=$(mktemp -d)
for f in tests/test_*.gd; do
	n=$(basename "$f" .gd)
	if [ $# -gt 0 ]; then
		hit=0
		for p in "$@"; do case "$n" in *"$p"*) hit=1 ;; esac; done
		[ $hit = 1 ] || continue
	fi
	( "$GODOT" --headless --xr-mode off --audio-driver Dummy --fixed-fps 120 -s res://tests/run_tests.gd -- "$n.gd" >"$out/$n.log" 2>&1; echo $? >"$out/$n.code" ) &
done
wait
bad=0
for c in "$out"/*.code; do
	n=$(basename "$c" .code)
	grep -vE '^(Godot Engine|OpenXR|$)' "$out/$n.log"
	grep -qE 'SCRIPT ERROR|Parse Error' "$out/$n.log" && { echo "FAIL  $n printed script errors"; bad=1; }
	[ "$(cat "$c")" = 0 ] || bad=1
done
rm -r "$out"
[ $bad = 0 ] && echo "ALL GREEN" || echo "FAILURES"
exit $bad
