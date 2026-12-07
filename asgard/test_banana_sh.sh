#!/bin/sh
# Host test of asgard/banana.sh: the RomFS it hands the host (pack.tsv's, else romfs/, else the newest updates/<v>/romfs, else base/romfs), the
# paths under data/, and that a caller's DM_* wins. A stand-in banana-linux prints its environment.
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
ID=040074A01BF12000
mkdir -p "$T/bin/$ID" "$T/games/$ID/pack" "$T/g/base/romfs" "$T/g/updates/65536/romfs" "$T/g/updates/458752/romfs" "$T/g/updates/9/exefs"
cp "$HERE/banana.sh" "$T/"
printf '#!/bin/sh\nenv | grep -E "^(DM_|HOME=)" | sort\necho "pack=$1"\n' > "$T/bin/$ID/banana-linux"; chmod +x "$T/bin/$ID/banana-linux"
printf "GAME_DIR='%s'\n" "$T/g" > "$T/games/$ID/game.env"
run() { env -i PATH="$PATH" "$@" sh "$T/banana.sh" $ID; cat "$(ls -t "$T"/data/logs/*.log | head -1)"; }
fail() { echo "FAIL: $*"; exit 1; }

printf 'title_id\t%s\n' $ID > "$T/games/$ID/pack/pack.tsv"
out=$(run)
echo "$out" | grep -qx "DM_ROMFS=$T/g/updates/458752/romfs" || fail "newest update's RomFS: $out"   # 458752 > 65536 (numeric, not text)
echo "$out" | grep -qx "DM_SAVE=$T/data/save/$ID" || fail "save: $out"
echo "$out" | grep -qx "pack=$T/games/$ID/pack" || fail "pack: $out"
printf 'romfs\tbase/romfs\n' >> "$T/games/$ID/pack/pack.tsv"
echo "$(run)" | grep -qx "DM_ROMFS=$T/g/base/romfs" || fail "pack.tsv's romfs"
out=$(run DM_OPMODE=1)
echo "$out" | grep -qx "DM_OPMODE=1" || fail "the caller's DM_OPMODE: $out"
rm -rf "$T/g/base" "$T/g/updates"
env -i PATH="$PATH" sh "$T/banana.sh" $ID 2>"$T/err" && fail "no RomFS started anyway"
grep -q "no RomFS" "$T/err" || fail "no RomFS message: $(cat "$T/err")"
echo ok
