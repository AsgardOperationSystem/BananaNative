#!/bin/sh
# Banana Native on the AYN Thor (Asgard OS): starts one game, as the APK's GameActivity does, with the environment its launcher gives the host.
#   banana.sh <title ID>
# Next to this script:
#   bin/<title ID>/banana-linux, libnxhost.so     the host built for the title (asgard/build-thor.sh)
#   fonts/standard.ttf, nintendo_ext.ttf          the shared-font stand-ins (asgard/deploy.sh)
#   games/<title ID>/pack/                        the pack (scripts/pack_android.py: the rewritten code and the shader library)
#   games/<title ID>/game.env                     GAME_DIR=<the game folder> (base/, updates/<version>/, as README.md "What you need"), any DM_* line
#   data/                                         saves (data/save/<title ID>), temporary files, logs (data/logs)
# Settings for every game: data/env.txt; for one: games/<title ID>/game.env (KEY=VALUE lines; the last line wins, as env.txt on Android).
D="$(dirname "$(readlink -f "$0")")"
ID=${1:?usage: banana.sh <title ID>}
G="$D/games/$ID"; B="$D/bin/$ID"; H="$D/data"
[ -x "$B/banana-linux" ] || { echo "banana: no host for $ID in $B" >&2; exit 1; }
[ -f "$G/pack/pack.tsv" ] || { echo "banana: no pack for $ID in $G/pack" >&2; exit 1; }
mkdir -p "$H/save/$ID" "$H/temp/$ID" "$H/root" "$H/aoc/$ID" "$H/cache" "$H/logs"
# One open dma-buf per GPU memory pool, and Turnip a file for each mapping: past 1024 files the kernel refuses (EMFILE) and the driver calls the
# device lost (found with Peanuts Native and TotK Native on the Thor)
ulimit -n "$(ulimit -Hn)" 2>/dev/null || ulimit -n 65536 2>/dev/null
d() { eval "[ -n \"\${$1+x}\" ]" || export "$1=$2"; }   # a default the caller's environment overrides
GAME_DIR=
[ -f "$H/env.txt" ] && { set -a; . "$H/env.txt"; set +a; }
[ -f "$G/game.env" ] && { set -a; . "$G/game.env"; set +a; }
[ -d "$GAME_DIR" ] || { echo "banana: GAME_DIR= in $G/game.env is not a folder: '$GAME_DIR'" >&2; exit 1; }
# The RomFS the host mounts, as Pack.romfs(): the folder pack.tsv names, else romfs/, else the newest updates/<version>/romfs, else base/romfs
romfs=$(awk -F '\t' '$1 == "romfs" { print $2; exit }' "$G/pack/pack.tsv")
if [ -n "$romfs" ] && [ -d "$GAME_DIR/$romfs" ]; then romfs="$GAME_DIR/$romfs"
elif [ -d "$GAME_DIR/romfs" ]; then romfs="$GAME_DIR/romfs"
else
  v=$(ls "$GAME_DIR/updates" 2>/dev/null | grep -E '^[0-9]+$' | while read -r u; do [ -d "$GAME_DIR/updates/$u/romfs" ] && echo "$u"; done | sort -n | tail -n 1)
  if [ -n "$v" ]; then romfs="$GAME_DIR/updates/$v/romfs"; else romfs="$GAME_DIR/base/romfs"; fi
fi
[ -d "$romfs" ] || { echo "banana: no RomFS in $GAME_DIR" >&2; exit 1; }
d DM_ROMFS "$romfs"
d DM_SAVE "$H/save/$ID"
d DM_TEMP "$H/temp/$ID"
d DM_ROOT "$H/root"
d DM_AOC_DIR "$H/aoc/$ID"
d DM_FONT_DIR "$D/fonts"
d DM_CTL "$H/ctl.txt"
d DM_VK_PSO_ASYNC 2
d DM_OPMODE 0   # handheld (the host reads a number: 1 docked)
export HOME="$H" TMPDIR="$H/cache"
LOG="$H/logs/$ID-$(date +%Y%m%d-%H%M%S).log"
ls -t "$H/logs/$ID"-*.log 2>/dev/null | tail -n +11 | while read -r f; do rm -f "$f"; done   # the last ten runs
cd "$G" || exit 1
exec "$B/banana-linux" "$G/pack" >"$LOG" 2>&1
