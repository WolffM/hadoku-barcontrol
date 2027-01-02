#!/usr/bin/env bash
# Runs every Bar Control test: Lua syntax, then the addon behind a stand-in for
# the game's API.
#   tests/run_tests.sh
# Needs Lua 5.1 (the version the game runs); builds it under ~/.cache on first use.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)

lua_home=${XDG_CACHE_HOME:-$HOME/.cache}/barcontrol/lua-5.1.5
if [ ! -x "$lua_home/src/lua" ]; then
	echo "Building Lua 5.1.5 into $lua_home"
	mkdir -p "$(dirname "$lua_home")"
	archive=$(mktemp)
	curl -fsS -o "$archive" https://www.lua.org/ftp/lua-5.1.5.tar.gz
	echo "2640fc56a795f29d28ef15e13c34a47e223960b0240e8cb0a82d9b0738695333  $archive" | sha256sum -c --quiet
	tar xzf "$archive" -C "$(dirname "$lua_home")"
	rm -f "$archive"
	make -s -C "$lua_home" posix >/dev/null
fi
lua=$lua_home/src/lua
luac=$lua_home/src/luac

echo "== Lua syntax"
"$luac" -p "$root"/BarControl/*.lua "$root"/tests/*.lua
echo "ok"

echo "== Addon behind the stand-in"
"$lua" "$root/tests/test_rules.lua" "$root"
"$lua" "$root/tests/test_settings.lua" "$root"
"$lua" "$root/tests/test_weapons.lua" "$root"
"$lua" "$root/tests/test_cleanup.lua" "$root"
"$lua" "$root/tests/test_presses.lua" "$root"
