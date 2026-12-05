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
- **Wallpaper colours**: `scripts/wallpaper.sh` sets the wallpaper
  (awww / swww / swaybg) and builds the shell palette (matugen, wal or a
  built-in extractor).
- **Equalizer**: 10-band PipeWire filter-chain, edited live from the island.
- **Settings window** (`Mod+S`): appearance, bar, control centre, desktop,
  launcher, lock, camera & face, performance.

## Install

Arch Linux (or an Arch-based distro) running, or about to run, niri
(>= 25.08, needed for `spawn-sh` and `include`).

```sh
git clone https://github.com/IkanBangsawan/Narcisus.git ~/Narcisus
cd ~/Narcisus
./install.sh
```

The installer is interactive and asks before every step. It never runs as
root (it calls `sudo` only where needed).

1. **Backs up** `~/.config/niri`, `~/.config/narcisus`, the PipeWire EQ file,
   `hypridle.conf` and `/etc/pam.d/narcisus-face` to
   `~/.config/narcisus-backup-YYYYMMDD_HHMMSS/` (with a `RESTORE.txt`).
2. Makes sure the repo is reachable as `~/Narcisus` (every bind uses that path).
3. Installs packages from the Arch repos and the AUR (`paru` or `yay`; offers
   to bootstrap `paru-bin` if you have neither).
4. Creates `~/.config/narcisus/{gifs,greeting}`, `~/Pictures/Camera`,
   `~/Pictures/Screenshots`, `~/.config/walls`; copies `config/settings.example.json`
   to `~/.config/narcisus/settings.json` (never overwrites yours).
5. Links `niri/narcisus.kdl` into `~/.config/niri/` and adds
   `include "narcisus.kdl"` and the autostart line to your `config.kdl`
   (or installs `niri/config.example.kdl` if you have none), then runs
   `niri validate`.
6. Installs the PipeWire EQ module and (optionally) the hypridle rules.
7. Optionally writes `/etc/pam.d/narcisus-face` for Face Unlock.
8. Reloads niri and starts `qs -p ~/Narcisus`.

Options:

| Flag | Meaning |
|---|---|
| `-y`, `--yes` | accept the default answer to every question |
| `-n`, `--dry-run` | print what would happen, change nothing |
| `--no-packages` | skip package installation |
| `--face` / `--no-face` | install howdy and set up Face Unlock / never ask |
| `-h`, `--help` | help |

Add a monitor (`output "..." { ... }`) and your keyboard layout to
`~/.config/niri/config.kdl`; they are machine specific and not part of this repo.
Put wallpapers in `~/.config/walls`, then press `Mod+O`.

## Dependencies

| Group | Packages |
|---|---|
| Core | `niri` `quickshell` `qt6-multimedia` `qt6-multimedia-ffmpeg` `v4l-utils` `grim` `slurp` `satty` `wl-clipboard` `sound-theme-freedesktop` `libnotify` `mako` `matugen-bin` `kitty` |
| Recommended | `python` `imagemagick` `curl` `pipewire` `pipewire-pulse` `wireplumber` `brightnessctl` `playerctl` `networkmanager` `bluez-utils` `upower` `hypridle` `hyprsunset` `swayosd` `awww` `cliphist` `ttf-firacode-nerd` `xdg-utils` `tuned` |
| Extras (default binds) | `tofi` `yazi` `hyprlock` |
| Camera AR (optional) | `python-opencv` `python-numpy` `python-mediapipe` |
| Face Unlock (optional) | `howdy-git` (override with `HOWDY_PKG=howdy`) |

`firefox` is bound to `Mod+B`; change it in `niri/narcisus.kdl` if you use another browser.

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
scripts/            screenshot, wallpaper, palette, EQ, greeting, toggles, camera FX
niri/               narcisus.kdl (binds + rules), config.example.kdl (base config)
pipewire/           narcisus-eq.conf (flat default; eq-apply.py rewrites the live copy)
hypr/               hypridle.conf
```

Personal state (settings, notes, pet, colours, clipboard, GIFs) lives in
`~/.config/narcisus`, outside the repo. `.gitignore` also blocks face data,
keys, caches and backups as a safety net.

## IPC

```sh
qs -p ~/Narcisus ipc call island dashboard
qs -p ~/Narcisus ipc call launcher toggle | clipboard | windows | desk
qs -p ~/Narcisus ipc call media toggle
qs -p ~/Narcisus ipc call camera toggle
qs -p ~/Narcisus ipc call screenshot open | region | window | fullscreen
qs -p ~/Narcisus ipc call settings toggle
qs -p ~/Narcisus ipc call lock lock
```

## Lock screen and Face Unlock

If the shell dies while locked, niri stays locked on purpose. Recover from a
TTY (`Ctrl+Alt+F3`): `pkill niri`, or start another locker on the same display.

Face Unlock uses a separate PAM service, so a failure cannot lock you out of
login or sudo:

```sh
./install.sh --face        # installs howdy, writes /etc/pam.d/narcisus-face
sudo howdy add             # enrol your face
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

Remove the `include "narcisus.kdl"` and `qs -p ~/Narcisus` lines from
`~/.config/niri/config.kdl`, delete `~/.config/niri/narcisus.kdl` and
`~/.config/pipewire/pipewire.conf.d/narcisus-eq.conf`, restart PipeWire. Your
old configs are in `~/.config/narcisus-backup-*/` (see its `RESTORE.txt`).

## Credits

Design ideas from pocket-dots, Tide-island, ChillPill-Shell
and k4 (notch / island / lazy pill-bar patterns), and the saneAspect videos.
The greeting scenes and the camera effect idea are adapted from
[impasto](https://github.com/andreumassanet/impasto).

## License

No license has been chosen yet. Add a `LICENSE` file (for example MIT) before
inviting contributions.
