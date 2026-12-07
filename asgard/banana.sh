#!/bin/sh
# Banana Native on the AYN Thor (Asgard OS): starts one game, as the APK's GameActivity does, with the environment its launcher gives the host.
#   banana.sh <title ID>
# Next to this script:
#   bin/<title ID>/banana-linux, libnxhost.so     the host built for the title (asgard/build-thor.sh)
#   fonts/standard.ttf, nintendo_ext.ttf          the shared-font stand-ins (asgard/deploy.sh)
#   games/<title ID>/pack/                        the pack (scripts/pack_android.py: the rewritten code and the shader library)
#   games/<title ID>/game.env                     GAME_DIR=<the game folder> (base/, updates/<version>/, as README.md "What you need"), any DM_* line
#   data/                                         saves (data/save/<title ID>), temporary files, logs (data/logs)
#   Lossless.dll                                  optional: your own copy from Lossless Scaling, for frame generation (DM_LSFG_DLL)
# Settings for every game: data/env.txt; for one: games/<title ID>/game.env (KEY=VALUE lines; the last line wins, as env.txt on Android).
D="$(dirname "$(readlink -f "$0")")"
# banana.sh --live <pid>: Asgard's in-game menu changed the running game's options (its Banana Native page). The ones the host takes while the
# game runs go into its control file (DM_CTL, read every 100 ms): the frame rate cap ("fps"), FSR and frame generation ("env", which the replay
# reads again). Each is the game's per-game option, else what the launch had before them (BANANA_BASE_<NAME>: env.txt, game.env), else the
# host's default: the pack's fps_target, no FSR, frame generation off at 2x. The others take effect at the next start.
if [ "$1" = --live ]; then
  pid=${2:?usage: banana.sh --live <pid of banana-linux>}
  envof() { tr '\0' '\n' <"/proc/$pid/environ" | sed -n "s/^$1=//p" | head -n 1; }
  CTL=$(envof DM_CTL); S=$(envof ASGARD_SYSTEM); GM=$(envof ASGARD_GAME); PACK="$(readlink "/proc/$pid/cwd")/pack"
  [ -n "$CTL" ] && [ -n "$GM" ] || { echo "banana: --live: process $pid has no DM_CTL or ASGARD_GAME" >&2; exit 1; }
  now() {
    v=$( [ -f /etc/profile ] && . /etc/profile >/dev/null 2>&1; get_setting "banana_$1" "$S" "$GM" 2>/dev/null )
    case $v in *[!0-9]*) v= ;; esac
    [ -n "$v" ] || v=$(envof "BANANA_BASE_$(echo "$1" | tr a-z A-Z)")
    case $v in *[!0-9]*) v= ;; esac
    echo "$v"
  }
  fps=$(now fps_target); [ -n "$fps" ] || fps=$(awk -F '\t' '$1 == "fps_target" { print $2 + 0; exit }' "$PACK/game.tsv" 2>/dev/null)
  fsr=$(now vk_fsr); lsfg=$(now lsfg); mult=$(now lsfg_mult)
  printf 'fps %s\nenv DM_VK_FSR=%s\nenv DM_LSFG=%s\nenv DM_LSFG_MULT=%s\n' "${fps:-0}" "${fsr:-0}" "${lsfg:-0}" "${mult:-2}" >>"$CTL"
  exit 0
fi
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
# Asgard's per-game options (the entry's X-Asgard-Emulator=banana, PORT-2): each one set in the game's Settings > Emulator options >
# Banana Native is exported as DM_<NAME> ("banana lsfg mult" = DM_LSFG_MULT), over env.txt and game.env; unset ones keep those
# files' values and the host's defaults. The names are the image's catalogue's (es_features.cfg, "banana <name>").
FEATURES=${ASGARD_FEATURES:-/usr/share/asgard/es_features.cfg}
if [ -n "$ASGARD_GAME" ] && [ -f "$FEATURES" ]; then
  # what the launch has without them, for --live when an option goes back to unset
  for name in $(sed -n 's/^ *<feature name="banana \([a-z0-9 ]*\)">$/\1/p' "$FEATURES" | tr ' ' _); do
    K=$(echo "$name" | tr a-z A-Z); eval "export BANANA_BASE_$K=\"\${DM_$K-}\""
  done
  opts=$( [ -f /etc/profile ] && . /etc/profile >/dev/null 2>&1
    sed -n 's/^ *<feature name="banana \([a-z0-9 ]*\)">$/\1/p' "$FEATURES" | while read -r name; do
      key=$(echo "$name" | tr ' ' _)
      value=$(get_setting "banana_$key" "$ASGARD_SYSTEM" "$ASGARD_GAME" 2>/dev/null)
      case $value in ''|*[!0-9A-Za-z._-]*) ;; *) echo "DM_$(echo "$key" | tr a-z A-Z)=$value" ;; esac
    done)
  for kv in $opts; do export "$kv"; echo "banana: $kv (Asgard's per-game option)" >&2; done
fi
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
[ -f "$D/Lossless.dll" ] && d DM_LSFG_DLL "$D/Lossless.dll"   # frame generation: the user's own Lossless Scaling DLL
export HOME="$H" TMPDIR="$H/cache" BANANA_LIVE="$D/banana.sh"   # BANANA_LIVE: what Asgard's in-game menu runs with --live
LOG="$H/logs/$ID-$(date +%Y%m%d-%H%M%S).log"
ls -t "$H/logs/$ID"-*.log 2>/dev/null | tail -n +11 | while read -r f; do rm -f "$f"; done   # the last ten runs
cd "$G" || exit 1
exec "$B/banana-linux" "$G/pack" >"$LOG" 2>&1
