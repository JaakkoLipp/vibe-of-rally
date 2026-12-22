#!/bin/sh
# Downloads Godot (and, with "templates", the export templates) into ~/godot and links it as `godot`.
# Checksums come from SHA512-SUMS.txt of the 4.8-stable release. Change all three lines for a new version.
set -e
VERSION=4.8
EDITOR_SHA=3b56f9fe8f0ea24c9af9ed820d6f7897664aef4aa0fba5fa8cfc2ed6022782bba1a7a1ca69b940e680b0e942b3e154c651db1609c9eb9c96f31f2fad8352193b
TEMPLATES_SHA=1a9f118018565249d83751c9278940b08c1c00bf5c02951a55741a122cefed497fe7178832ec3818b3887f7adab03b0e4f07b0526080325292d2a08679f7e307

base="https://github.com/godotengine/godot/releases/download/$VERSION-stable"
dir="$HOME/godot"
editor="Godot_v$VERSION-stable_linux.x86_64"
mkdir -p "$dir"

fetch() { # name checksum
	curl -fsSL --retry 4 --retry-all-errors -o "$dir/$1" "$base/$1"
	echo "$2  $dir/$1" | sha512sum -c -
}

if [ ! -x "$dir/$editor" ]; then
	fetch "$editor.zip" "$EDITOR_SHA"
	unzip -q -o "$dir/$editor.zip" -d "$dir"
	rm "$dir/$editor.zip"
fi
sudo ln -sf "$dir/$editor" /usr/local/bin/godot

if [ "$1" = templates ]; then
	if [ ! -f "$dir/templates/version.txt" ]; then
		pack="Godot_v$VERSION-stable_export_templates.tpz"
		fetch "$pack" "$TEMPLATES_SHA"
		# version.txt last: it marks a complete unpack.
		unzip -q -o "$dir/$pack" templates/linux_release.arm64 templates/linux_debug.arm64 templates/linux_release.x86_64 -d "$dir"
		unzip -q -o "$dir/$pack" templates/version.txt -d "$dir"
		rm "$dir/$pack"
	fi
	mkdir -p "$HOME/.local/share/godot/export_templates"
	ln -sfn "$dir/templates" "$HOME/.local/share/godot/export_templates/$VERSION.stable"
fi
godot --version
