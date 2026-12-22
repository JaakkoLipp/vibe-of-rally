#!/bin/sh
# Runs a SceneTree script with real rendering on a software GPU, for screenshots. Usage: shot.sh script.gd [args]
script=$1; shift
timeout -k 2 "${SHOT_TIMEOUT:-90}" xvfb-run -a "${GODOT:-godot}" --xr-mode off --audio-driver Dummy --rendering-method mobile \
	--rendering-driver vulkan --resolution "${SHOT_SIZE:-1280x720}" --quit-after "${SHOT_FRAMES:-400}" -s "$script" -- "$@" 2>&1 \
	| grep -vE '^$|^OpenXR|Godot Engine|^Vulkan'
