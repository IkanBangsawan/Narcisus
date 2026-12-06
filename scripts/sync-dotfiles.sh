#!/usr/bin/env bash
# ──────────────────────────────────────────────────────────────────────────────
#  sync-dotfiles.sh — snapshot the configs that are live on THIS laptop into
#  the repo, byte for byte (Nerd Font glyphs, GIFs and PNGs survive intact).
#
#    ./scripts/sync-dotfiles.sh            # then: git add -A && git commit
#
#  Copies (symlinks are followed, so a stow-style ~/.config works too):
#    ~/.config/{niri,kitty,fish,nvim,fastfetch,satty}          → dotfiles/
#    ~/.config/narcisus/settings.json (sanitised)              → dotfiles/narcisus/
#    ~/.config/walls  (images <= WALL_MAX_KB, default 1500)    → assets/wallpapers/
#
#  Left out on purpose: fish_variables (holds paths of whoever made it),
#  fish/completions/copilot.fish and fastfetch/spacer.txt (generated),
#  *.bak / *.orig, and any wallpaper larger than WALL_MAX_KB.
#
#  Env: NARCISUS_EXTRA="mako tofi yazi"   more ~/.config folders to snapshot
#       WALL_MAX_KB=1500                  wallpaper size cap (KiB), 0 = skip them
#       WALLS_SRC=~/.config/walls         where the wallpapers come from
# ──────────────────────────────────────────────────────────────────────────────
set -Eeuo pipefail

REPO="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd)"
DEST="$REPO/dotfiles"
CFG="${XDG_CONFIG_HOME:-$HOME/.config}"
WALLS_SRC="${WALLS_SRC:-$CFG/walls}"
WALL_MAX_KB="${WALL_MAX_KB:-1500}"
read -r -a EXTRA <<<"${NARCISUS_EXTRA:-}"
DIRS=(niri kitty fish nvim fastfetch satty "${EXTRA[@]}")

ok()   { printf '  \e[32m✓\e[0m %s\n' "$*"; }
info() { printf '  \e[34m•\e[0m %s\n' "$*"; }
warn() { printf '  \e[33m!\e[0m %s\n' "$*" >&2; }

mkdir -p "$DEST"

for d in "${DIRS[@]}"; do
    src="$CFG/$d"
    if [[ ! -d $src ]]; then
        info "$d: not found in $CFG, skipped"
        continue
    fi
    rm -rf "${DEST:?}/$d"
    cp -aL "$src" "$DEST/$d"
    # generated / machine-bound / junk
    find "$DEST/$d" \( -name '*.bak' -o -name '*.orig' -o -name '*.rej' -o -name '*~' \) -type f -delete
    find "$DEST/$d" -name '.git' -prune -exec rm -rf {} +
    rm -f "$DEST/fish/fish_variables" "$DEST/fish/completions/copilot.fish" "$DEST/fastfetch/spacer.txt"
    ok "$d"
done

# niri: make the include relative so the config works for any user name.
if [[ -f $DEST/niri/config.kdl ]]; then
    sed -i -E 's|^([[:space:]]*)include[[:space:]]+"[^"]*/niri/narcisus\.kdl"|\1include "narcisus.kdl"|' "$DEST/niri/config.kdl"
    ok "niri/config.kdl: narcisus.kdl include made relative"
fi

# Narcisus settings: keep the look, drop hardware-bound bits.
if [[ -f $CFG/narcisus/settings.json ]] && command -v python3 >/dev/null; then
    mkdir -p "$DEST/narcisus"
    python3 - "$CFG/narcisus/settings.json" "$DEST/narcisus/settings.json" <<'PY'
import json, sys
with open(sys.argv[1]) as f:
    s = json.load(f)
s["cameraDevice"] = ""      # camera id differs per machine
s["wallpaperPath"] = ""     # absolute path; install.sh sets it
s["faceUnlock"] = False     # install.sh turns it on only if howdy is set up
with open(sys.argv[2], "w") as f:
    json.dump(s, f, indent=4, sort_keys=True, ensure_ascii=False)
    f.write("\n")
PY
    ok "narcisus/settings.json (sanitised)"
fi

# Default wallpapers: only the small ones, so the repo stays light.
if ((WALL_MAX_KB > 0)) && [[ -d $WALLS_SRC ]]; then
    mkdir -p "$REPO/assets/wallpapers"
    n=0
    while IFS= read -r -d '' img; do
        cp -L "$img" "$REPO/assets/wallpapers/"
        n=$((n + 1))
    done < <(find -L "$WALLS_SRC" -maxdepth 1 -type f \
                \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \) \
                -size "-${WALL_MAX_KB}k" -print0)
    ok "$n wallpapers (<= ${WALL_MAX_KB} KiB) → assets/wallpapers/"
    warn "make sure you may redistribute these images before pushing a public repo"
fi

printf '\nDone. Review with: git -C %q status\n' "$REPO"
