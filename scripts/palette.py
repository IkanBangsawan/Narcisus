#!/usr/bin/env python3
"""Narcisus palette generator: wallpaper -> ~/.config/narcisus/colors.json

    palette.py generate [IMAGE]    IMAGE omitted = wallpaperPath in settings.json

Colours are read with ImageMagick (magick, or convert on ImageMagick 6):
    sudo pacman -S imagemagick

The shell is dark, so only the dark scheme is produced. The output holds the
nine core tokens; services/ShellPalette.qml derives the rest (accentBg, card, ...).
Written atomically (tmp + rename) so the FileView watching it never reads half.

Exit codes: 0 ok, 2 no wallpaper found, 3 ImageMagick could not read the image.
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


def extract(path):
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


def current_wallpaper():
    try:
        with open(os.path.join(STATE, "settings.json")) as f:
            p = json.load(f).get("wallpaperPath", "")
    except (OSError, ValueError, AttributeError):
        return None
    return p if p and os.path.isfile(p) else None


def generate(path):
    path = path or current_wallpaper()
    if not path or not os.path.isfile(path):
        print("palette.py: no wallpaper found", file=sys.stderr)
        return 2
    pal = extract(path)
    if not pal:
        print("palette.py: ImageMagick could not read the image", file=sys.stderr)
        return 3
    pal["source"] = "imagemagick"
    pal["wallpaper"] = path
    os.makedirs(STATE, exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=STATE, prefix=".colors-")
    with os.fdopen(fd, "w") as f:
        json.dump(pal, f, indent=2)
    os.replace(tmp, OUT)
    print(f"palette.py: imagemagick -> {OUT}", file=sys.stderr)
    return 0


if __name__ == "__main__":
    if len(sys.argv) >= 2 and sys.argv[1] == "generate":
        sys.exit(generate(sys.argv[2] if len(sys.argv) > 2 else ""))
    print(__doc__)
    sys.exit(1)
