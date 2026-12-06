#!/usr/bin/env bash
# ──────────────────────────────────────────────────────────────────────────────
#  Narcisus installer — Arch Linux + niri + Quickshell
#
#    git clone https://github.com/IkanBangsawan/Narcisus.git ~/Narcisus
#    cd ~/Narcisus && ./install.sh
#
#  Two modes (menu, or --fresh / --update):
#
#   1) Fresh Install   new machine, or "make it look exactly like the author's"
#        git pull → backup → wipe old configs + caches → packages → dotfiles →
#        services → default wallpaper + palette → start. The backup is deleted
#        when everything succeeds (kept on an error, or with --keep-backup).
#   2) Update          sync the repo and replace the old configs
#        git pull → short backup in /tmp/narcisus-last-update → delete the old
#        config folders → copy dotfiles/ again → reload niri, restart Quickshell
#
#  Dotfiles shipped in dotfiles/: niri, kitty, fish, nvim, fastfetch, satty
#  (a folder that is not in the repo is never touched).
#  The wallpaper is drawn by Quickshell; colours come from ImageMagick.
#
#  Options:
#        --fresh        Fresh Install (skip the menu)
#        --update       Update (skip the menu)
#    -y, --yes          accept the default answer of every question
#    -n, --dry-run      show what would happen, change nothing
#        --no-packages  skip package installation
#        --face         also install howdy + set up face unlock (Fresh)
#        --no-face      never ask about face unlock
#        --no-pull      do not run git pull (Fresh and Update both pull first)
#        --keep-backup  Fresh: keep the backup folder instead of deleting it
#    -h, --help         this text
#
#  Env: HOWDY_PKG (default howdy-git), NARCISUS_DIR (default ~/Narcisus),
#       NARCISUS_WALLPAPERS (default ~/Pictures/Wallpapers)
# ──────────────────────────────────────────────────────────────────────────────
set -Eeuo pipefail

ORIG_ARGS=("$@")

# ── paths ─────────────────────────────────────────────────────────────────────
REPO_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
TARGET_DIR="${NARCISUS_DIR:-$HOME/Narcisus}"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"
STATE_DIR="$CONFIG_HOME/narcisus"
NIRI_DIR="$CONFIG_HOME/niri"
PW_DIR="$CONFIG_HOME/pipewire/pipewire.conf.d"
HYPR_DIR="$CONFIG_HOME/hypr"
PAM_FILE="/etc/pam.d/narcisus-face"
DOTFILES_DIR="$REPO_DIR/dotfiles"
WALL_SRC="$REPO_DIR/assets/wallpapers"
WALL_DST="${NARCISUS_WALLPAPERS:-$HOME/Pictures/Wallpapers}"
UPDATE_TMP="/tmp/narcisus-last-update"
TS="$(date +%Y%m%d_%H%M%S)"
BACKUP_DIR="$CONFIG_HOME/narcisus-backup-$TS"
HOWDY_PKG="${HOWDY_PKG:-howdy-git}"

# Folders under ~/.config that dotfiles/ replaces.
DOT_DIRS=(niri kitty fish nvim fastfetch satty)

# ── packages ──────────────────────────────────────────────────────────────────
# Core Wayland + shell.
PKGS_CORE=(
    niri quickshell
    xorg-xwayland xwayland-satellite
    xdg-desktop-portal-gnome xdg-desktop-portal-gtk polkit-gnome
    ly mako
    git python imagemagick curl xdg-utils
)
# Audio, power, camera, media keys.
PKGS_MEDIA=(
    pipewire wireplumber pipewire-pulse
    power-profiles-daemon
    qt6-multimedia qt6-multimedia-ffmpeg v4l-utils
    playerctl brightnessctl
)
# Screenshot and utilities.
PKGS_UTIL=(grim slurp satty wl-clipboard sound-theme-freedesktop libnotify)
# Terminal, shell, editor, fonts (+ what the fish/kitty configs call).
PKGS_TERM=(
    kitty fish neovim fastfetch
    ttf-jetbrains-mono-nerd ttf-firacode-nerd ttf-material-symbols-variable-git
    zoxide eza trash-cli yazi
)
# Neovim: LSP servers (clangd, pyright, lua_ls) + treesitter builds.
PKGS_NVIM=(clang gcc pyright lua-language-server tree-sitter-cli ripgrep unzip)
# Dashboard tiles, idle, OSD, clipboard.
PKGS_RECOMMENDED=(networkmanager bluez-utils upower hypridle hyprsunset swayosd cliphist)
# Optional: default binds and gen.nvim.
PKGS_EXTRA=(tofi hyprlock firefox ollama)
# Optional: AR camera effects (python-mediapipe is AUR-only and can lag behind Python).
PKGS_CAMERA=(python-opencv python-numpy python-mediapipe)

# ── options ───────────────────────────────────────────────────────────────────
MODE=""
ASSUME_YES=0
DRY_RUN=0
SKIP_PKGS=0
NO_PULL=0
KEEP_BACKUP=0
FACE=ask

usage() { sed -n '2,35p' "$0" | sed 's/^# \{0,1\}//'; }

while (($#)); do
    case "$1" in
        --fresh) MODE=fresh ;;
        --update) MODE=update ;;
        -y|--yes) ASSUME_YES=1 ;;
        -n|--dry-run) DRY_RUN=1 ;;
        --no-packages) SKIP_PKGS=1 ;;
        --no-pull) NO_PULL=1 ;;
        --keep-backup) KEEP_BACKUP=1 ;;
        --face) FACE=yes ;;
        --no-face) FACE=no ;;
        -h|--help) usage; exit 0 ;;
        *) echo "Unknown option: $1 (see --help)" >&2; exit 2 ;;
    esac
    shift
done

# ── output helpers ────────────────────────────────────────────────────────────
if [[ -t 1 ]]; then
    C_R=$'\e[0m' C_B=$'\e[1m' C_DIM=$'\e[2m'
    C_RED=$'\e[31m' C_GRN=$'\e[32m' C_YEL=$'\e[33m' C_BLU=$'\e[34m' C_CYN=$'\e[36m' C_MAG=$'\e[35m'
else
    C_R='' C_B='' C_DIM='' C_RED='' C_GRN='' C_YEL='' C_BLU='' C_CYN='' C_MAG=''
fi

STEP=0
step() { STEP=$((STEP + 1)); printf '\n%s%s[%d]%s %s%s%s\n' "$C_B" "$C_MAG" "$STEP" "$C_R" "$C_B" "$*" "$C_R"; }
info() { printf '  %s•%s %s\n' "$C_BLU" "$C_R" "$*"; }
ok()   { printf '  %s✓%s %s\n' "$C_GRN" "$C_R" "$*"; }
warn() { printf '  %s!%s %s\n' "$C_YEL" "$C_R" "$*" >&2; }
die()  { printf '\n%s✗ %s%s\n' "$C_RED" "$*" "$C_R" >&2; exit 1; }

SUMMARY=()
note() { SUMMARY+=("$*"); }

on_err() {
    local code=$? line=$1
    printf '\n%s✗ Installer stopped (line %s, exit %s).%s\n' "$C_RED" "$line" "$code" "$C_R" >&2
    if [[ -d $BACKUP_DIR ]]; then
        printf '  Your previous configs are safe in: %s\n' "$BACKUP_DIR" >&2
        printf '  See %s/RESTORE.txt to roll back.\n' "$BACKUP_DIR" >&2
    fi
    if [[ $MODE == update && -d $UPDATE_TMP ]]; then
        printf '  Your previous configs are in: %s\n' "$UPDATE_TMP" >&2
    fi
    exit "$code"
}
trap 'on_err $LINENO' ERR

have_tty() { { : </dev/tty; } 2>/dev/null; }

# ask "question" y|n  → 0 = yes, 1 = no
ask() {
    local q="$1" def="${2:-n}" hint reply
    [[ $def == y ]] && hint="[Y/n]" || hint="[y/N]"
    if ((ASSUME_YES)) || ! have_tty; then
        printf '  %s?%s %s %s %s→ %s%s\n' "$C_CYN" "$C_R" "$q" "$hint" "$C_DIM" "$def" "$C_R"
        [[ $def == y ]]
        return
    fi
    while true; do
        printf '  %s?%s %s %s ' "$C_CYN" "$C_R" "$q" "$hint"
        IFS= read -r reply </dev/tty || reply=""
        reply="${reply:-$def}"
        case "${reply,,}" in
            y|yes|ya|iya) return 0 ;;
            n|no|t|tidak|gak) return 1 ;;
        esac
    done
}

# run CMD… — executes, or only prints in --dry-run
run() {
    if ((DRY_RUN)); then
        printf '  %s[dry-run]%s' "$C_DIM" "$C_R"
        printf ' %q' "$@"
        printf '\n'
    else
        "$@"
    fi
}

# ── backup (Fresh) ────────────────────────────────────────────────────────────
declare -A BACKED=()

backup() {
    local src="$1" rel dest
    [[ -e $src || -L $src ]] || return 0
    [[ -n ${BACKED[$src]:-} ]] && return 0
    BACKED[$src]=1

    if [[ $src == "$HOME"/* ]]; then
        rel="${src#"$HOME"/}"
    else
        rel="_system${src}"
    fi
    dest="$BACKUP_DIR/$rel"

    if ((DRY_RUN)); then
        info "[dry-run] backup $src → $dest"
        return 0
    fi
    mkdir -p "$(dirname "$dest")"
    # -H: if ~/.config/<x> is a symlink (stow-style), save what it points to.
    if [[ -r $src ]]; then
        cp -aH "$src" "$dest"
    else
        sudo cp -aH "$src" "$dest"
        sudo chown -R "$(id -u):$(id -g)" "$dest"
    fi
    printf '%s\t%s\n' "$src" "$dest" >>"$BACKUP_DIR/MANIFEST.tsv"
    ok "backed up ${src/#$HOME/\~}"
}

write_restore_notes() {
    ((DRY_RUN)) && return 0
    [[ -f $BACKUP_DIR/MANIFEST.tsv ]] || return 0
    {
        echo "Narcisus backup made on $TS"
        echo
        echo "Each line: original path <TAB> backup copy."
        echo "To restore one item (example for niri):"
        echo "  rm -rf ~/.config/niri && cp -a \"$BACKUP_DIR/.config/niri\" ~/.config/niri"
        echo "System files (_system/...) need sudo, e.g.:"
        echo "  sudo cp -a \"$BACKUP_DIR/_system/etc/pam.d/narcisus-face\" /etc/pam.d/"
        echo
        cat "$BACKUP_DIR/MANIFEST.tsv"
    } >"$BACKUP_DIR/RESTORE.txt"
}

# ── banner + mode ─────────────────────────────────────────────────────────────
printf '%s%s' "$C_B" "$C_MAG"
cat <<'EOF'

   _  __                 _
  / |/ /__ _______ ___  (_)__ __ _____
 /    / _ `/ __/ __/ _ \/ (_-</ // (_-<
/_/|_/\_,_/_/  \__/_//_/_/___/\_,_/___/   niri · quickshell · arch

EOF
printf '%s' "$C_R"
((DRY_RUN)) && warn "dry-run: nothing will be changed"

choose_mode() {
    [[ -n $MODE ]] && return 0
    if ((ASSUME_YES)) || ! have_tty; then
        if [[ -f $STATE_DIR/settings.json ]]; then MODE=update; else MODE=fresh; fi
        info "no mode given: using ${C_B}$MODE${C_R}"
        return 0
    fi
    printf '  %sWhat do you want to do?%s\n\n' "$C_B" "$C_R"
    printf '    %s1)%s Fresh Install              %sbackup · packages · dotfiles · services · wallpaper%s\n' "$C_GRN" "$C_R" "$C_DIM" "$C_R"
    printf '    %s2)%s Update (Replace Old Config)  %sgit pull · wipe old configs · copy the new ones · reload%s\n\n' "$C_GRN" "$C_R" "$C_DIM" "$C_R"
    local reply
    while true; do
        printf '  %s?%s Choose 1 or 2: ' "$C_CYN" "$C_R"
        IFS= read -r reply </dev/tty || reply=""
        case "$reply" in
            1|fresh|f) MODE=fresh; return 0 ;;
            2|update|u) MODE=update; return 0 ;;
        esac
    done
}

# ── preflight ─────────────────────────────────────────────────────────────────
step "Checking the system"
((EUID != 0)) || die "Do not run this as root. Run it as your user; it asks for sudo when needed."
command -v pacman >/dev/null || die "pacman not found: this installer is for Arch Linux (and Arch-based distros)."
[[ -f $REPO_DIR/shell.qml ]] || die "shell.qml not found next to install.sh ($REPO_DIR). Run it from the Narcisus repo."
command -v sudo >/dev/null || die "sudo is required."
ok "Arch Linux, user $(id -un), repo at ${REPO_DIR/#$HOME/\~}"
[[ -n ${NIRI_SOCKET:-} ]] && ok "running inside niri" || info "not inside a niri session (reload/restart will be skipped)"
if [[ ! -f $DOTFILES_DIR/niri/config.kdl ]]; then
    warn "dotfiles/ is empty. On the laptop you copy from, run: ./scripts/sync-dotfiles.sh"
    warn "(then commit dotfiles/ and assets/). Falling back to niri/config.example.kdl."
fi
choose_mode
ok "mode: ${C_B}${MODE}${C_R}"

# ── repo location ─────────────────────────────────────────────────────────────
ensure_repo_location() {
    step "Repository location"
    if [[ "$(readlink -f "$TARGET_DIR" 2>/dev/null || true)" == "$REPO_DIR" ]]; then
        ok "${TARGET_DIR/#$HOME/\~} → $REPO_DIR"
    elif [[ ! -e $TARGET_DIR && ! -L $TARGET_DIR ]]; then
        run ln -s "$REPO_DIR" "$TARGET_DIR"
        ok "linked ${TARGET_DIR/#$HOME/\~} → $REPO_DIR (every bind uses ~/Narcisus)"
        note "Linked ~/Narcisus → $REPO_DIR"
    else
        warn "${TARGET_DIR/#$HOME/\~} already exists and is not this repo."
        if ask "Move it into the backup folder and link this repo there instead?" y; then
            run mkdir -p "$BACKUP_DIR"
            run mv "$TARGET_DIR" "$BACKUP_DIR/Narcisus.previous"
            run ln -s "$REPO_DIR" "$TARGET_DIR"
            ok "old folder moved to ${BACKUP_DIR/#$HOME/\~}/Narcisus.previous"
        else
            die "Binds and scripts expect the shell at ~/Narcisus. Clone it there, or move the old folder away."
        fi
    fi
}

# ── packages ──────────────────────────────────────────────────────────────────
AUR=""
detect_aur() {
    if command -v paru >/dev/null; then AUR=paru
    elif command -v yay >/dev/null; then AUR=yay
    fi
}

bootstrap_paru() {
    run sudo pacman -S --needed base-devel git
    local tmp
    tmp="$(mktemp -d)"
    run git clone --depth 1 https://aur.archlinux.org/paru-bin.git "$tmp/paru-bin"
    if ((DRY_RUN)); then
        info "[dry-run] (cd $tmp/paru-bin && makepkg -si)"
    else
        (cd "$tmp/paru-bin" && makepkg -si)
    fi
    rm -rf "$tmp"
    detect_aur
}

# Prints the packages from "$@" that are not installed (provides are honoured).
missing_of() {
    local out p
    out="$(pacman -T "$@" 2>/dev/null || true)"
    for p in $out; do
        case "$p" in
            quickshell) command -v qs >/dev/null && continue ;;
            howdy|howdy-git) command -v howdy >/dev/null && continue ;;
        esac
        printf '%s\n' "$p"
    done
}

install_pkgs() {
    local -a want=("$@") todo failed=()
    mapfile -t todo < <(missing_of "${want[@]}")
    if ((${#todo[@]} == 0)); then
        ok "already installed"
        return 0
    fi
    info "to install: ${todo[*]}"

    if [[ -z $AUR ]]; then
        # No AUR helper: install what the official repos have, report the rest.
        local -a repo=() aur=() p
        for p in "${todo[@]}"; do
            if pacman -Si "$p" &>/dev/null; then repo+=("$p"); else aur+=("$p"); fi
        done
        if ((${#repo[@]})); then run sudo pacman -S --needed "${repo[@]}" || true; fi
        if ((${#aur[@]})); then
            warn "AUR packages skipped (no paru/yay): ${aur[*]}"
            note "Install later from AUR: ${aur[*]}"
        fi
        return 0
    fi

    local -a flags=(-S --needed)
    ((ASSUME_YES)) && flags+=(--noconfirm)
    if ! run "$AUR" "${flags[@]}" "${todo[@]}"; then
        warn "batch install failed, retrying one by one…"
        local p
        for p in "${todo[@]}"; do
            run "$AUR" "${flags[@]}" "$p" || failed+=("$p")
        done
    fi
    if ((${#failed[@]})); then
        warn "could not install: ${failed[*]}"
        note "Failed packages (install by hand): ${failed[*]}"
    else
        ok "done"
    fi
}

install_packages() {
    step "Packages"
    if ((SKIP_PKGS)); then
        info "skipped (--no-packages)"
        return 0
    fi
    detect_aur
    if [[ -n $AUR ]]; then
        ok "AUR helper: $AUR"
    else
        warn "no AUR helper (paru or yay) found; some packages (fonts, howdy-git, ...) may come from the AUR"
        if ask "Install paru (paru-bin from the AUR) now?" y; then
            bootstrap_paru
            if [[ -n $AUR ]]; then ok "paru installed"; else warn "paru could not be installed; AUR packages will be skipped"; fi
        fi
    fi

    local -a all=("${PKGS_CORE[@]}" "${PKGS_MEDIA[@]}" "${PKGS_UTIL[@]}" "${PKGS_TERM[@]}" "${PKGS_NVIM[@]}" "${PKGS_RECOMMENDED[@]}")
    info "${C_B}required${C_R} (${#all[@]}): ${all[*]}"
    if ask "Install all of them?" y; then install_pkgs "${all[@]}"; fi

    if [[ $MODE == fresh ]]; then
        info "${C_B}extras${C_R}: ${PKGS_EXTRA[*]}"
        if ask "Install the extras (tofi, hyprlock, firefox, ollama for gen.nvim)?" y; then install_pkgs "${PKGS_EXTRA[@]}"; fi

        info "${C_B}camera AR effects${C_R}: ${PKGS_CAMERA[*]}"
        if ask "Install the optional AR camera effect packages (big download)?" y; then
            install_pkgs "${PKGS_CAMERA[@]}"
            note "AR effects: if cam_fx.py reports missing models, see the README (Camera section)"
        fi

        if [[ $FACE == yes ]]; then install_pkgs "$HOWDY_PKG"; fi
    fi

    # kitty/fish config calls `exa`; Arch ships `eza` now. Same flags, so alias it.
    if ! command -v exa >/dev/null && command -v eza >/dev/null; then
        run mkdir -p "$HOME/.local/bin"
        run ln -sfn "$(command -v eza)" "$HOME/.local/bin/exa"
        ok "~/.local/bin/exa → eza (the fish aliases use exa)"
    fi

    if command -v fc-cache >/dev/null; then
        run fc-cache -f >/dev/null 2>&1 || true
        ok "font cache refreshed"
    fi
}

# ── system services (Fresh) ───────────────────────────────────────────────────
enable_services() {
    step "System services"
    if pacman -Qq ly &>/dev/null || ((DRY_RUN)); then
        run sudo systemctl disable getty@tty2.service || true
        run sudo systemctl enable ly@tty2.service
        ok "ly@tty2.service enabled (getty@tty2 disabled); takes effect on the next boot"
        note "Login screen: ly on tty2 (Ctrl+Alt+F2). tty1 is untouched."
    else
        warn "ly is not installed: login manager left alone"
    fi

    if pacman -Qq power-profiles-daemon &>/dev/null || ((DRY_RUN)); then
        run sudo systemctl enable --now power-profiles-daemon
        ok "power-profiles-daemon enabled"
    fi
}

# ── dotfiles ──────────────────────────────────────────────────────────────────
# deploy_dir NAME: replace ~/.config/NAME with dotfiles/NAME (old one is already
# backed up by the caller). A machine-specific monitor.kdl always survives.
deploy_dir() {
    local name="$1" src="$DOTFILES_DIR/$1" dst="$CONFIG_HOME/$1" keep=""
    if [[ ! -d $src ]]; then
        info "dotfiles/$name is not in the repo: ~/.config/$name left as is"
        return 0
    fi
    if [[ $name == niri && -f $dst/monitor.kdl ]]; then
        keep="$(mktemp)"
        cp -L "$dst/monitor.kdl" "$keep"
    fi

    run rm -rf "$dst"
    run mkdir -p "$dst"
    run cp -a "$src/." "$dst/"

    if [[ -n $keep ]]; then
        run cp "$keep" "$dst/monitor.kdl"
        rm -f "$keep"
        info "niri: kept your own monitor.kdl"
    fi
    ok "~/.config/$name ← dotfiles/$name"
}

deploy_dotfiles() {
    local d
    for d in "${DOT_DIRS[@]}"; do
        deploy_dir "$d"
    done

    # niri: the binds file stays in the repo and is linked.
    run mkdir -p "$NIRI_DIR"
    if [[ ! -f $NIRI_DIR/config.kdl ]]; then
        run cp "$REPO_DIR/niri/config.example.kdl" "$NIRI_DIR/config.kdl"
        warn "no dotfiles/niri: installed niri/config.example.kdl; add your monitor and keyboard layout"
        note "niri config from niri/config.example.kdl"
    fi
    clean_niri_wallpaper_daemon
    run ln -sfn "$TARGET_DIR/niri/narcisus.kdl" "$NIRI_DIR/narcisus.kdl"
    ok "~/.config/niri/narcisus.kdl → ~/Narcisus/niri/narcisus.kdl"
    if [[ ! -f $NIRI_DIR/monitor.kdl ]] && grep -q 'include "monitor.kdl"' "$NIRI_DIR/config.kdl" 2>/dev/null; then
        run touch "$NIRI_DIR/monitor.kdl"
    fi

    if command -v niri >/dev/null && ((DRY_RUN == 0)); then
        if niri validate -c "$NIRI_DIR/config.kdl" >/dev/null 2>&1; then
            ok "niri validate: config OK"
        else
            warn "niri validate reported an error:"
            niri validate -c "$NIRI_DIR/config.kdl" 2>&1 | sed 's/^/      /' >&2 || true
            note "niri config needs attention (niri validate failed)"
        fi
    fi
}

# Drops leftovers of the old wallpaper daemons from a config that was kept.
clean_niri_wallpaper_daemon() {
    local cfg="$NIRI_DIR/config.kdl"
    [[ -f $cfg ]] || return 0
    if ((DRY_RUN)); then
        info "[dry-run] remove awww/swww/swaybg autostart lines from $cfg"
        return 0
    fi
    command -v python3 >/dev/null || return 0
    python3 - "$cfg" <<'PY' || warn "could not clean $cfg"
import re, sys
p = sys.argv[1]
with open(p) as f:
    old = f.read()
new = re.sub(r'(?m)^(?://[^\n]*\n)?layer-rule\s*\{\s*match namespace="(?:awww|swww)-daemon"\s*place-within-backdrop true\s*\}\n\n?', '', old)
new = re.sub(r'(?m)^[ \t]*spawn(?:-sh)?-at-startup[^\n]*(?:awww|swww|swaybg|wallpaper\.sh)[^\n]*\n', '', new)
if new != old:
    with open(p, "w") as f:
        f.write(new)
    print("  removed old wallpaper daemon lines from " + p)
PY
}

# ── folders, scripts, settings ────────────────────────────────────────────────
prepare_state() {
    step "Folders, scripts and defaults"
    local d
    for d in "$STATE_DIR" "$STATE_DIR/gifs" "$STATE_DIR/greeting" \
             "$HOME/Pictures/Camera" "$HOME/Pictures/Screenshots" "$WALL_DST" "$PW_DIR" \
             "${XDG_DATA_HOME:-$HOME/.local/share}/narcisus/camfx/models"; do
        run mkdir -p "$d"
    done
    ok "folders ready"

    # chmod must not show up as a "local change" that blocks git pull later.
    if [[ -d $REPO_DIR/.git ]]; then run git -C "$REPO_DIR" config core.fileMode false || true; fi
    run chmod +x "$REPO_DIR"/install.sh "$REPO_DIR"/scripts/*.sh "$REPO_DIR"/scripts/*.py
    ok "scripts are executable"

    local seed="$DOTFILES_DIR/narcisus/settings.json"
    [[ -f $seed ]] || seed="$REPO_DIR/config/settings.example.json"
    if [[ -f $STATE_DIR/settings.json ]]; then
        if [[ $MODE == fresh && -f $DOTFILES_DIR/narcisus/settings.json ]] \
           && ask "Replace your Narcisus settings.json with the repo's (same look as the author)?" y; then
            run cp "$DOTFILES_DIR/narcisus/settings.json" "$STATE_DIR/settings.json"
            ok "settings.json replaced (old one is in the backup)"
        else
            ok "settings.json exists, kept as is"
        fi
    else
        run cp "$seed" "$STATE_DIR/settings.json"
        ok "settings.json installed (change it in Settings, Mod+S)"
    fi

    if command -v python3 >/dev/null && { command -v magick >/dev/null || command -v convert >/dev/null; }; then
        if ((DRY_RUN)); then
            info "[dry-run] python3 scripts/greeting.py draw"
        elif python3 "$REPO_DIR/scripts/greeting.py" draw; then
            ok "greeting scenes drawn"
        else
            warn "greeting scenes could not be drawn (the dashboard still works)"
        fi
    else
        info "greeting scenes skipped (needs python3 + imagemagick)"
    fi
}

# ── wallpapers + palette ──────────────────────────────────────────────────────
setup_wallpapers() {
    step "Wallpapers"
    run mkdir -p "$WALL_DST"
    local img base n=0
    if compgen -G "$WALL_SRC/*" >/dev/null; then
        for img in "$WALL_SRC"/*; do
            [[ -f $img ]] || continue
            base="${img##*/}"
            if [[ ! -e $WALL_DST/$base ]]; then
                run cp "$img" "$WALL_DST/$base"
                n=$((n + 1))
            fi
        done
        ok "$n wallpapers → ${WALL_DST/#$HOME/\~}"
    else
        info "assets/wallpapers is empty (run scripts/sync-dotfiles.sh to fill it); put your own in ${WALL_DST/#$HOME/\~}"
    fi

    # the shell's wallpaper picker reads ~/.config/walls
    if [[ ! -e $CONFIG_HOME/walls && ! -L $CONFIG_HOME/walls ]]; then
        run ln -s "$WALL_DST" "$CONFIG_HOME/walls"
        ok "~/.config/walls → ${WALL_DST/#$HOME/\~}"
    else
        info "~/.config/walls already exists, kept (NARCISUS_WALLS=<dir> points the shell elsewhere)"
    fi
}

# Adds settings keys that are new in this version (existing values are never
# changed), makes sure wallpaperPath points to a real file, builds the palette.
apply_wallpaper_now() {
    local settings="$STATE_DIR/settings.json" old="" wall
    if ((DRY_RUN)); then
        info "[dry-run] merge new keys into $settings, set wallpaperPath, run scripts/palette.py"
        return 0
    fi
    if ! command -v python3 >/dev/null; then
        warn "python3 missing: settings and palette not updated"
        return 0
    fi
    # A running shell would write its old values back over our change.
    if [[ -n ${WAYLAND_DISPLAY:-} ]]; then
        pkill -x quickshell 2>/dev/null || true
        pkill -x qs 2>/dev/null || true
        pkill -x awww-daemon 2>/dev/null || true
        pkill -x swww-daemon 2>/dev/null || true
        sleep 0.5
    fi
    # Update keeps the picture the old wallpaper.sh remembered.
    if [[ $MODE == update && -f $STATE_DIR/wallpaper ]]; then
        old="$(<"$STATE_DIR/wallpaper")"
    fi
    if ! wall="$(python3 - "$settings" "$REPO_DIR/config/settings.example.json" \
            "$old" "$WALL_DST/default.jpg" "$WALL_SRC/default.jpg" <<'PY'
import json, os, sys, tempfile
path, defaults, *candidates = sys.argv[1:]
with open(defaults) as f:
    base = json.load(f)
with open(path) as f:
    s = json.load(f)
for key, value in base.items():
    s.setdefault(key, value)
wall = s.get("wallpaperPath") or ""
if not os.path.isfile(wall):
    wall = next((c for c in candidates if c and os.path.isfile(c)), "")
    s["wallpaperPath"] = wall
fd, tmp = tempfile.mkstemp(dir=os.path.dirname(os.path.realpath(path)), prefix=".settings-")
with os.fdopen(fd, "w") as f:
    json.dump(s, f, indent=4, ensure_ascii=False)
    f.write("\n")
os.replace(tmp, os.path.realpath(path))
print(wall)
PY
    )"; then
        warn "settings.json could not be read (invalid JSON?): left as is"
        return 0
    fi
    if [[ -z $wall ]]; then
        warn "no wallpaper found: assets/wallpapers/default.jpg is missing"
        return 0
    fi
    ok "wallpaperPath = ${wall/#$HOME/\~}"
    if python3 "$REPO_DIR/scripts/palette.py" generate "$wall"; then
        ok "palette generated (imagemagick)"
    else
        warn "palette not generated; check that imagemagick is installed"
    fi
}

# ── neovim plugins (Fresh) ────────────────────────────────────────────────────
sync_nvim() {
    command -v nvim >/dev/null || return 0
    [[ -f $CONFIG_HOME/nvim/lazy-lock.json ]] || return 0
    if ask "Download the Neovim plugins now (pinned by lazy-lock.json)?" y; then
        if ((DRY_RUN)); then
            info "[dry-run] nvim --headless '+Lazy! restore' +qa"
        elif timeout 900 nvim --headless "+Lazy! restore" +qa >/dev/null 2>&1; then
            ok "Neovim plugins installed"
        else
            warn "plugin sync did not finish; open nvim once and it will install them"
        fi
    fi
}

# ── PipeWire EQ + hypridle (Fresh) ────────────────────────────────────────────
setup_pipewire_hypridle() {
    step "PipeWire equalizer"
    local pw_new=0
    if [[ -f $PW_DIR/narcisus-eq.conf ]]; then
        ok "narcisus-eq.conf exists, kept (it holds your EQ curve and output device)"
    else
        # Copied, not linked: scripts/eq-apply.py rewrites it on every change.
        run cp "$REPO_DIR/pipewire/narcisus-eq.conf" "$PW_DIR/narcisus-eq.conf"
        ok "flat EQ module installed"
        pw_new=1
    fi
    if ((pw_new)) && command -v systemctl >/dev/null; then
        if ask "Restart PipeWire now so the 'Narcisus EQ' sink appears? (audio cuts for a second)" y; then
            run systemctl --user restart pipewire pipewire-pulse wireplumber || warn "PipeWire restart failed"
        else
            note "Later: systemctl --user restart pipewire pipewire-pulse wireplumber"
        fi
    fi

    step "hypridle (idle dim → lock → screen off → suspend)"
    if [[ -f $HYPR_DIR/hypridle.conf ]] && cmp -s "$HYPR_DIR/hypridle.conf" "$REPO_DIR/hypr/hypridle.conf"; then
        ok "hypridle.conf already matches"
    else
        if ask "Install Narcisus' hypridle.conf?" y; then
            run mkdir -p "$HYPR_DIR"
            run cp "$REPO_DIR/hypr/hypridle.conf" "$HYPR_DIR/hypridle.conf"
            ok "hypridle.conf installed"
        fi
    fi
}

# ── face unlock (Fresh) ───────────────────────────────────────────────────────
howdy_module() {
    # Same detection as services/FaceUnlock.qml.
    local f py="" native=""
    for f in /usr/lib/security/pam_python.so /lib/security/pam_python.so /usr/lib/security/pam_python3.so; do
        [[ -e $f ]] && { py=$f; break; }
    done
    for f in /usr/lib/security/pam_howdy.so /lib/security/pam_howdy.so; do
        [[ -e $f ]] && { native=$f; break; }
    done
    if [[ -n $native && -x /lib/security/howdy && ! -e /lib/security/howdy/pam.py ]]; then py=""; fi
    printf '%s' "${py:-$native}"
}

setup_face_unlock() {
    step "Face Unlock (optional)"
    if [[ $FACE == no ]]; then
        info "skipped (--no-face)"
        return 0
    fi
    if [[ $FACE == ask ]]; then
        if ! ask "Install howdy and set up Face Unlock (optional, needs a webcam)?" y; then
            info "skipped"
            return 0
        fi
        FACE=yes
    fi
    FACE_WANTED=1
    info "howdy-git is built from boltgolt/howdy (branch: dev)"
    if ! ((SKIP_PKGS)); then
        [[ -n $AUR ]] || detect_aur
        install_pkgs "$HOWDY_PKG" v4l-utils
    fi
    if ! command -v howdy >/dev/null && ((DRY_RUN == 0)); then
        warn "howdy is not installed: skipped (rerun with --face)"
        return 0
    fi

    local mod line content
    mod="$(howdy_module)"
    if [[ -z $mod ]] && ((DRY_RUN == 0)); then
        warn "howdy PAM module not found (pam_python.so / pam_howdy.so); skipped"
        return 0
    fi
    if [[ $mod == *pam_howdy* ]]; then
        line="auth sufficient pam_howdy.so"
    else
        line="auth sufficient ${mod##*/} /lib/security/howdy/pam.py"
        [[ -n $mod ]] || line="auth sufficient pam_python.so /lib/security/howdy/pam.py"
    fi
    content="$(printf '%s\n' '#%PAM-1.0' "$line" 'auth required pam_deny.so' 'account required pam_permit.so')"
    info "$PAM_FILE (face-only PAM service; login/sudo are NOT touched):"
    printf '%s\n' "$content" | sed 's/^/      /'
    if ((DRY_RUN)); then
        info "[dry-run] sudo tee $PAM_FILE"
    else
        printf '%s\n' "$content" | sudo tee "$PAM_FILE" >/dev/null
        sudo chmod 644 "$PAM_FILE"
    fi
    ok "$PAM_FILE written"
    run python3 - "$STATE_DIR/settings.json" <<'PY' || true
import json, sys
p = sys.argv[1]
try:
    with open(p) as f:
        s = json.load(f)
    s["faceUnlock"] = True
    with open(p, "w") as f:
        json.dump(s, f, indent=4, sort_keys=True)
        f.write("\n")
except Exception:
    pass
PY
    if have_tty && ((ASSUME_YES == 0)) && ask "Enrol your face now (sudo howdy add)?" y; then
        run sudo howdy add || warn "enrolment failed; try again later with: sudo howdy add"
    fi
}

# ── reload & start ────────────────────────────────────────────────────────────
reload_and_start() {
    step "Reload niri & restart Narcisus"
    if [[ -n ${NIRI_SOCKET:-} ]] && command -v niri >/dev/null; then
        run niri msg action load-config-file || warn "reload failed (niri reloads config.kdl by itself on save anyway)"
        ok "niri config reloaded"
    else
        info "not in niri: log in to a niri session to use Narcisus"
    fi

    if [[ -n ${WAYLAND_DISPLAY:-} ]] && command -v qs >/dev/null; then
        if [[ $MODE == update ]] || ! pgrep -af 'q(uick)?s(hell)? .*-p .*Narcisus' >/dev/null 2>&1; then
            if ((DRY_RUN)); then
                info "[dry-run] pkill -x quickshell; setsid -f qs -p $TARGET_DIR"
            else
                pkill -x quickshell 2>/dev/null || true
                pkill -x qs 2>/dev/null || true
                sleep 0.6
                setsid -f qs -p "$TARGET_DIR" >/dev/null 2>&1 </dev/null
            fi
            ok "Quickshell (re)started: qs -p ~/Narcisus"
        else
            ok "Narcisus is already running (Quickshell live-reloads its files)"
        fi
    else
        info "start it later with: qs -p ~/Narcisus"
    fi
}

# ── Fresh: clean slate ────────────────────────────────────────────────────────
# Everything old that Narcisus owns is removed (the backup was made just before).
# The dotfiles/ folders are replaced by deploy_dir (your own monitor.kdl survives).
wipe_old() {
    step "Removing old configs and caches"
    if [[ -n ${WAYLAND_DISPLAY:-} ]]; then
        # A running shell would write its old settings back over the clean ones.
        run pkill -x quickshell || true
        run pkill -x qs || true
        run pkill -x awww-daemon || true
        run pkill -x swww-daemon || true
        sleep 0.5
    fi
    run rm -rf "$STATE_DIR" "$CONFIG_HOME/awww" "$CONFIG_HOME/swww"
    run rm -f "$PW_DIR/narcisus-eq.conf" "$HYPR_DIR/hypridle.conf"
    local c
    for c in quickshell narcisus awww swww; do
        run rm -rf "$CACHE_HOME/$c"
    done
    ok "old settings, EQ, hypridle.conf and caches (quickshell, narcisus, awww, swww) removed"
}

# Fresh: the backup only protects a failed install. When everything went through
# it is deleted; --keep-backup keeps it. A moved old ~/Narcisus folder (inside the
# backup) is never deleted automatically.
drop_backup() {
    [[ -d $BACKUP_DIR ]] || return 0
    if ((KEEP_BACKUP)); then
        note "Backup kept: ${BACKUP_DIR/#$HOME/\~} (RESTORE.txt inside)"
    elif [[ -e $BACKUP_DIR/Narcisus.previous ]]; then
        warn "the backup holds your previous ~/Narcisus folder, so it was NOT deleted"
        note "Backup kept (old ~/Narcisus inside): ${BACKUP_DIR/#$HOME/\~}"
    else
        run rm -rf "$BACKUP_DIR"
        ok "install succeeded: backup deleted (--keep-backup keeps it next time)"
    fi
}

# ══════════════════════════════════════════════════════════════════════════════
#  MODE 1 — Fresh Install
# ══════════════════════════════════════════════════════════════════════════════
do_fresh() {
    update_repo

    step "Backing up current configs → ${BACKUP_DIR/#$HOME/\~}"
    local d
    for d in "${DOT_DIRS[@]}"; do backup "$CONFIG_HOME/$d"; done
    backup "$STATE_DIR"
    backup "$PW_DIR/narcisus-eq.conf"
    backup "$HYPR_DIR/hypridle.conf"
    backup "$PAM_FILE"
    if ((${#BACKED[@]} == 0)); then
        info "nothing to back up (fresh machine)"
    else
        write_restore_notes
    fi

    ensure_repo_location
    wipe_old
    install_packages
    prepare_state

    step "Dotfiles (niri, kitty, fish, nvim, fastfetch, satty)"
    deploy_dotfiles

    setup_wallpapers
    enable_services
    setup_pipewire_hypridle
    setup_face_unlock

    step "Neovim plugins"
    sync_nvim

    step "Wallpaper + theme"
    apply_wallpaper_now

    reload_and_start
    drop_backup
}

# ══════════════════════════════════════════════════════════════════════════════
#  MODE 2 — Update (Sync & Replace Old Config)
# ══════════════════════════════════════════════════════════════════════════════
update_repo() {
    step "Sync the repository"
    if ((NO_PULL)); then
        info "skipped (--no-pull)"
        return 0
    fi
    if [[ ! -d $REPO_DIR/.git ]] || ! command -v git >/dev/null; then
        info "not a git checkout: nothing to pull"
        return 0
    fi
    local before after
    before="$(sha256sum "$REPO_DIR/install.sh" | cut -d' ' -f1)"
    if ((DRY_RUN)); then
        info "[dry-run] git -C $REPO_DIR pull --ff-only"
        return 0
    fi
    # install.sh chmods the scripts; that alone must never block a pull.
    git -C "$REPO_DIR" config core.fileMode false 2>/dev/null || true
    local pulled=0
    if git -C "$REPO_DIR" pull --ff-only; then
        pulled=1
    elif [[ -n "$(git -C "$REPO_DIR" status --porcelain 2>/dev/null)" ]]; then
        warn "git pull failed and the repo has local changes: stashing them, then trying once more"
        if git -C "$REPO_DIR" stash push -u -m "narcisus-install-$TS" >/dev/null 2>&1 \
           && git -C "$REPO_DIR" pull --ff-only; then
            pulled=1
            note "Your local repo changes are in: git -C ~/Narcisus stash list (narcisus-install-$TS)"
        fi
    fi
    if ((pulled)); then
        ok "git pull done"
    else
        warn "THE REPOSITORY WAS NOT UPDATED (no network, or the local history differs)."
        warn "Installing the files you already have: they may be an OLD version."
        note "git pull failed: run 'git -C ~/Narcisus pull' by hand, then ./install.sh again"
        return 0
    fi
    after="$(sha256sum "$REPO_DIR/install.sh" | cut -d' ' -f1)"
    if [[ $before != "$after" ]]; then
        info "install.sh itself was updated: restarting with the new version"
        exec bash "$REPO_DIR/install.sh" "${ORIG_ARGS[@]}" "--$MODE" --no-pull
    fi
}

do_update() {
    update_repo
    ensure_repo_location

    step "Replace the old configs"
    local -a todo=() d
    for d in "${DOT_DIRS[@]}"; do
        if [[ -d $DOTFILES_DIR/$d ]]; then todo+=("$d"); fi
    done
    if ((${#todo[@]} == 0)); then
        warn "dotfiles/ has nothing to deploy: nothing will be deleted"
    else
        info "will delete, then copy again from dotfiles/: ${todo[*]/#/~/.config/}"
        info "your monitor.kdl is kept; a short backup goes to $UPDATE_TMP"
        if ask "Replace them now?" y; then
            run rm -rf "$UPDATE_TMP"
            run mkdir -p "$UPDATE_TMP"
            for d in "${todo[@]}"; do
                if [[ -e $CONFIG_HOME/$d || -L $CONFIG_HOME/$d ]]; then
                    run cp -aH "$CONFIG_HOME/$d" "$UPDATE_TMP/$d"
                fi
            done
            ok "old configs saved in $UPDATE_TMP (cleared on reboot)"
            note "Old configs: $UPDATE_TMP (temporary, gone after a reboot)"
            deploy_dotfiles
        else
            info "skipped"
            clean_niri_wallpaper_daemon
        fi
    fi

    if ! ((SKIP_PKGS)); then
        if ask "Check for packages the new version needs?" y; then install_packages; fi
    fi

    prepare_state
    setup_wallpapers
    apply_wallpaper_now
    reload_and_start
}

# ── run ───────────────────────────────────────────────────────────────────────
FACE_WANTED=0
case "$MODE" in
    fresh)  do_fresh ;;
    update) do_update ;;
    *) die "unknown mode: $MODE" ;;
esac

# ── summary ───────────────────────────────────────────────────────────────────
printf '\n%s%s✓ Narcisus %s finished.%s\n' "$C_B" "$C_GRN" "$([[ $MODE == fresh ]] && echo installed || echo updated)" "$C_R"
for s in "${SUMMARY[@]}"; do printf '  %s→%s %s\n' "$C_CYN" "$C_R" "$s"; done
if ((FACE_WANTED)); then
    printf '\n  %sFace Unlock, finish by hand:%s\n' "$C_B" "$C_R"
    printf '    1) v4l2-ctl --list-devices          (find your camera)\n'
    printf '    2) sudo EDITOR=nvim howdy config    (set device_path)\n'
    printf '    3) sudo howdy add                   (enrol your face)\n'
    printf '    4) enable it in Settings → Camera & Face\n'
fi
cat <<EOF

  ${C_B}Try:${C_R}  Mod+D dashboard · Mod+A launcher · Mod+S settings · Mod+/ key sheet · Mod+O wallpaper · Print screenshot
  ${C_B}Again:${C_R} ./install.sh --update      ${C_DIM}(sync + replace configs)${C_R}
          ./install.sh --fresh       ${C_DIM}(backup + full install)${C_R}
EOF
