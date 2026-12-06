# Narcisus

A Quickshell shell for **niri** on **Arch Linux**: a top bar with a dynamic
island that unfolds into a dashboard, launcher, calendar, notes, calculator,
games, camera, music + equalizer, packages, key sheet and settings. Plus a lock
screen (optional face unlock), a screenshot overlay and wallpaper-driven colours.

Everything is event-driven and lazy: panels live in `LazyLoader`s, so a closed
panel costs 0 MB of QML, and there are no `while true; sleep` polling loops.

> Dotfiles repo: `niri` config snippet, PipeWire EQ module, hypridle rules,
> helper scripts and the QML shell, all in one place with a safe installer.

## Features

- **Bar + island**: workspaces, music pill, tray, network, volume, battery; the
  notch unfolds into the island faces below.
- **Island faces**: dashboard / control centre (toggles, sliders, weather,
  calendar, media, notifications; the grid is re-arrangeable), launcher
  (apps, `=` calculator, `;` clipboard history, `>` desk, `'` windows),
  calendar, notes, calculator, Tetris, pet (Mochi), camera, music + 10-band
  equalizer, package list, key sheet.
- **Camera**: GPU effects, plus optional AR effects (crown, shades, halo, ears,
  sparkle, background blur, centre stage) via OpenCV + MediaPipe.
- **Lock screen**: Quickshell session lock, PAM `login`; optional **Face
  Unlock** through `howdy` with its own PAM service (login/sudo are untouched).
- **Screenshot overlay**: freezes the screen, Region / Window / Fullscreen,
  annotations (brush, arrow, rectangle, text, blur, pixelate), copy / save /
  edit in Satty, shutter sound.
- **Wallpaper**: drawn by Quickshell itself on the background layer with a
  soft fade (no wallpaper daemon). The shell palette is extracted from it with
  ImageMagick.
- **Equalizer**: 10-band PipeWire filter-chain, edited live from the island.
- **Settings window** (`Mod+S`): appearance, bar, control centre, desktop,
  launcher, lock, camera & face, performance, sleep & lock.
- **Sleep & Lock + Keep awake**: Settings > Sleep & Lock sets the dim / lock /
  screen-off / suspend timers (hypridle rules rewritten and restarted by the
  shell). **Keep awake** (coffee button in the dashboard header, the Keep awake
  tile, or `ipc call idle toggle`) holds a `systemd-inhibit` idle lock, so
  hypridle waits; a small coffee cup shows next to the clock while it is on.

## Install

Arch Linux (or an Arch-based distro) running, or about to run, niri
(>= 25.08, needed for `spawn-sh` and `include`).

```sh
git clone https://github.com/IkanBangsawan/Narcisus.git ~/Narcisus
cd ~/Narcisus
./install.sh              # menu: 1) Fresh Install  2) Update
./install.sh --fresh      # skip the menu
./install.sh --update
```

The installer never runs as root (it calls `sudo` only where needed) and
backs things up before touching them.

### 1) Fresh Install

For a new machine, or to get the same desktop as the author.

1. **Backs up** `~/.config/{niri,kitty,fish,nvim,fastfetch,satty,narcisus}`,
   the PipeWire EQ file, `hypridle.conf` and `/etc/pam.d/narcisus-face` to
   `~/.config/narcisus-backup-YYYYMMDD_HHMMSS/` (with a `RESTORE.txt`).
2. Makes sure the repo is reachable as `~/Narcisus` (every bind uses that path).
3. Installs every package below from the Arch repos and the AUR (`paru` or
   `yay`; offers to bootstrap `paru-bin` if you have neither).
4. Copies `dotfiles/*` into `~/.config/` (niri, kitty, fish, nvim, fastfetch with
   the GIFs, satty) and links `niri/narcisus.kdl` next to the niri config.
   Your own `monitor.kdl` is kept if you have one.
5. Copies the bundled wallpapers (including `default.jpg`) to
   `~/Pictures/Wallpapers/`, links `~/.config/walls` to it, sets
   `wallpaperPath` in `~/.config/narcisus/settings.json` and builds the palette
   with ImageMagick, so both are there as soon as niri and Quickshell start.
6. Enables `ly@tty2.service` (and disables `getty@tty2`) and
   `power-profiles-daemon`.
7. Installs the PipeWire EQ module and (optionally) the hypridle rules, and
   downloads the Neovim plugins pinned in `lazy-lock.json`.
8. Asks `[y/N]` about **Face Unlock**: installs `howdy-git` and writes
   `/etc/pam.d/narcisus-face` (`auth sufficient pam_howdy.so`, or the
   `pam_python.so` line, depending on the module installed).
9. Reloads niri and starts `qs -p ~/Narcisus`.

### 2) Update (Replace Old Config)

For a machine that already runs Narcisus.

1. `git pull --rebase --autostash` in `~/Narcisus` (local edits are stashed and
   restored; the installer restarts itself if `install.sh` changed).
2. Copies the current `~/.config/{niri,kitty,fish,nvim,fastfetch,satty}`
   to `/tmp/narcisus-last-update/` (temporary, cleared on reboot, so
   `~/.config` does not fill up with backups).
3. **Deletes** those folders and copies the new ones from `dotfiles/`. Folders
   that are not in `dotfiles/` are never touched, and your `monitor.kdl` is kept.
   Your Narcisus `settings.json` is kept: only keys new in this version are
   added. Old `awww`/`swww` lines are removed from the niri config.
4. Offers to install packages the new version needs, then reloads niri
   (`niri msg action load-config-file`) and restarts Quickshell.

Options:

| Flag | Meaning |
|---|---|
| `--fresh` / `--update` | pick the mode without the menu |
| `-y`, `--yes` | accept the default answer to every question (no menu: Update if Narcisus is already set up, else Fresh) |
| `-n`, `--dry-run` | print what would happen, change nothing |
| `--no-packages` | skip package installation |
| `--face` / `--no-face` | install howdy and set up Face Unlock / never ask |
| `--no-pull` | Update without `git pull` |
| `-h`, `--help` | help |

Try `./install.sh --update --dry-run` first if you want to see the plan.

### Keeping `dotfiles/` in sync with your laptop

`dotfiles/` and `assets/wallpapers/` are snapshots of the author's live setup.
On the machine you want to copy from:

```sh
./scripts/sync-dotfiles.sh      # ~/.config/* → dotfiles/, small wallpapers → assets/
git add -A && git commit -m "sync dotfiles" && git push
```

The script copies byte for byte (Nerd Font glyphs, GIFs and PNGs survive), turns
the absolute niri include into a relative one, empties the hardware-bound
settings (`cameraDevice`, `faceUnlock`) and leaves out `fish_variables`,
generated completions and wallpapers above 1500 KiB (`WALL_MAX_KB=0` skips
them). `NARCISUS_EXTRA="mako tofi yazi"` snapshots more folders. Check that you
may redistribute the wallpapers before pushing.

`~/.config/niri/monitor.kdl` ships with the author's panel (`eDP-1`, 1920x1080,
scale 1.25). On another machine check `niri msg outputs` and edit it.
Put your own wallpapers in `~/Pictures/Wallpapers`, then press `Mod+O`.

## Dependencies

| Group | Packages |
|---|---|
| Core Wayland + shell | `niri` `quickshell` `xorg-xwayland` `xwayland-satellite` `xdg-desktop-portal-gnome` `xdg-desktop-portal-gtk` `polkit-gnome` `ly` `mako` `git` `python` `imagemagick` `curl` `xdg-utils` |
| Audio, power, media | `pipewire` `wireplumber` `pipewire-pulse` `power-profiles-daemon` `qt6-multimedia` `qt6-multimedia-ffmpeg` `v4l-utils` `playerctl` `brightnessctl` |
| Screenshot, utilities | `grim` `slurp` `satty` `wl-clipboard` `sound-theme-freedesktop` `libnotify` |
| Terminal, editor, fonts | `kitty` `fish` `neovim` `fastfetch` `ttf-jetbrains-mono-nerd` `ttf-firacode-nerd` `ttf-material-symbols-variable-git` `zoxide` `eza` `trash-cli` `yazi` |
| Neovim (LSP, treesitter) | `clang` `gcc` `pyright` `lua-language-server` `tree-sitter-cli` `ripgrep` `unzip` |
| Dashboard tiles, idle | `networkmanager` `bluez-utils` `upower` `hypridle` `hyprsunset` `swayosd` `cliphist` |
| Extras (asked) | `tofi` `hyprlock` `firefox` `ollama` (for `gen.nvim`) |
| Camera AR (asked) | `python-opencv` `python-numpy` `python-mediapipe` |
| Face Unlock (asked) | `howdy-git` (override with `HOWDY_PKG=howdy`) |

The fish aliases call `exa`; the installer links `~/.local/bin/exa` to `eza`
when `exa` is missing. `firefox` is bound to `Mod+B`; change it in
`niri/narcisus.kdl` if you use another browser.

## Keybinds

`Mod` is the Super key. The full list is in `niri/narcisus.kdl`; `Mod+/` opens
the key sheet, `Mod+Shift+/` niri's own overlay.

| Key | Action |
|---|---|
| `Mod+D` | dashboard |
| `Mod+A` | launcher (`Mod+Shift+A`: tofi fallback) |
| `Mod+V` | clipboard history |
| `Mod+M` | music + equalizer |
| `Mod+Alt+C` | camera |
| `Mod+I` | packages |
| `Mod+S` | Narcisus settings |
| `Mod+/` · `Mod+Ctrl+/` | key sheet · key window |
| `Mod+X` | lock session |
| `Print` · `Shift+Print` · `Mod+Print` | screenshot: region · window · fullscreen |
| `Mod+O` | random wallpaper + new colours |
| `Mod+Return` · `Mod+B` · `Mod+E` · `Mod+;` | terminal · browser · files · yazi |
| `Mod+H/J/K/L` | focus left / down / up / right |
| `Mod+1..9` | workspace (`Mod+Shift+1..9`: move column) |
| `Mod+Tab` | overview |
| `Mod+Q` | close window |

Island: `Esc` close · `Tab` / `Shift+Tab` switch page · Tetris `←→↑↓ Space P Enter`
· Pet `F` feed, `P` play, `Space` pet.

Screenshot overlay: `R W F` mode · `B A S T X P` brush / arrow / rectangle / text /
blur / pixelate · `Ctrl+Z` undo · `Enter` copy · `Ctrl+S` save · `Ctrl+E` Satty · `Esc` cancel.

## Layout

```
shell.qml           entry point (IPC handlers, LazyLoaders)
config/             Theme.qml, settings.example.json
components/         small reusable QML pieces
services/           event-driven data sources and state (Niri, Media, Network, ...)
modules/            bar, island, keys, lock, screenshot, settings
scripts/            screenshot, wallpaper (IPC wrapper), palette, EQ, greeting, toggles, camera FX
niri/               narcisus.kdl (binds + rules), config.example.kdl (base config)
dotfiles/           niri, kitty, fish, nvim, fastfetch (+GIFs), satty, narcisus/settings.json
assets/wallpapers/  default wallpapers (copied to ~/Pictures/Wallpapers)
pipewire/           narcisus-eq.conf (flat default; eq-apply.py rewrites the live copy)
hypr/               hypridle.conf
```

Personal state (settings, notes, pet, colours, clipboard, GIFs) lives in
`~/.config/narcisus`, outside the repo. `.gitignore` also blocks face data,
keys, caches and backups as a safety net.

## IPC

```sh
qs -p ~/Narcisus ipc call island dashboard
qs -p ~/Narcisus ipc call wallpaper random
qs -p ~/Narcisus ipc call wallpaper set /absolute/path.jpg
qs -p ~/Narcisus ipc call launcher toggle | clipboard | windows | desk
qs -p ~/Narcisus ipc call media toggle
qs -p ~/Narcisus ipc call camera toggle
qs -p ~/Narcisus ipc call screenshot open | region | window | fullscreen
qs -p ~/Narcisus ipc call settings toggle
qs -p ~/Narcisus ipc call idle toggle | on | off     # Keep awake
qs -p ~/Narcisus ipc call lock lock
```

## Lock screen and Face Unlock

If the shell dies while locked, niri stays locked on purpose. Recover from a
TTY (`Ctrl+Alt+F3`): `pkill niri`, or start another locker on the same display.

Face Unlock uses a separate PAM service, so a failure cannot lock you out of
login or sudo:

```sh
./install.sh --fresh --face     # installs howdy-git, writes /etc/pam.d/narcisus-face
v4l2-ctl --list-devices         # find your camera
sudo EDITOR=nvim howdy config   # set device_path
sudo howdy add                  # enrol your face
```

then enable it in Settings → Camera & Face. Face models never belong in git
(they are in `.gitignore`).

## Camera AR effects

Need `python-opencv`, `python-numpy` and `mediapipe`. Newer MediaPipe builds that
no longer bundle their models need two files in
`~/.local/share/narcisus/camfx/models/`: `face_landmarker.task` and
`selfie_segmenter.tflite`. Check with `python3 scripts/cam_fx.py check`.

## Performance notes

- Event-driven (niri event stream, `nmcli monitor`, PipeWire, D-Bus); no polling loops.
- Popups and the island use `LazyLoader` / `Loader { active: false }` when closed.
- Images set `sourceSize`; helpers such as `cam_fx.py` run only while needed.
- Check memory: `ps -o rss=,cmd= -C quickshell`.

## Uninstall

Remove `include "narcisus.kdl"` and the `qs -p ~/Narcisus` line from
`~/.config/niri/config.kdl`, delete `~/.config/niri/narcisus.kdl` and
`~/.config/pipewire/pipewire.conf.d/narcisus-eq.conf`, restart PipeWire. To undo
a Fresh Install, copy the folders back from
`~/.config/narcisus-backup-*/` (see its `RESTORE.txt`); `ly@tty2` can be
switched back with `sudo systemctl disable ly@tty2 && sudo systemctl enable getty@tty2`.

## Credits

Design ideas from pocket-dots, Tide-island, ChillPill-Shell
and k4 (notch / island / lazy pill-bar patterns), and the saneAspect videos.
The greeting scenes and the camera effect idea are adapted from
[impasto](https://github.com/andreumassanet/impasto).

## License

No license has been chosen yet. Add a `LICENSE` file (for example MIT) before
inviting contributions.
