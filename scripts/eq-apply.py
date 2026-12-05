#!/usr/bin/env python3
"""Narcisus 10-band equalizer for PipeWire (no GUI app needed).

  eq-apply.py apply g1 .. g10   write ~/.config/pipewire/pipewire.conf.d/narcisus-eq.conf
                                and, if the EQ sink already exists, push the gains live
  eq-apply.py enable            make the EQ sink the default output (remembers the old one)
  eq-apply.py disable           give the default output back to the remembered sink

Prints ONE word on stdout: live | restart | enabled | disabled | error: <why>
  restart = the config is written, but PipeWire has to be restarted once to load it:
            systemctl --user restart pipewire pipewire-pulse wireplumber
Gains are dB, clamped to -12..+12.
"""
import json
import os
import re
import subprocess
import sys

HOME = os.path.expanduser("~")
CONF = os.path.join(HOME, ".config/pipewire/pipewire.conf.d/narcisus-eq.conf")
STATE = os.path.join(HOME, ".config/narcisus/eq-prev-sink")
SINK = "effect_input.narcisus_eq"
FREQS = [31, 63, 125, 250, 500, 1000, 2000, 4000, 8000, 16000]
KINDS = ["lowshelf"] + ["peaking"] * 8 + ["highshelf"]


def run(*cmd):
    return subprocess.run(cmd, capture_output=True, text=True, timeout=8)


def node_id(name):
    try:
        data = json.loads(run("pw-dump").stdout)
    except (ValueError, OSError, subprocess.SubprocessError):
        return None
    for o in data:
        if o.get("type") != "PipeWire:Interface:Node":
            continue
        if o.get("info", {}).get("props", {}).get("node.name") == name:
            return o["id"]
    return None


def saved_target():
    try:
        return open(STATE).read().strip()
    except OSError:
        return ""


def conf(gains, target):
    # The EQ output is pinned to the real device, so it can never end up unlinked
    # (silence) or looped into its own sink.
    pin = '                target.object = "%s"\n' % target if target else ""
    nodes = ""
    for i, (f, kind, g) in enumerate(zip(FREQS, KINDS, gains), 1):
        q = 1.0 if kind != "peaking" else 1.4
        nodes += (
            "                    { type = builtin name = eq_band_%d label = bq_%s "
            'control = { "Freq" = %.1f "Q" = %.1f "Gain" = %.1f } }\n' % (i, kind, float(f), q, g)
        )
    # Explicit series chain: eq_band_1 -> eq_band_2 -> ... -> eq_band_10.
    links = "".join(
        '                    { output = "eq_band_%d:Out" input = "eq_band_%d:In" }\n' % (i, i + 1)
        for i in range(1, len(FREQS))
    )
    return (
        "# Written by Narcisus (scripts/eq-apply.py). Edits are overwritten.\n"
        "context.modules = [\n"
        "    {   name = libpipewire-module-filter-chain\n"
        "        args = {\n"
        '            node.description = "Narcisus EQ"\n'
        '            media.name = "Narcisus EQ"\n'
        "            filter.graph = {\n"
        "                nodes = [\n" + nodes + "                ]\n"
        "                links = [\n" + links + "                ]\n"
        '                inputs = [ "eq_band_1:In" ]\n'
        '                outputs = [ "eq_band_%d:Out" ]\n' % len(FREQS) +
        "            }\n"
        "            audio.rate = 48000\n"
        "            audio.channels = 2\n"
        "            audio.position = [ FL FR ]\n"
        "            capture.props = {\n"
        '                node.name = "%s"\n'
        "                media.class = Audio/Sink\n"
        "            }\n"
        "            playback.props = {\n"
        '                node.name = "effect_output.narcisus_eq"\n'
        "                node.passive = true\n" + pin +
        "            }\n"
        "        }\n"
        "    }\n"
        "]\n"
    ) % SINK


def parse_gains(args):
    gains = []
    for a in args[:10]:
        try:
            gains.append(max(-12.0, min(12.0, float(a))))
        except ValueError:
            gains.append(0.0)
    return gains + [0.0] * (10 - len(gains))


def apply(args):
    gains = parse_gains(args)
    # Remember the real output (unless the EQ itself is the default right now).
    cur = default_sink_name()
    if cur and cur != SINK:
        os.makedirs(os.path.dirname(STATE), exist_ok=True)
        with open(STATE, "w") as f:
            f.write(cur)
    text = conf(gains, saved_target())
    os.makedirs(os.path.dirname(CONF), exist_ok=True)
    try:
        old = open(CONF).read()
    except OSError:
        old = ""
    if old != text:
        with open(CONF, "w") as f:
            f.write(text)
    nid = node_id(SINK)
    if nid is None:
        return "restart"
    # Anything but the gains differs from what PipeWire loaded (target device,
    # filter layout, rate): the module has to be reloaded.
    def shape(s):
        return re.sub(r'"Gain" = -?[0-9.]+', '"Gain" = _', s)

    if shape(old) != shape(text):
        return "restart"
    params = " ".join('"eq_band_%d:Gain" %.1f' % (i, g) for i, g in enumerate(gains, 1))
    r = run("pw-cli", "s", str(nid), "Props", "{ params = [ %s ] }" % params)
    return "live" if r.returncode == 0 else "error: " + r.stderr.strip()


def default_sink_name():
    out = run("wpctl", "inspect", "@DEFAULT_AUDIO_SINK@").stdout
    m = re.search(r'node\.name = "([^"]+)"', out)
    return m.group(1) if m else None


def enable():
    nid = node_id(SINK)
    if nid is None:
        return "restart"
    cur = default_sink_name()
    if cur and cur != SINK:
        os.makedirs(os.path.dirname(STATE), exist_ok=True)
        with open(STATE, "w") as f:
            f.write(cur)
    r = run("wpctl", "set-default", str(nid))
    # A fresh virtual sink can come up muted or at 0%: start it at 100% (the real
    # device keeps its own level; the volume keys now move the EQ sink).
    run("wpctl", "set-mute", str(nid), "0")
    run("wpctl", "set-volume", str(nid), "1.0")
    return "enabled" if r.returncode == 0 else "error: " + r.stderr.strip()


def disable():
    try:
        prev = open(STATE).read().strip()
    except OSError:
        prev = ""
    nid = node_id(prev) if prev else None
    if nid is None:
        return "error: previous output not found (pick one in your sound settings)"
    r = run("wpctl", "set-default", str(nid))
    return "disabled" if r.returncode == 0 else "error: " + r.stderr.strip()


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    try:
        if cmd == "apply":
            print(apply(sys.argv[2:]))
        elif cmd == "enable":
            print(enable())
        elif cmd == "disable":
            print(disable())
        else:
            print("error: usage: eq-apply.py apply|enable|disable")
    except FileNotFoundError as e:
        print("error: missing tool " + str(e.filename))
    except Exception as e:  # never leave the shell without an answer
        print("error: %s" % e)


main()
