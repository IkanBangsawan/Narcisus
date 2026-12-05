#!/usr/bin/env bash
# ──────────────────────────────────────────────────────────────────────────────
#  Narcisus installer — Arch Linux + niri + Quickshell
#
#    git clone https://github.com/IkanBangsawan/Narcisus.git ~/Narcisus
#    cd ~/Narcisus && ./install.sh
#
#  What it does (every step asks first, nothing outside $HOME is touched
#  without sudo and an explicit "yes"):
#    1. Backs up existing configs to ~/.config/narcisus-backup-YYYYMMDD_HHMMSS
#    2. Makes sure the repo is reachable as ~/Narcisus (the path every bind uses)
#    3. Installs packages from the Arch repos + AUR (paru or yay)
#    4. Creates folders, copies a default settings.json, draws greeting scenes
#    5. Links niri/narcisus.kdl into ~/.config/niri and includes it
#    6. Installs the PipeWire EQ module and (optionally) the hypridle config
#    7. Optionally writes /etc/pam.d/narcisus-face for howdy face unlock
#    8. Reloads niri and starts `qs -p ~/Narcisus`
#
#  Options:
#    -y, --yes          accept the default answer of every question
#    -n, --dry-run      show what would happen, change nothing
#        --no-packages  skip package installation
#        --face         also install howdy + set up face unlock
#        --no-face      never ask about face unlock
#    -h, --help         this text
#
#  Env: HOWDY_PKG (default: howdy-git), NARCISUS_DIR (default: ~/Narcisus)
# ──────────────────────────────────────────────────────────────────────────────
set -Eeuo pipefail

# ── paths ─────────────────────────────────────────────────────────────────────
REPO_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
TARGET_DIR="${NARCISUS_DIR:-$HOME/Narcisus}"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
STATE_DIR="$CONFIG_HOME/narcisus"
NIRI_DIR="$CONFIG_HOME/niri"
PW_DIR="$CONFIG_HOME/pipewire/pipewire.conf.d"
HYPR_DIR="$CONFIG_HOME/hypr"
PAM_FILE="/etc/pam.d/narcisus-face"
TS="$(date +%Y%m%d_%H%M%S)"
BACKUP_DIR="$CONFIG_HOME/narcisus-backup-$TS"
HOWDY_PKG="${HOWDY_PKG:-howdy-git}"

# ── packages ──────────────────────────────────────────────────────────────────
# Core: what Narcisus needs to run (bar, island, screenshot, camera, palette).
PKGS_CORE=(
    niri quickshell
    qt6-multimedia qt6-multimedia-ffmpeg v4l-utils
    grim slurp satty wl-clipboard
    sound-theme-freedesktop libnotify mako
    matugen-bin kitty
)
# Recommended: scripts and dashboard tiles call these.
PKGS_RECOMMENDED=(
    python imagemagick curl
    pipewire pipewire-pulse wireplumber
    brightnessctl playerctl networkmanager bluez-utils upower
    hypridle hyprsunset swayosd awww cliphist
    ttf-firacode-nerd xdg-utils
)
# tuned conflicts with power-profiles-daemon: only added when that is absent.
PKGS_POWER=(tuned)
# Extras used by the default binds (Mod+Shift+A, Mod+;).
PKGS_EXTRA=(tofi yazi hyprlock)
# Optional: AR camera effects (crown, shades, halo...). python-mediapipe is AUR-only
# and can lag behind new Python releases: if it fails, the plain camera still works.
PKGS_CAMERA=(python-opencv python-numpy python-mediapipe)

# ── options ───────────────────────────────────────────────────────────────────
ASSUME_YES=0
DRY_RUN=0
SKIP_PKGS=0
FACE=ask

usage() { sed -n '2,32p' "$0" | sed 's/^# \{0,1\}//'; }

while (($#)); do
    case "$1" in
        -y|--yes) ASSUME_YES=1 ;;
        -n|--dry-run) DRY_RUN=1 ;;
        --no-packages) SKIP_PKGS=1 ;;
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

# ── backup ────────────────────────────────────────────────────────────────────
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
    if [[ -r $src ]]; then
        cp -a "$src" "$dest"
    else
        sudo cp -a "$src" "$dest"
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

# ── banner ────────────────────────────────────────────────────────────────────
printf '%s%s' "$C_B" "$C_MAG"
cat <<'EOF'

   _  __                 _
  / |/ /__ _______ ___  (_)__ __ _____
 /    / _ `/ __/ __/ _ \/ (_-</ // (_-<
/_/|_/\_,_/_/  \__/_//_/_/___/\_,_/___/   niri · quickshell · arch

EOF
printf '%s' "$C_R"
((DRY_RUN)) && warn "dry-run: nothing will be changed"

# ── 0. preflight ──────────────────────────────────────────────────────────────
step "Checking the system"
((EUID != 0)) || die "Do not run this as root. Run it as your user; it asks for sudo when needed."
command -v pacman >/dev/null || die "pacman not found: this installer is for Arch Linux (and Arch-based distros)."
[[ -f $REPO_DIR/shell.qml ]] || die "shell.qml not found next to install.sh ($REPO_DIR). Run it from the Narcisus repo."
command -v sudo >/dev/null || die "sudo is required."
ok "Arch Linux, user $(id -un), repo at ${REPO_DIR/#$HOME/\~}"
[[ -n ${NIRI_SOCKET:-} ]] && ok "running inside niri" || info "not inside a niri session (reload/start will be skipped)"

# ── 1. backup ─────────────────────────────────────────────────────────────────
step "Backing up current configs → ${BACKUP_DIR/#$HOME/\~}"
backup "$NIRI_DIR"
backup "$STATE_DIR"
backup "$PW_DIR/narcisus-eq.conf"
backup "$HYPR_DIR/hypridle.conf"
backup "$PAM_FILE"
if ((${#BACKED[@]} == 0)); then
    info "nothing to back up (fresh install)"
else
    write_restore_notes
    note "Backup: ${BACKUP_DIR/#$HOME/\~} (RESTORE.txt inside)"
fi

# ── 2. repo location ──────────────────────────────────────────────────────────
step "Repository location"
if [[ "$(readlink -f "$TARGET_DIR" 2>/dev/null || true)" == "$REPO_DIR" ]]; then
    ok "${TARGET_DIR/#$HOME/\~} → $REPO_DIR"
elif [[ ! -e $TARGET_DIR && ! -L $TARGET_DIR ]]; then
    run ln -s "$REPO_DIR" "$TARGET_DIR"
    ok "linked ${TARGET_DIR/#$HOME/\~} → $REPO_DIR (every bind uses ~/Narcisus)"
    note "Linked ~/Narcisus → $REPO_DIR"
else
    warn "${TARGET_DIR/#$HOME/\~} already exists and is not this repo."
    if ask "Move it into the backup folder and link this repo there instead?" n; then
        run mkdir -p "$BACKUP_DIR"
        run mv "$TARGET_DIR" "$BACKUP_DIR/Narcisus.previous"
        run ln -s "$REPO_DIR" "$TARGET_DIR"
        ok "old folder moved to ${BACKUP_DIR/#$HOME/\~}/Narcisus.previous"
    else
        die "Binds and scripts expect the shell at ~/Narcisus. Clone it there, or move the old folder away."
    fi
fi

# ── 3. packages ───────────────────────────────────────────────────────────────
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
            matugen-bin) command -v matugen >/dev/null && continue ;;
            awww) { command -v awww >/dev/null || command -v swww >/dev/null; } && continue ;;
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
        ((${#repo[@]})) && run sudo pacman -S --needed "${repo[@]}" || true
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

step "Packages"
if ((SKIP_PKGS)); then
    info "skipped (--no-packages)"
else
    detect_aur
    if [[ -n $AUR ]]; then
        ok "AUR helper: $AUR"
    else
        warn "no AUR helper (paru or yay) found; quickshell, matugen-bin and others come from the AUR"
        if ask "Install paru (paru-bin from the AUR) now?" y; then
            bootstrap_paru
            [[ -n $AUR ]] && ok "paru installed" || warn "paru could not be installed; AUR packages will be skipped"
        fi
    fi

    info "${C_B}core${C_R}: ${PKGS_CORE[*]}"
    if ask "Install the core packages?" y; then install_pkgs "${PKGS_CORE[@]}"; fi

    rec=("${PKGS_RECOMMENDED[@]}")
    if pacman -Qq power-profiles-daemon &>/dev/null; then
        warn "power-profiles-daemon is installed: skipping tuned (they conflict; the Power tile needs tuned)"
    else
        rec+=("${PKGS_POWER[@]}")
    fi
    info "${C_B}recommended${C_R}: ${rec[*]}"
    if ask "Install the recommended packages?" y; then install_pkgs "${rec[@]}"; fi

    info "${C_B}extras${C_R}: ${PKGS_EXTRA[*]}"
    if ask "Install the extras used by the default binds?" n; then install_pkgs "${PKGS_EXTRA[@]}"; fi

    info "${C_B}camera AR effects${C_R}: ${PKGS_CAMERA[*]}"
    if ask "Install the optional AR camera effect packages (big download)?" n; then
        install_pkgs "${PKGS_CAMERA[@]}"
        note "AR effects: if cam_fx.py reports missing models, see the README (Camera section)"
    fi

    if [[ $FACE != no ]]; then
        if [[ $FACE == yes ]] || ask "Install $HOWDY_PKG for Face Unlock (optional, needs an IR/RGB webcam)?" n; then
            install_pkgs "$HOWDY_PKG"
            FACE=yes
        fi
    fi

    if pacman -Qq tuned &>/dev/null && ! systemctl is-enabled --quiet tuned 2>/dev/null; then
        if ask "Enable the tuned service (performance modes)?" y; then
            run sudo systemctl enable --now tuned
        fi
    fi
fi

# ── 4. folders, scripts, defaults ─────────────────────────────────────────────
step "Folders, scripts and defaults"
for d in "$STATE_DIR" "$STATE_DIR/gifs" "$STATE_DIR/greeting" \
         "$HOME/Pictures/Camera" "$HOME/Pictures/Screenshots" \
         "$CONFIG_HOME/walls" "$PW_DIR" \
         "${XDG_DATA_HOME:-$HOME/.local/share}/narcisus/camfx/models"; do
    run mkdir -p "$d"
done
ok "folders ready (put wallpapers in ~/.config/walls, your own GIFs in ~/.config/narcisus/gifs)"

run chmod +x "$REPO_DIR"/install.sh "$REPO_DIR"/scripts/*.sh "$REPO_DIR"/scripts/*.py
ok "scripts are executable"

if [[ -f $STATE_DIR/settings.json ]]; then
    ok "settings.json exists, kept as is"
else
    run cp "$REPO_DIR/config/settings.example.json" "$STATE_DIR/settings.json"
    ok "default settings.json copied (change it in Settings, Mod+S)"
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

# ── 5. niri ───────────────────────────────────────────────────────────────────
step "niri config"
run mkdir -p "$NIRI_DIR"
run ln -sfn "$TARGET_DIR/niri/narcisus.kdl" "$NIRI_DIR/narcisus.kdl"
ok "~/.config/niri/narcisus.kdl → ~/Narcisus/niri/narcisus.kdl"

CFG="$NIRI_DIR/config.kdl"
if [[ ! -f $CFG ]]; then
    run cp "$REPO_DIR/niri/config.example.kdl" "$CFG"
    ok "no config.kdl found: base config installed (it includes narcisus.kdl and starts Narcisus)"
    warn "add your monitor (output) and keyboard layout to ~/.config/niri/config.kdl"
    note "New niri config.kdl from niri/config.example.kdl"
else
    if grep -Eq '^[[:space:]]*include[[:space:]]+"[^"]*narcisus\.kdl"' "$CFG"; then
        ok "config.kdl already includes narcisus.kdl"
    elif ask "Add 'include \"narcisus.kdl\"' to the end of config.kdl?" y; then
        if ((DRY_RUN)); then
            info "[dry-run] append include to $CFG"
        else
            printf '\n// Narcisus binds + window rules (added by install.sh %s)\ninclude "narcisus.kdl"\n' "$TS" >>"$CFG"
        fi
        ok "include added"
        warn "if config.kdl has its own binds { } with the same keys, remove the duplicates"
    fi

    if grep -Eq '(qs|quickshell)[" ]+-p[" ]+[^"]*Narcisus' "$CFG"; then
        ok "Narcisus autostart already present"
    elif ask "Start Narcisus automatically with niri (spawn-sh-at-startup)?" y; then
        if ((DRY_RUN)); then
            info "[dry-run] append autostart to $CFG"
        else
            printf '\n// Narcisus shell (added by install.sh %s)\nspawn-sh-at-startup "qs -p ~/Narcisus"\n' "$TS" >>"$CFG"
        fi
        ok "autostart added"
    fi

    if grep -Eq '^[[:space:]]*spawn-at-startup[[:space:]]+"waybar"' "$CFG"; then
        warn "config.kdl still starts waybar (two bars on screen)"
        if ask "Comment out the waybar autostart?" n; then
            run sed -i -E 's|^([[:space:]]*)(spawn-at-startup[[:space:]]+"waybar".*)$|\1// \2  // disabled by Narcisus install.sh|' "$CFG"
            ok "waybar autostart commented out"
        fi
    fi
fi

if command -v niri >/dev/null && ((DRY_RUN == 0)); then
    if niri validate -c "$CFG" >/dev/null 2>&1; then
        ok "niri validate: config OK"
    else
        warn "niri validate reported an error:"
        niri validate -c "$CFG" 2>&1 | sed 's/^/      /' >&2 || true
        warn "fix it, or restore from ${BACKUP_DIR/#$HOME/\~}/.config/niri"
        note "niri config needs attention (niri validate failed)"
    fi
fi

# ── 6. PipeWire EQ + hypridle ─────────────────────────────────────────────────
step "PipeWire equalizer"
PW_NEW=0
if [[ -f $PW_DIR/narcisus-eq.conf ]]; then
    ok "narcisus-eq.conf exists, kept (it holds your EQ curve and output device)"
else
    # Copied, not linked: scripts/eq-apply.py rewrites it on every change.
    run cp "$REPO_DIR/pipewire/narcisus-eq.conf" "$PW_DIR/narcisus-eq.conf"
    ok "flat EQ module installed"
    PW_NEW=1
fi
if ((PW_NEW)) && command -v systemctl >/dev/null; then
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
    def=y
    [[ -f $HYPR_DIR/hypridle.conf ]] && def=n
    if ask "Install Narcisus' hypridle.conf (old one is in the backup)?" "$def"; then
        run mkdir -p "$HYPR_DIR"
        run cp "$REPO_DIR/hypr/hypridle.conf" "$HYPR_DIR/hypridle.conf"
        ok "hypridle.conf installed"
    fi
fi

# ── 7. face unlock (howdy) ────────────────────────────────────────────────────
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

step "Face Unlock (optional)"
if [[ $FACE == no ]]; then
    info "skipped (--no-face)"
elif ! command -v howdy >/dev/null; then
    info "howdy is not installed: skipped (rerun with --face to install it)"
elif ask "Create $PAM_FILE (face-only PAM service; login/sudo are NOT touched)?" "$([[ $FACE == yes ]] && echo y || echo n)"; then
    mod="$(howdy_module)"
    if [[ -z $mod ]]; then
        warn "howdy PAM module not found (pam_python.so / pam_howdy.so); skipped"
    else
        if [[ $mod == *pam_python* ]]; then
            line="auth sufficient ${mod##*/} /lib/security/howdy/pam.py"
        else
            line="auth sufficient $mod"
        fi
        content="$(printf '%s\n' '#%PAM-1.0' "$line" 'auth required pam_deny.so' 'account required pam_permit.so')"
        info "content:"
        printf '%s\n' "$content" | sed 's/^/      /'
        if ((DRY_RUN)); then
            info "[dry-run] sudo tee $PAM_FILE"
        else
            printf '%s\n' "$content" | sudo tee "$PAM_FILE" >/dev/null
            sudo chmod 644 "$PAM_FILE"
        fi
        ok "$PAM_FILE written"
        note "Face Unlock: run 'sudo howdy add', then turn it on in Settings → Camera & Face"
        if ask "Enrol your face now (sudo howdy add)?" n; then
            run sudo howdy add || warn "enrolment failed; try again later with: sudo howdy add"
        fi
    fi
fi

# ── 8. reload & start ─────────────────────────────────────────────────────────
step "Reload niri & start Narcisus"
if [[ -n ${NIRI_SOCKET:-} ]] && command -v niri >/dev/null; then
    if ask "Reload the niri config now?" y; then
        run niri msg action load-config-file || warn "reload failed (niri reloads config.kdl by itself on save anyway)"
    fi
else
    info "not in niri: log in to a niri session to use Narcisus"
fi

if pgrep -af 'q(uick)?s(hell)? .*-p .*Narcisus' >/dev/null 2>&1; then
    ok "Narcisus is already running (Quickshell live-reloads its files)"
elif [[ -n ${WAYLAND_DISPLAY:-} ]] && command -v qs >/dev/null; then
    if ask "Start Narcisus now (qs -p ~/Narcisus)?" y; then
        if ((DRY_RUN)); then
            info "[dry-run] setsid -f qs -p $TARGET_DIR"
        else
            setsid -f qs -p "$TARGET_DIR" >/dev/null 2>&1 </dev/null
        fi
        ok "started"
    fi
else
    info "start it later with: qs -p ~/Narcisus"
fi

# ── summary ───────────────────────────────────────────────────────────────────
printf '\n%s%s✓ Narcisus is installed.%s\n' "$C_B" "$C_GRN" "$C_R"
for s in "${SUMMARY[@]}"; do printf '  %s→%s %s\n' "$C_CYN" "$C_R" "$s"; done
cat <<EOF

  ${C_B}Try:${C_R}  Mod+D dashboard · Mod+A launcher · Mod+S settings · Mod+/ key sheet · Print screenshot
  ${C_B}Manual:${C_R} qs -p ~/Narcisus            ${C_DIM}(Ctrl+C to stop)${C_R}
          niri msg action load-config-file
EOF
