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

# Asgard's per-game options (X-Asgard-Emulator=banana): a stub get_setting and a catalogue with the "banana <name>" features. A set one becomes
# DM_<NAME> over game.env, an unset one keeps game.env's value, one with shell characters is refused, a point stays (FSR sharpness 0.25).
mkdir -p "$T/g/base/romfs" "$T/stub"
printf "GAME_DIR='%s'\nDM_RUMBLE=0\nDM_LSFG_MULT=3\n" "$T/g" > "$T/games/$ID/game.env"
cat > "$T/features.cfg" <<'EOF2'
  <emulator name="banana">
    <features>
      <feature name="banana fps target">
      <feature name="banana vk fsr">
      <feature name="banana vk fsr sharp">
      <feature name="banana lsfg">
      <feature name="banana lsfg mult">
      <feature name="banana rumble">
    </features>
  </emulator>
EOF2
cat > "$T/stub/get_setting" <<'EOF2'
#!/bin/sh
[ -z "$STUB_EMPTY" ] && [ "$2" = steam ] && [ "$3" = "Banana Game.desktop" ] || exit 0
case $1 in banana_fps_target) echo 30 ;; banana_vk_fsr_sharp) echo 0.25 ;; banana_lsfg) echo 1 ;; banana_vk_fsr) echo '1;touch /tmp/x' ;; esac
EOF2
chmod +x "$T/stub/get_setting"
sleep 1   # a new log name
out=$(run PATH="$T/stub:$PATH" ASGARD_FEATURES="$T/features.cfg" ASGARD_SYSTEM=steam "ASGARD_GAME=Banana Game.desktop")
for want in DM_FPS_TARGET=30 DM_VK_FSR_SHARP=0.25 DM_LSFG=1 DM_RUMBLE=0 DM_LSFG_MULT=3; do
  echo "$out" | grep -qx "$want" || fail "options: $want missing"
done
echo "$out" | grep -q '^DM_VK_FSR=' && fail "a value with shell characters must be refused"
printf '#!/bin/sh\nenv | sort\n' > "$T/bin/$ID/banana-linux" # the whole environment from here: BANANA_* too
sleep 1
out=$(run PATH="$T/stub:$PATH" ASGARD_FEATURES="$T/features.cfg" ASGARD_SYSTEM=steam "ASGARD_GAME=Banana Game.desktop")
echo "$out" | grep -qx 'BANANA_BASE_LSFG_MULT=3' || fail "the launch's own value (game.env) is kept for --live"
echo "$out" | grep -qx "BANANA_LIVE=$T/banana.sh" || fail "BANANA_LIVE"
echo "$out" | grep -q '^DM_LSFG_DLL=' && fail "no Lossless.dll: no DM_LSFG_DLL"
: > "$T/Lossless.dll"; sleep 1
out=$(run)
echo "$out" | grep -qx "DM_LSFG_DLL=$T/Lossless.dll" || fail "Lossless.dll next to banana.sh"

# --live <pid>: the running game's options into its control file, from its own environment (a stand-in process in the game's folder)
printf 'name\tx\nfps_target\t60\n' > "$T/games/$ID/pack/game.tsv"
(cd "$T/games/$ID" && exec env DM_CTL="$T/ctl.txt" ASGARD_SYSTEM=steam "ASGARD_GAME=Banana Game.desktop" BANANA_BASE_LSFG_MULT=3 sleep 30) &
pid=$!
live() { : > "$T/ctl.txt"; env PATH="$T/stub:$PATH" "$@" sh "$T/banana.sh" --live $pid; cat "$T/ctl.txt"; }
out=$(live)
[ "$out" = "$(printf 'fps 30\nenv DM_VK_FSR=0\nenv DM_LSFG=1\nenv DM_LSFG_MULT=3')" ] || { kill $pid; fail "live with options set: $out"; }
out=$(live STUB_EMPTY=1)
[ "$out" = "$(printf 'fps 60\nenv DM_VK_FSR=0\nenv DM_LSFG=0\nenv DM_LSFG_MULT=3')" ] || { kill $pid; fail "live with none set: $out"; }
kill $pid
sh "$T/banana.sh" --live 999999999 2>/dev/null && fail "--live of no process must fail"
echo ok
