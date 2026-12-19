#!/usr/bin/env bash
# Copies Bar Control into the WoW: Forever AddOns folder.
#   tools/install.sh
# The first time, say where the game is: BARCONTROL_WOW_DIR=/path/to/_forever_ tools/install.sh
# It is remembered in ~/.config/barcontrol/wow_dir.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
config_dir=${XDG_CONFIG_HOME:-$HOME/.config}/barcontrol

wow_dir=${BARCONTROL_WOW_DIR:-$(cat "$config_dir/wow_dir" 2>/dev/null || true)}
if [ -z "$wow_dir" ]; then
	echo "Where is the game? Run once with BARCONTROL_WOW_DIR set to your _forever_ folder." >&2
	exit 1
fi
addons="$wow_dir/Interface/AddOns"
if [ ! -d "$addons" ]; then
	echo "No AddOns folder at $addons (set BARCONTROL_WOW_DIR to your _forever_ folder)" >&2
	exit 1
fi
mkdir -p "$config_dir"
printf '%s\n' "$wow_dir" > "$config_dir/wow_dir"

mkdir -p "$addons/BarControl"
rsync -a --delete "$root/BarControl/" "$addons/BarControl/"
echo "Addon copied to $addons/BarControl"
echo "Type /reload in game; restart it if a file was added or the TOC changed."
