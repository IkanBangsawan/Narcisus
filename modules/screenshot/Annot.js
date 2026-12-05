.pragma library

// Annotation painting for the screenshot overlay (ShotOverlay.qml).
// Pure functions on a Canvas 2D context, in LOGICAL px of the frozen frame.
// The same code paints the on-screen layer and the export copy, so what you see
// is exactly what is copied / saved.
//
// Shapes:
//   { type: "brush", color, width, pts: [{x, y}, ...] }
//   { type: "arrow", color, width, x1, y1, x2, y2 }
//   { type: "rect",  color, width, x1, y1, x2, y2 }
//   { type: "text",  color, size, x, y, text }
//   { type: "blur" | "pixel", x, y, w, h }   (drawn by Image items, not here)

function norm(s) {
    return {
        x: Math.min(s.x1, s.x2), y: Math.min(s.y1, s.y2),
        w: Math.abs(s.x2 - s.x1), h: Math.abs(s.y2 - s.y1)
    };
}

function brush(ctx, s) {
    const p = s.pts;
    if (!p || p.length === 0) return;
    ctx.beginPath();
    ctx.moveTo(p[0].x, p[0].y);
    if (p.length === 1) {
        ctx.lineTo(p[0].x + 0.1, p[0].y + 0.1);   // a dot
    } else {
        // Midpoint smoothing: quadratic curves through the halfway points.
        for (let i = 1; i < p.length - 1; i++) {
            const mx = (p[i].x + p[i + 1].x) / 2, my = (p[i].y + p[i + 1].y) / 2;
            ctx.quadraticCurveTo(p[i].x, p[i].y, mx, my);
        }
        ctx.lineTo(p[p.length - 1].x, p[p.length - 1].y);
    }
    ctx.stroke();
}

function arrow(ctx, s) {
    const dx = s.x2 - s.x1, dy = s.y2 - s.y1;
    const len = Math.sqrt(dx * dx + dy * dy);
    if (len < 1) return;
    const head = Math.min(len * 0.6, Math.max(14, s.width * 4));
    const a = Math.atan2(dy, dx), spread = Math.PI / 7;

    // Shaft stops inside the head, so a thick line can't poke through the tip.
    ctx.beginPath();
    ctx.moveTo(s.x1, s.y1);
    ctx.lineTo(s.x2 - Math.cos(a) * head * 0.7, s.y2 - Math.sin(a) * head * 0.7);
    ctx.stroke();

    ctx.beginPath();
    ctx.moveTo(s.x2, s.y2);
    ctx.lineTo(s.x2 - head * Math.cos(a - spread), s.y2 - head * Math.sin(a - spread));
    ctx.lineTo(s.x2 - head * Math.cos(a + spread), s.y2 - head * Math.sin(a + spread));
    ctx.closePath();
    ctx.fill();
}

function rect(ctx, s) {
    const r = norm(s);
    if (r.w < 1 && r.h < 1) return;
    ctx.strokeRect(r.x, r.y, r.w, r.h);
}

function text(ctx, s, font) {
    if (!s.text) return;
    ctx.font = "bold " + s.size + "px \"" + font + "\"";
    ctx.textBaseline = "top";
    // Dark rim so the text reads on any background.
    ctx.lineWidth = Math.max(2, s.size / 7);
    ctx.strokeStyle = "rgba(0, 0, 0, 0.55)";
    ctx.strokeText(s.text, s.x, s.y);
    ctx.fillStyle = s.color;
    ctx.fillText(s.text, s.x, s.y);
}

function shape(ctx, s, font) {
    ctx.save();
    ctx.strokeStyle = s.color;
    ctx.fillStyle = s.color;
    ctx.lineWidth = s.width || 4;
    ctx.lineCap = "round";
    ctx.lineJoin = "round";
    if (s.type === "brush") brush(ctx, s);
    else if (s.type === "arrow") arrow(ctx, s);
    else if (s.type === "rect") rect(ctx, s);
    else if (s.type === "text") text(ctx, s, font);
    ctx.restore();
}

function paint(ctx, shapes, font) {
    for (let i = 0; i < shapes.length; i++) {
        const s = shapes[i];
        if (s && s.type !== "blur" && s.type !== "pixel") shape(ctx, s, font);
    }
}
