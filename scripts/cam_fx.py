#!/usr/bin/env python3

# AR camera effects for Narcisus (layer 2 of modules/island/Camera.qml).
#
# On-demand helper, never a daemon: Camera.qml starts it ONLY while an AR effect
# is selected and the Camera tab is on screen, and kills it the moment you pick
# a plain (GPU) effect, switch tab, or the island folds. Nothing of it stays in
# RAM after that. It also quits by itself when the shell goes away (stdin closes
# or the parent pid changes) and removes its frame files on the way out.
#
# Idea from impasto's scripts/camera.py (landmark effects, person mask, centre
# stage), without its v4l2loopback virtual camera: this one opens the webcam
# itself, draws on the frames with OpenCV, and hands them to QML as a JPEG in
# $XDG_RUNTIME_DIR/narcisus-camfx/frame.jpg (tmpfs, atomically replaced).
#
#   cam_fx.py check                  JSON: {"ok": bool, "missing": [...]}
#   cam_fx.py run [options]          the helper itself (started by Camera.qml)
#
# stdout (one line each):
#   F <n> <faces>                    a new frame is in frame.jpg
#   {"saved": "<path>"}              answer to the snap command
#   {"snap_error": "<text>"}
#   {"error": "<code>", "msg": "<friendly text>"}   then it exits non-zero
# stdin (one JSON object per line):
#   {"cmd": "effect",  "id": "crown"}
#   {"cmd": "palette", "accent": "#2f6bf0", "gold": "#f0b44c"}
#   {"cmd": "snap",    "path": "/home/me/Pictures/Camera/Camera_x.jpg"}
#
# Effects: blur stage shades crown sparkle ears halo
# Needs python-opencv, python-numpy and mediapipe (see README / Camera.qml notes).
# MediaPipe versions that still bundle the legacy "solutions" models need
# nothing else; newer ones need two model files in
# ~/.local/share/narcisus/camfx/models/ (face_landmarker.task, selfie_segmenter.tflite).

import argparse
import importlib.util
import json
import math
import os
import queue
import signal
import sys
import threading
import time
from pathlib import Path

try:
    import cv2
    import numpy as np
except ImportError:          # `check` has to work without them
    cv2 = np = None

W, H = 960, 540            # what is drawn, shown and saved (16:9, like the preview)
TW, TH = 384, 216          # what the trackers look at
FPS_CAP = 24

MODELS = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share") / "narcisus/camfx/models"
MODEL_FILES = ("face_landmarker.task", "selfie_segmenter.tflite")

NEEDS_FACE = {"stage", "shades", "crown", "sparkle", "ears", "halo"}
NEEDS_PERSON = {"blur", "sparkle"}
KNOWN = NEEDS_FACE | NEEDS_PERSON


def say(**fields):
    print(json.dumps(fields), flush=True)


def parse_colour(value, fallback):
    try:
        value = value.lstrip("#")[-6:]
        return tuple(int(value[i:i + 2], 16) for i in (0, 2, 4))
    except (AttributeError, ValueError):
        return fallback


def bgr(rgb):
    return (int(rgb[2]), int(rgb[1]), int(rgb[0]))


def shade(rgb, k):
    return tuple(int(max(0, min(255, c * k))) for c in rgb)


# ── check ───────────────────────────────────────────────────────────────────

def check():
    """Cheap on purpose: find_spec does not import anything."""
    names = {"cv2": "python-opencv", "numpy": "python-numpy", "mediapipe": "mediapipe"}
    missing = [pkg for mod, pkg in names.items() if importlib.util.find_spec(mod) is None]
    say(ok=not missing, missing=missing)


# ── camera ──────────────────────────────────────────────────────────────────

def pick_device(path, name, nth):
    """The /dev/videoN to open: the one Qt reported, else the nth capture node
    with that name (sysfs `index` 0 skips the metadata nodes), else the first."""
    if path and os.path.exists(path):
        return path
    base = Path("/sys/class/video4linux")
    nodes = []
    try:
        entries = sorted(base.iterdir(), key=lambda p: int(p.name[5:] or 0))
    except OSError:
        return None
    for node in entries:
        try:
            if (node / "index").read_text().strip() != "0":
                continue
            nodes.append((f"/dev/{node.name}", (node / "name").read_text().strip()))
        except OSError:
            continue
    named = [p for p, n in nodes if name and n == name]
    if named:
        return named[min(nth, len(named) - 1)]
    return nodes[0][0] if nodes else None


def fit(frame):
    """Crop to 16:9 from the middle (what the preview's PreserveAspectCrop does), then scale."""
    h, w = frame.shape[:2]
    target = W / H
    if w / h > target + 0.01:
        nw = int(h * target)
        x = (w - nw) // 2
        frame = frame[:, x:x + nw]
    elif w / h < target - 0.01:
        nh = int(w / target)
        y = (h - nh) // 2
        frame = frame[y:y + nh]
    if frame.shape[1] != W or frame.shape[0] != H:
        frame = cv2.resize(np.ascontiguousarray(frame), (W, H), interpolation=cv2.INTER_AREA)
    return frame


# ── trackers ────────────────────────────────────────────────────────────────

class Tracker:
    """Face landmarks (468 points, normalised) and a person mask, from MediaPipe.

    Uses the legacy `mp.solutions` models when this MediaPipe still ships them
    (nothing to download); otherwise the Tasks API with the two model files."""

    def __init__(self, mp):
        self.mp = mp
        solutions = getattr(mp, "solutions", None)
        self.legacy = bool(solutions and hasattr(solutions, "face_mesh")
                           and hasattr(solutions, "selfie_segmentation"))
        if not self.legacy:
            absent = [f for f in MODEL_FILES if not (MODELS / f).is_file()]
            if absent:
                raise RuntimeError(
                    "This MediaPipe has no bundled models. Put " + " and ".join(absent)
                    + " in ~/.local/share/narcisus/camfx/models/ (see the install notes).")
        self._mesh = self._seg = None
        self._stamp = 0

    def _ts(self):
        self._stamp = max(self._stamp + 1, int(time.monotonic() * 1000))
        return self._stamp

    def face(self, rgb):
        mp = self.mp
        if self.legacy:
            if self._mesh is None:
                self._mesh = mp.solutions.face_mesh.FaceMesh(
                    max_num_faces=1, refine_landmarks=False,
                    min_detection_confidence=0.5, min_tracking_confidence=0.5)
            rgb.flags.writeable = False
            found = self._mesh.process(rgb).multi_face_landmarks
            if not found:
                return None
            return np.array([(p.x, p.y) for p in found[0].landmark], np.float32)
        if self._mesh is None:
            from mediapipe.tasks.python import BaseOptions, vision
            self._mesh = vision.FaceLandmarker.create_from_options(vision.FaceLandmarkerOptions(
                base_options=BaseOptions(model_asset_path=str(MODELS / "face_landmarker.task")),
                running_mode=vision.RunningMode.VIDEO, num_faces=1))
        image = mp.Image(image_format=mp.ImageFormat.SRGB, data=rgb)
        found = self._mesh.detect_for_video(image, self._ts()).face_landmarks
        if not found:
            return None
        return np.array([(p.x, p.y) for p in found[0]][:468], np.float32)

    def person(self, rgb):
        mp = self.mp
        if self.legacy:
            if self._seg is None:
                self._seg = mp.solutions.selfie_segmentation.SelfieSegmentation(model_selection=0)
            rgb.flags.writeable = False
            mask = self._seg.process(rgb).segmentation_mask
            return None if mask is None else np.asarray(mask, np.float32)
        if self._seg is None:
            from mediapipe.tasks.python import BaseOptions, vision
            self._seg = vision.ImageSegmenter.create_from_options(vision.ImageSegmenterOptions(
                base_options=BaseOptions(model_asset_path=str(MODELS / "selfie_segmenter.tflite")),
                running_mode=vision.RunningMode.VIDEO,
                output_confidence_masks=True, output_category_mask=False))
        image = mp.Image(image_format=mp.ImageFormat.SRGB, data=rgb)
        masks = self._seg.segment_for_video(image, self._ts()).confidence_masks
        return np.array(masks[0].numpy_view(), np.float32) if masks else None


# ── head geometry (2-D, from the landmarks) ─────────────────────────────────
# Everything is placed in the head's own axes, so it rolls and leans with it:
#   up    : chin -> forehead, unit vector in the image
#   right : up turned a quarter, so (1, 0) when the head is upright
#   fw/fh : face width / height in pixels, the unit every mark is sized in

def basis(P):
    top, chin = P[10], P[152]
    up = top - chin
    fh = float(np.hypot(up[0], up[1])) or 1.0
    up = (up / fh).astype(np.float32)
    right = np.array([-up[1], up[0]], np.float32)
    fw = float(np.hypot(*(P[454] - P[234]))) or 1.0
    return top, up, right, fw, fh


def place(o, right, up, points):
    return [o + right * x + up * y for x, y in points]


def ints(points):
    return np.round(np.array(points, np.float32)).astype(np.int32)


def fill(img, points, colour):
    cv2.fillPoly(img, [ints(points)], colour, cv2.LINE_AA)


def stroke(img, points, colour, thickness, closed=False):
    cv2.polylines(img, [ints(points)], closed, colour, max(1, int(thickness)), cv2.LINE_AA)


# ── effects ─────────────────────────────────────────────────────────────────

def shades(img, P, accent):
    top, up, right, fw, fh = basis(P)
    a, b = P[33], P[263]                       # outer eye corners
    span = float(np.hypot(*(b - a))) or 1.0
    axis = ((b - a) / span).astype(np.float32)  # along the eye line: follows the tilt
    down = np.array([-axis[1], axis[0]], np.float32)
    left_eye = P[[33, 133, 159, 145]].mean(0)
    right_eye = P[[362, 263, 386, 374]].mean(0)
    ha, hb = span * 0.235, span * 0.165         # lens half width / half height
    thick = max(2, span * 0.03)
    frame_colour, lens_colour = (24, 22, 22), (30, 26, 26)
    glare = tuple(int(min(255, 0.55 * c + 55)) for c in bgr(accent))

    # a squarish lens: a superellipse
    angles = np.linspace(0, 2 * math.pi, 40, endpoint=False)
    sx = np.sign(np.cos(angles)) * np.abs(np.cos(angles)) ** 0.78 * ha
    sy = np.sign(np.sin(angles)) * np.abs(np.sin(angles)) ** 0.78 * hb

    # temple arms first, so the lenses sit over them
    stroke(img, [left_eye - axis * ha - down * hb * 0.25, P[234]], frame_colour, thick)
    stroke(img, [right_eye + axis * ha - down * hb * 0.25, P[454]], frame_colour, thick)

    for centre in (left_eye, right_eye):
        ring = [centre + axis * x + down * y for x, y in zip(sx, sy)]
        fill(img, ring, lens_colour)
        stroke(img, ring, frame_colour, thick, closed=True)
        # a soft streak of light across the upper corner
        stroke(img, [centre - axis * ha * 0.55 - down * hb * 0.15,
                     centre - axis * ha * 0.15 - down * hb * 0.60], glare, max(1, thick * 0.55))

    bridge = [left_eye + axis * ha * 0.92 - down * hb * 0.35,
              (left_eye + right_eye) / 2 - down * hb * 0.55,
              right_eye - axis * ha * 0.92 - down * hb * 0.35]
    stroke(img, bridge, frame_colour, thick)


def crown(img, P, gold, accent):
    top, up, right, fw, fh = basis(P)
    w = fw * 0.96
    base = top + up * (fh * 0.05)               # sits on the hair, not on the forehead
    band, spike = fh * 0.14, fh * 0.24
    n = 5
    outline = [(-w / 2, 0), (-w / 2, band)]
    peaks = []
    for k in range(n):
        px = -w / 2 + w * (k + 0.5) / n
        py = band + spike * (1.18 if k == n // 2 else 1.0)
        peaks.append((px, py))
        outline.append((px, py))
        outline.append((-w / 2 + w * (k + 1) / n, band + (0 if k == n - 1 else spike * 0.12)))
    outline.append((w / 2, 0))
    body, edge, light = bgr(gold), bgr(shade(gold, 0.55)), bgr(tuple(min(255, int(c * 1.1 + 40)) for c in gold))

    fill(img, place(base, right, up, outline), body)
    stroke(img, place(base, right, up, outline), edge, max(2, fh * 0.012), closed=True)
    stroke(img, place(base, right, up, [(-w / 2, band), (w / 2, band)]), edge, max(1, fh * 0.008))
    stroke(img, place(base, right, up, [(-w / 2 + w * 0.05, band * 0.78), (-w / 2 + w * 0.30, band * 0.78)]),
           light, max(1, fh * 0.01))
    jewels = (bgr((239, 90, 90)), bgr(accent))
    for k in range(n):
        jx = -w / 2 + w * (k + 0.5) / n
        c = place(base, right, up, [(jx, band * 0.5)])[0]
        cv2.circle(img, (int(c[0]), int(c[1])), max(2, int(fh * 0.04)), jewels[k % 2], -1, cv2.LINE_AA)
        cv2.circle(img, (int(c[0] - fh * 0.012), int(c[1] - fh * 0.012)), max(1, int(fh * 0.012)),
                   (255, 255, 255), -1, cv2.LINE_AA)
    for px, py in peaks:
        c = place(base, right, up, [(px, py)])[0]
        cv2.circle(img, (int(c[0]), int(c[1])), max(2, int(fh * 0.028)), (245, 245, 250), -1, cv2.LINE_AA)


def ears(img, P, accent):
    top, up, right, fw, fh = basis(P)
    fur, edge = (30, 28, 34), (14, 13, 16)
    pink = tuple(int(min(255, 0.5 * c + 110)) for c in bgr(accent))
    for s in (-1, 1):
        outer = place(top, right, up, [(s * 0.12 * fw, -0.01 * fh), (s * 0.47 * fw, -0.06 * fh),
                                      (s * 0.40 * fw, 0.36 * fh)])
        centre = sum(outer) / 3
        inner = [centre + (v - centre) * 0.55 - up * fh * 0.03 for v in outer]
        fill(img, outer, fur)
        stroke(img, outer, edge, max(2, fh * 0.012), closed=True)
        fill(img, inner, pink)


def halo(img, P, gold, t):
    top, up, right, fw, fh = basis(P)
    centre = top + up * (fh * 0.30 + math.sin(t * 2.0) * fh * 0.012)   # hovers, bobs
    ax, ay = int(fw * 0.32), max(3, int(fw * 0.075))
    angle = math.degrees(math.atan2(right[1], right[0]))
    thick = max(3, int(fw * 0.035))
    reach = int(ax * 1.7)
    x0, y0 = max(0, int(centre[0]) - reach), max(0, int(centre[1]) - reach)
    x1, y1 = min(W, int(centre[0]) + reach), min(H, int(centre[1]) + reach)
    if x1 - x0 > 4 and y1 - y0 > 4:
        glow = np.zeros((y1 - y0, x1 - x0, 3), np.uint8)
        local = (int(centre[0]) - x0, int(centre[1]) - y0)
        cv2.ellipse(glow, local, (ax, ay), angle, 0, 360, bgr(gold), thick * 2, cv2.LINE_AA)
        k = (thick * 3) | 1
        glow = cv2.GaussianBlur(glow, (k, k), 0)
        img[y0:y1, x0:x1] = cv2.add(img[y0:y1, x0:x1], glow)
    c = (int(centre[0]), int(centre[1]))
    cv2.ellipse(img, c, (ax, ay), angle, 0, 360, bgr(gold), thick, cv2.LINE_AA)
    cv2.ellipse(img, c, (ax, ay), angle, 0, 360, (225, 245, 255), max(1, thick // 3), cv2.LINE_AA)


def star(layer, alpha, centre, radius, colour):
    points = []
    for k in range(8):
        r = radius if k % 2 == 0 else radius * 0.26
        a = math.pi / 4 * k - math.pi / 2
        points.append((centre[0] + r * math.cos(a), centre[1] + r * math.sin(a)))
    pts = ints(points)
    cv2.fillPoly(layer, [pts], colour, cv2.LINE_AA)
    cv2.fillPoly(alpha, [pts], 255, cv2.LINE_AA)
    cv2.circle(layer, (int(centre[0]), int(centre[1])), max(1, int(radius * 0.22)), (255, 255, 255), -1, cv2.LINE_AA)


def blend(img, layer, alpha, box, hidden=None):
    """Lay `layer` on img inside `box`, where `alpha` says and the head (`hidden`) does not."""
    x0, y0, x1, y1 = box
    a = alpha.astype(np.float32) / 255.0
    if hidden is not None:
        a *= 1.0 - hidden[y0:y1, x0:x1]
    a = a[..., None]
    roi = img[y0:y1, x0:x1].astype(np.float32)
    img[y0:y1, x0:x1] = (roi * (1 - a) + layer.astype(np.float32) * a).astype(np.uint8)


def sparkle(img, P, gold, accent, t, person):
    """Stars orbiting the head; the half of the orbit behind it is hidden by it."""
    top, up, right, fw, fh = basis(P)
    centre = (P[10] + P[152]) / 2 + up * fh * 0.05
    reach_x, reach_y = fw * 1.0, fh * 0.75
    x0, y0 = max(0, int(centre[0] - reach_x)), max(0, int(centre[1] - reach_y))
    x1, y1 = min(W, int(centre[0] + reach_x)), min(H, int(centre[1] + reach_y))
    if x1 - x0 < 8 or y1 - y0 < 8:
        return
    box = (x0, y0, x1, y1)
    size = (y1 - y0, x1 - x0)
    back = [np.zeros(size + (3,), np.uint8), np.zeros(size, np.uint8)]
    front = [np.zeros(size + (3,), np.uint8), np.zeros(size, np.uint8)]
    colours = (bgr(gold), (235, 250, 255), bgr(accent))
    count = 11
    for k in range(count):
        theta = 2 * math.pi * k / count + t * 0.8
        depth = math.sin(theta)                       # < 0: behind the head
        pos = centre + right * (math.cos(theta) * fw * 0.78) \
            + up * (fh * 0.30 * math.sin(k * 1.7) + fh * 0.12 * depth)
        twinkle = 0.5 + 0.5 * math.sin(t * 4 + k * 1.9)
        radius = fh * (0.045 + 0.05 * twinkle) * (1.0 + 0.25 * depth)
        target = front if depth >= 0 else back
        star(target[0], target[1], (pos[0] - x0, pos[1] - y0), radius, colours[k % 3])

    hidden = person
    if hidden is None:                                # no mask: the head's outline will do
        mask = np.zeros((H, W), np.uint8)
        cv2.fillConvexPoly(mask, cv2.convexHull(ints(P)), 255)
        cv2.ellipse(mask, (int(top[0]), int(top[1])), (int(fw * 0.5), int(fh * 0.3)),
                    math.degrees(math.atan2(right[1], right[0])), 180, 360, 255, -1)
        hidden = cv2.GaussianBlur(mask, (0, 0), 3).astype(np.float32) / 255.0
    blend(img, back[0], back[1], box, hidden)
    blend(img, front[0], front[1], box)


def background_blur(img, mask):
    far = cv2.resize(cv2.GaussianBlur(cv2.resize(img, (W // 4, H // 4), interpolation=cv2.INTER_AREA),
                                      (0, 0), 5), (W, H), interpolation=cv2.INTER_LINEAR)
    return cv2.blendLinear(img, far, mask, 1.0 - mask)


def follow(img, P, box):
    """Centre stage: a crop that follows the face, eased so it never jumps."""
    if P is not None:
        (x0, y0), (x1, y1) = P.min(0), P.max(0)
        cx, cy, zoom = (x0 + x1) / 2, (y0 + y1) / 2, 1.5
    else:
        cx, cy, zoom = W / 2, H / 2, 1.0
    for i, goal in enumerate((cx, cy, zoom)):
        box[i] += (goal - box[i]) * 0.1
    w, h = W / box[2], H / box[2]
    x = min(max(box[0] - w / 2, 0), W - w)
    y = min(max(box[1] - h / 2, 0), H - h)
    if box[2] < 1.01:
        return img
    return cv2.resize(img[int(y):int(y + h), int(x):int(x + w)], (W, H), interpolation=cv2.INTER_LINEAR)


# ── run ─────────────────────────────────────────────────────────────────────

def run(a):
    if cv2 is None or np is None:
        say(error="deps", msg="OpenCV or NumPy is missing.")
        return 3
    try:
        import mediapipe as mp
    except Exception:
        say(error="deps", msg="MediaPipe is missing.")
        return 3
    try:
        tracker = Tracker(mp)
    except RuntimeError as error:
        say(error="models", msg=str(error))
        return 4

    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    device = pick_device(a.path, a.name, a.nth)
    if not device:
        say(error="no_camera", msg="No camera found.")
        return 5
    cap = cv2.VideoCapture(device, cv2.CAP_V4L2)
    cap.set(cv2.CAP_PROP_FOURCC, cv2.VideoWriter_fourcc(*"MJPG"))
    cap.set(cv2.CAP_PROP_FRAME_WIDTH, 1280)
    cap.set(cv2.CAP_PROP_FRAME_HEIGHT, 720)
    cap.set(cv2.CAP_PROP_BUFFERSIZE, 1)
    if not cap.isOpened():
        say(error="busy", msg="The camera could not be opened. Another app may be using it.")
        return 6

    stop = threading.Event()
    signal.signal(signal.SIGTERM, lambda *_: stop.set())
    signal.signal(signal.SIGINT, lambda *_: stop.set())
    parent = os.getppid()
    commands = queue.Queue()

    def listen():
        for line in sys.stdin:
            try:
                commands.put(json.loads(line))
            except ValueError:
                pass
        stop.set()                                   # stdin closed: the shell is gone

    threading.Thread(target=listen, daemon=True).start()

    effect = a.effect if a.effect in KNOWN else "blur"
    accent = parse_colour(a.accent, (47, 107, 240))
    gold = parse_colour(a.gold, (240, 180, 76))
    snap_to = None
    smooth = None          # last face points
    lost = 0
    mask = None            # last person mask
    centre = [W / 2, H / 2, 1.0]
    number = 0
    fails = 0
    last = 0.0
    started = time.monotonic()
    reported = False
    code = 0

    try:
        while not stop.is_set():
            if os.getppid() != parent:
                break
            while True:
                try:
                    cmd = commands.get_nowait()
                except queue.Empty:
                    break
                kind = cmd.get("cmd")
                if kind == "effect" and cmd.get("id") in KNOWN:
                    effect = cmd["id"]
                    smooth, mask, lost = None, None, 0
                    centre[:] = [W / 2, H / 2, 1.0]
                elif kind == "palette":
                    accent = parse_colour(cmd.get("accent"), accent)
                    gold = parse_colour(cmd.get("gold"), gold)
                elif kind == "snap" and cmd.get("path"):
                    snap_to = cmd["path"]

            if not cap.grab():
                fails += 1
                if fails > 60:
                    say(error="read", msg="The camera stopped sending pictures.")
                    code = 7
                    break
                time.sleep(0.02)
                continue
            fails = 0
            now = time.monotonic()
            if now - last < 1.0 / FPS_CAP and snap_to is None:
                continue                              # not decoded: cheap
            ok, raw = cap.retrieve()
            if not ok:
                continue
            last = now
            img = fit(raw)

            faces = 0
            try:
                small = None
                if effect in NEEDS_FACE or effect in NEEDS_PERSON:
                    small = cv2.cvtColor(cv2.resize(img, (TW, TH), interpolation=cv2.INTER_AREA),
                                         cv2.COLOR_BGR2RGB)
                P = None
                if effect in NEEDS_FACE:
                    found = tracker.face(small)
                    if found is not None:
                        faces = 1
                        P = found * np.array([W, H], np.float32)
                        P = P if smooth is None else smooth * 0.45 + P * 0.55
                        smooth, lost = P, 0
                    else:
                        lost += 1                     # hold the last pose for a moment
                        if lost > 8:
                            smooth = None
                        P = smooth
                t = now - started

                if effect == "blur":
                    seen = tracker.person(small)
                    if seen is not None:
                        seen = cv2.GaussianBlur(cv2.resize(seen, (W, H), interpolation=cv2.INTER_LINEAR),
                                                (0, 0), 4)
                        mask = seen if mask is None else mask * 0.5 + seen * 0.5
                        img = background_blur(img, np.clip(mask, 0, 1).astype(np.float32))
                elif effect == "stage":
                    img = follow(img, P, centre)
                elif P is not None:
                    if effect == "shades":
                        shades(img, P, accent)
                    elif effect == "crown":
                        crown(img, P, gold, accent)
                    elif effect == "ears":
                        ears(img, P, accent)
                    elif effect == "halo":
                        halo(img, P, gold, t)
                    elif effect == "sparkle":
                        if number % 2 == 0 or mask is None:
                            seen = tracker.person(small)
                            if seen is not None:
                                mask = cv2.resize(seen, (W, H), interpolation=cv2.INTER_LINEAR)
                        sparkle(img, P, gold, accent, t, mask)
            except Exception as error:                # one bad frame must not end the camera
                if not reported:
                    sys.stderr.write(f"cam_fx: {effect}: {error}\n")
                    reported = True

            done, buf = cv2.imencode(".jpg", img, [cv2.IMWRITE_JPEG_QUALITY, 82])
            if done:
                part = out / "frame.part"
                part.write_bytes(buf.tobytes())
                os.replace(part, out / "frame.jpg")
                number += 1
                print(f"F {number} {faces}", flush=True)

            if snap_to:
                target, snap_to = snap_to, None
                try:
                    if cv2.imwrite(target, img, [cv2.IMWRITE_JPEG_QUALITY, 95]):
                        say(saved=target)
                    else:
                        say(snap_error="Could not save the photo")
                except Exception as error:
                    say(snap_error=str(error))
    finally:
        cap.release()
        for name in ("frame.jpg", "frame.part"):
            try:
                (out / name).unlink()
            except OSError:
                pass
        try:
            out.rmdir()
        except OSError:
            pass
    return code


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="verb", required=True)
    sub.add_parser("check")
    r = sub.add_parser("run")
    r.add_argument("--effect", default="blur")
    r.add_argument("--out", default=str(Path(os.environ.get("XDG_RUNTIME_DIR") or "/tmp") / "narcisus-camfx"))
    r.add_argument("--path", default="")
    r.add_argument("--name", default="")
    r.add_argument("--nth", type=int, default=0)
    r.add_argument("--accent", default="#2f6bf0")
    r.add_argument("--gold", default="#f0b44c")
    args = parser.parse_args()
    if args.verb == "check":
        check()
        return 0
    return run(args)


if __name__ == "__main__":
    sys.exit(main())
