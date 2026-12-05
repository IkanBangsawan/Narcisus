#!/usr/bin/env python3
"""Narcisus palette generator: wallpaper -> ~/.config/narcisus/colors.json

    palette.py generate [IMAGE]    IMAGE omitted = the wallpaper that is on screen

Backends, first one that works wins (force one with NARCISUS_PALETTE=
matugen | wal | builtin):
    matugen   Material You neutrals + primary  (yay -S matugen-bin)
    wal       pywal's colour extraction         (sudo pacman -S python-pywal)
    builtin   ImageMagick + the code below      (no extra package, magick is
                                                 already needed by greeting.py)

The shell is dark, so only the dark scheme is produced. The output holds the
nine core tokens; services/Palette.qml derives the rest (accentBg, card, ...).
Written atomically (tmp + rename) so the FileView watching it never reads half.

Exit codes: 0 ok, 2 no wallpaper found, 3 no backend could read the image.
"""
import colorsys
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

HOME = os.path.expanduser("~")
STATE = os.path.join(HOME, ".config", "narcisus")
OUT = os.path.join(STATE, "colors.json")


def run(cmd, timeout=30):
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
    except (OSError, subprocess.TimeoutExpired):
        return None
    return r if r.returncode == 0 else None


def to_hex(r, g, b):
    return "#%02x%02x%02x" % tuple(max(0, min(255, round(v * 255))) for v in (r, g, b))


def parse(h):
    h = h.lstrip("#")[:6]
    return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))


def hsl(h, s, l):
    r, g, b = colorsys.hls_to_rgb(h % 1.0, max(0, min(1, l)), max(0, min(1, s)))
    return to_hex(r, g, b)


def to_hsl(hexs):
    r, g, b = parse(hexs)
    h, l, s = colorsys.rgb_to_hls(r, g, b)
    return h, s, l


def derive(hue, tint, accent_hex):
    """Dark neutrals tinted with `hue`, plus an accent white text can sit on."""
    t = max(0.06, min(0.30, tint))
    ah, as_, al = to_hsl(accent_hex)
    as_ = max(as_, 0.45)
    al = max(0.42, min(0.62, al))
    return {
        "bg": hsl(hue, t * 0.8, 0.055),
        "surface": hsl(hue, t * 0.8, 0.09),
        "surfaceHi": hsl(hue, t * 0.75, 0.14),
        "border": hsl(hue, t * 0.7, 0.13),
        "text": hsl(hue, 0.12, 0.92),
        "textDim": hsl(hue, 0.06, 0.62),
        "textMuted": hsl(hue, 0.08, 0.28),
        "accent": hsl(ah, as_, al),
        "accentText": hsl(ah, max(as_, 0.6), 0.74),
    }


def from_matugen(path):
    if not shutil.which("matugen"):
        return None
    r = run(["matugen", "image", path, "-j", "hex", "-m", "dark", "--dry-run"]) \
        or run(["matugen", "image", path, "-j", "hex", "-m", "dark"])
    if not r:
        return None
    try:
        colors = json.loads(r.stdout)["colors"]
    except (ValueError, KeyError):
        return None
    # matugen 2.x: colors.dark.<role>   matugen 3.x: colors.<role>.dark
    if isinstance(colors.get("dark"), dict):
        d = colors["dark"]
    else:
        d = {k: v.get("dark") for k, v in colors.items() if isinstance(v, dict)}
    primary = d.get("primary")
    if not primary:
        return None
    ph, ps, _ = to_hsl(primary)
    pal = derive(ph, ps * 0.35, primary)
    for key, role in (("bg", "surface"), ("surface", "surface_container"),
                      ("surfaceHi", "surface_container_high"),
                      ("border", "surface_container_highest"),
                      ("text", "on_surface"), ("textDim", "on_surface_variant"),
                      ("textMuted", "outline_variant")):
        if d.get(role):
            pal[key] = d[role]
    pal["accentText"] = primary
    return pal


def from_wal(path):
    if not shutil.which("wal"):
        return None
    # -n no wallpaper, -s no terminal colours, -t no tty, -e no reload, -q quiet
    if not run(["wal", "-i", path, "-n", "-s", "-t", "-e", "-q"], timeout=60):
        return None
    try:
        with open(os.path.join(HOME, ".cache", "wal", "colors.json")) as f:
            j = json.load(f)
        bg = j["special"]["background"]
        accent = j["colors"]["color4"]
    except (OSError, ValueError, KeyError):
        return None
    bh, bs, _ = to_hsl(bg)
    return derive(bh, bs, accent)


def from_builtin(path):
    tool = shutil.which("magick") or shutil.which("convert")
    if not tool:
        return None
    r = run([tool, path + "[0]", "-resize", "64x64!", "-depth", "8", "txt:-"])
    if not r:
        return None
    buckets = {}     # hue bucket -> [weight, best pixel weight, best pixel hex]
    sat_sum = n = 0
    for m in re.finditer(r"#([0-9A-Fa-f]{6})", r.stdout):
        hx = "#" + m.group(1)
        h, s, l = to_hsl(hx)
        w = s * (1 - abs(2 * l - 1))          # vivid, not too dark / light
        sat_sum += s
        n += 1
        b = buckets.setdefault(int(h * 24) % 24, [0.0, 0.0, hx])
        b[0] += w
        if w > b[1]:
            b[1], b[2] = w, hx
    if not n:
        return None
    best = max(buckets.values(), key=lambda b: b[0])
    if best[0] / n < 0.03:                    # (nearly) grey wallpaper
        return derive(0.62, 0.06, "#2f6bf0")
    h, _, _ = to_hsl(best[2])
    return derive(h, sat_sum / n, best[2])


BACKENDS = {"matugen": from_matugen, "wal": from_wal, "builtin": from_builtin}


def current_wallpaper():
    for tool in ("awww", "swww"):
        if shutil.which(tool):
            r = run([tool, "query"], timeout=5)
            m = r and re.search(r"image: (.+)", r.stdout)
            if m and os.path.isfile(m.group(1).strip()):
                return m.group(1).strip()
    try:   # written by wallpaper.sh (also covers swaybg, which can't be queried)
        with open(os.path.join(STATE, "wallpaper")) as f:
            p = f.read().strip()
        return p if os.path.isfile(p) else None
    except OSError:
        return None


def generate(path):
    path = path or current_wallpaper()
    if not path or not os.path.isfile(path):
        print("palette.py: no wallpaper found", file=sys.stderr)
        return 2
    forced = os.environ.get("NARCISUS_PALETTE")
    order = [forced] if forced in BACKENDS else ["matugen", "wal", "builtin"]
    for name in order:
        pal = BACKENDS[name](path)
        if pal:
            pal["source"] = name
            pal["wallpaper"] = path
            os.makedirs(STATE, exist_ok=True)
            fd, tmp = tempfile.mkstemp(dir=STATE, prefix=".colors-")
            with os.fdopen(fd, "w") as f:
                json.dump(pal, f, indent=2)
            os.replace(tmp, OUT)
            print(f"palette.py: {name} -> {OUT}", file=sys.stderr)
            return 0
    print("palette.py: no backend could read the image", file=sys.stderr)
    return 3


if __name__ == "__main__":
    if len(sys.argv) >= 2 and sys.argv[1] == "generate":
        sys.exit(generate(sys.argv[2] if len(sys.argv) > 2 else ""))
    print(__doc__)
    sys.exit(1)
