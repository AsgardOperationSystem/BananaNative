#!/bin/sh
# Pack a game for the Thor on a Linux PC (the build node), where README.md's "With a Mac" packs it: scripts/pack_android.py with
#   - the conda environment of android/environment.yml (Python 3.14, capstone, lz4, spirv-val) at bn-env/:
#       micromamba create -p bn-env -f android/environment.yml
#   - the .NET 10 SDK or runtime (DOTNET_ROOT, default ~/.dotnet: dotnet-install.sh --channel 10.0)
# The translator in dm/gfx/tools/dmsh_xlate_bin is the committed .NET build, whose launcher is a macOS binary. Its DLLs run on Linux under dotnet, so
# build-thor/xlate/ holds links to every file of it and a Linux launcher in that launcher's place, and XLATE points the tools there: the DLLs the
# chain's lock file checks (dmsh_chain.lock) are the committed ones.
#   asgard/pack-linux.sh /path/to/<game folder> [pack_android.py options]    -> <title ID>-work/android-pack next to the game folder
set -e
HERE="$(cd "$(dirname "$0")/.." && pwd)"
ENV=${BN_ENV:-$HERE/bn-env}
export DOTNET_ROOT="${DOTNET_ROOT:-$HOME/.dotnet}"
[ -x "$ENV/bin/python" ] || { echo "pack-linux: no environment at $ENV (micromamba create -p bn-env -f android/environment.yml)" >&2; exit 1; }
[ -x "$DOTNET_ROOT/dotnet" ] || { echo "pack-linux: no .NET at $DOTNET_ROOT (dotnet-install.sh --channel 10.0 --install-dir ~/.dotnet)" >&2; exit 1; }
[ -n "$1" ] || { sed -n '2,9p' "$0"; exit 2; }
SRC="$HERE/dm/gfx/tools/dmsh_xlate_bin"
X="$HERE/build-thor/xlate"
rm -rf "$X"; mkdir -p "$X"
for f in "$SRC"/* "$SRC"/.[!.]*; do [ -e "$f" ] && [ "$(basename "$f")" != dmsh_xlate ] && ln -s "$f" "$X/"; done
cat > "$X/dmsh_xlate" <<EOF
#!/bin/sh
exec "$DOTNET_ROOT/dotnet" "$SRC/dmsh_xlate.dll" "\$@"
EOF
chmod +x "$X/dmsh_xlate"
export XLATE="$X/dmsh_xlate" PATH="$ENV/bin:$DOTNET_ROOT:$PATH"
exec "$ENV/bin/python" "$HERE/scripts/pack_android.py" "$@"
