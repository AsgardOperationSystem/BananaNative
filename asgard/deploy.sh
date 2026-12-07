#!/bin/sh
# Copy Banana Native for one game to the AYN Thor: the host (build-thor/<title ID>), banana.sh, the shared-font stand-ins, the pack, the game's
# game.env and a Home entry. The game folder (base/, updates/<version>/) stays where it is on the Thor (game.env names it).
#   asgard/deploy.sh <title ID> <pack folder> <name> <the game folder on the Thor>
#   THOR=root@<the Thor> (required), DEST="/storage/games-external/PC Games/Banana Native"
set -e
HERE="$(cd "$(dirname "$0")/.." && pwd)"
ID=$1; PACK=$2; NAME=$3; GAME_DIR=$4
[ -n "$GAME_DIR" ] || { sed -n '2,5p' "$0"; exit 2; }
THOR=${THOR:?set THOR=root@<the Thor address>}
DEST=${DEST:-/storage/games-external/PC Games/Banana Native}
PY=${PY:-python3}   # needs fontTools
STAGE=$(mktemp -d); trap 'rm -rf "$STAGE"' EXIT
mkdir -p "$STAGE/bin/$ID" "$STAGE/fonts" "$STAGE/games/$ID"
cp "$HERE/build-thor/$ID/banana-linux" "$HERE/build-thor/$ID/libnxhost.so" "$STAGE/bin/$ID/"
cp "$HERE/asgard/banana.sh" "$STAGE/"
# Noto Sans (subset) and its licence, from Peanuts Native's dm/third_party/fonts: this repository has no font of its own
cp "$HERE/asgard/fonts/NotoSans-Regular-subset.ttf" "$STAGE/fonts/standard.ttf"
"$PY" "$HERE/asgard/add_white_square.py" "$STAGE/fonts/standard.ttf" >/dev/null   # U+25A1, the fallback glyph games look up
cp "$HERE/asgard/fonts/OFL.txt" "$STAGE/fonts/"
"$PY" "$HERE/dm/tools/make_ext_font.py" "$STAGE/fonts/nintendo_ext.ttf" "$HERE/asgard/fonts/NotoSans-Regular-subset.ttf" >/dev/null
printf "GAME_DIR='%s'\n" "$GAME_DIR" > "$STAGE/games/$ID/game.env.new"
cat > "$STAGE/$NAME.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=$NAME
Comment=$NAME running natively through Banana Native, from your own game folder.
Exec="$DEST/banana.sh" $ID
X-Asgard-Kill=banana-linux
X-Asgard-Emulator=banana
Terminal=false
Categories=Game;
EOF
ssh "$THOR" "mkdir -p '$DEST/games/$ID/pack' '$DEST/data'"
tar -C "$STAGE" -cf - bin fonts banana.sh "games/$ID/game.env.new" | ssh "$THOR" "cd '$DEST' && tar -xf - && cd 'games/$ID' && { [ -f game.env ] || mv game.env.new game.env; rm -f game.env.new; }"
# the pack replaced whole (the Thor has no rsync)
ssh "$THOR" "rm -rf '$DEST/games/$ID/pack' && mkdir -p '$DEST/games/$ID/pack'"
tar -C "$PACK" -cf - . | ssh "$THOR" "cd '$DEST/games/$ID/pack' && tar -xf -"
scp -q "$STAGE/$NAME.desktop" "$THOR:/storage/.local/share/applications/"
echo "deployed $ID to $THOR:$DEST"
