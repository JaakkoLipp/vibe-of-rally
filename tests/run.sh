#!/bin/sh
# Runs the test files side by side, one Godot process per file and one per CPU core at a time. The files that
# measure time run after the rest, one at a time: beside other work their numbers say more about the neighbours.
# Usage: tests/run.sh [name part ...]
TIMED="test_ai_traffic test_ambience test_audio test_racing_line test_scenery test_tire_marks test_track"
cd "$(dirname "$0")/.." || exit 1
export GODOT="${GODOT:-godot}"
"$GODOT" --headless --xr-mode off --import >/dev/null 2>&1
out=$(mktemp -d)
export out
wanted=""
for f in tests/test_*.gd; do
	n=$(basename "$f" .gd)
	if [ $# -gt 0 ]; then
		hit=0
		for p in "$@"; do case "$n" in *"$p"*) hit=1 ;; esac; done
		[ $hit = 1 ] || continue
	fi
	wanted="$wanted $n"
done
# $1: how many at once. The names come on standard input.
run() {
	xargs -r -P "$1" -I NAME sh -c '
		"$GODOT" --headless --xr-mode off --audio-driver Dummy --fixed-fps 120 -s res://tests/run_tests.gd -- NAME.gd >"$out/NAME.log" 2>&1
		echo $? >"$out/NAME.code"'
}
for n in $wanted; do case " $TIMED " in *" $n "*) ;; *) echo "$n" ;; esac; done | run "$(nproc)"
for n in $wanted; do case " $TIMED " in *" $n "*) echo "$n" ;; esac; done | run 1
bad=0
for c in "$out"/*.code; do
	[ -f "$c" ] || { echo "FAIL  no test file matches: $*"; bad=1; break; }
	n=$(basename "$c" .code)
	# An error in a loop can print a million times. Once is enough.
	grep -vE '^(Godot Engine|OpenXR|$)' "$out/$n.log" | awk '!/ERROR|^ +(at:|\[|GDScript)/ || !seen[$0]++'
	grep -qE 'SCRIPT ERROR|Parse Error' "$out/$n.log" && { echo "FAIL  $n printed script errors"; bad=1; }
	[ "$(cat "$c")" = 0 ] || bad=1
done
rm -r "$out"
[ $bad = 0 ] && echo "ALL GREEN" || echo "FAILURES"
exit $bad
