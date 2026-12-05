.pragma library

// Pure grid logic for the control centre (dashboard). No QML, no state:
// every function takes a layout and returns a NEW one (or null = refused),
// so Prefs sees a fresh array and saves it.
//
// A layout is [{ id, x, y, w, h }] in cells. `meta` is { id: { w, h, minW, minH, maxW, maxH } }.

function overlaps(a, b) {
    return a.x < b.x + b.w && b.x < a.x + a.w && a.y < b.y + b.h && b.y < a.y + a.h;
}

function free(list, r, ignoreId) {
    for (let i = 0; i < list.length; i++) {
        if (list[i].id === ignoreId) continue;
        if (overlaps(list[i], r)) return false;
    }
    return true;
}

function inside(r, cols, rows) {
    return r.x >= 0 && r.y >= 0 && r.w >= 1 && r.h >= 1 && r.x + r.w <= cols && r.y + r.h <= rows;
}

// Clamp a size to the block's limits and the grid.
function clampSize(m, w, h, cols, rows) {
    const maxW = Math.min(cols, m.maxW || cols);
    const maxH = Math.min(rows, m.maxH || rows);
    return {
        w: Math.max(m.minW || 1, Math.min(w, maxW)),
        h: Math.max(m.minH || 1, Math.min(h, maxH))
    };
}

// First free spot, row by row (top-left first).
function findSpot(list, w, h, cols, rows) {
    for (let y = 0; y + h <= rows; y++)
        for (let x = 0; x + w <= cols; x++) {
            const r = { x: x, y: y, w: w, h: h };
            if (free(list, r, null)) return r;
        }
    return null;
}

// Re-seat every block in a grid of cols x rows. Blocks keep their place when
// they can; otherwise they move to the first free spot, then shrink to their
// minimum; a block that still does not fit leaves the grid (back to the tray).
function fit(layout, meta, cols, rows) {
    const out = [];
    for (let i = 0; i < layout.length; i++) {
        const b = layout[i], m = meta[b.id];
        if (!m || (m.minW || 1) > cols || (m.minH || 1) > rows) continue;
        const s = clampSize(m, b.w, b.h, cols, rows);
        let r = {
            id: b.id, w: s.w, h: s.h,
            x: Math.max(0, Math.min(b.x, cols - s.w)),
            y: Math.max(0, Math.min(b.y, rows - s.h))
        };
        if (!free(out, r, null)) {
            let spot = findSpot(out, s.w, s.h, cols, rows);
            if (!spot) spot = findSpot(out, m.minW || 1, m.minH || 1, cols, rows);
            if (!spot) continue;
            r = { id: b.id, x: spot.x, y: spot.y, w: spot.w, h: spot.h };
        }
        out.push(r);
    }
    return out;
}

// Columns come and go on both sides alike, so the blocks stay centred.
function resizeGrid(layout, meta, oldCols, cols, rows) {
    const dx = Math.trunc((cols - oldCols) / 2);
    const shifted = layout.map(b => ({ id: b.id, x: b.x + dx, y: b.y, w: b.w, h: b.h }));
    return fit(shifted, meta, cols, rows);
}

function replace(layout, r) {
    return layout.map(b => b.id === r.id ? r : b);
}

function find(layout, id) {
    for (let i = 0; i < layout.length; i++) if (layout[i].id === id) return layout[i];
    return null;
}

// Move a block to (x, y). Refused (null) if it would leave the grid or overlap.
function move(layout, id, x, y, cols, rows) {
    const b = find(layout, id);
    if (!b) return null;
    const r = { id: id, x: x, y: y, w: b.w, h: b.h };
    if (!inside(r, cols, rows) || !free(layout, r, id)) return null;
    return replace(layout, r);
}

// Where a dragged block ends up when dropped with its corner on (x, y).
// Tried in order (after impasto's "nearest free fit"):
//   1. the cell itself, if free;
//   2. SWAP, if the block lands on exactly one other block that can take its
//      old place (keeps its own size);
//   3. the free spot nearest to (x, y), same size.
// Returns { layout, x, y } (x, y = where the block really lands) or null.
function drop(layout, id, x, y, cols, rows) {
    const a = find(layout, id);
    if (!a) return null;

    const direct = move(layout, id, x, y, cols, rows);
    if (direct) return { layout: direct, x: x, y: y };

    const ra = { id: id, x: x, y: y, w: a.w, h: a.h };
    if (inside(ra, cols, rows)) {
        const hit = layout.filter(b => b.id !== id && overlaps(b, ra));
        if (hit.length === 1) {
            const b = hit[0];
            const rb = { id: b.id, x: a.x, y: a.y, w: b.w, h: b.h };
            const rest = layout.filter(o => o.id !== id && o.id !== b.id);
            if (inside(rb, cols, rows) && !overlaps(ra, rb) && free(rest, ra, null) && free(rest, rb, null))
                return {
                    layout: layout.map(o => o.id === id ? ra : o.id === b.id ? rb : o),
                    x: x, y: y
                };
        }
    }

    let best = null, bestD = Infinity;
    for (let cy = 0; cy + a.h <= rows; cy++)
        for (let cx = 0; cx + a.w <= cols; cx++) {
            const r = { id: id, x: cx, y: cy, w: a.w, h: a.h };
            if (!free(layout, r, id)) continue;
            const d = (cx - x) * (cx - x) + (cy - y) * (cy - y);
            if (d < bestD) { bestD = d; best = r; }
        }
    if (!best) return null;
    return { layout: replace(layout, best), x: best.x, y: best.y };
}

// Resize a block from its top-left corner. Refused if out of limits or overlapping.
function resize(layout, meta, id, w, h, cols, rows) {
    const b = find(layout, id), m = meta[id];
    if (!b || !m) return null;
    const s = clampSize(m, w, h, cols, rows);
    const r = { id: id, x: b.x, y: b.y, w: s.w, h: s.h };
    if (!inside(r, cols, rows) || !free(layout, r, id)) return null;
    return replace(layout, r);
}

function remove(layout, id) {
    return layout.filter(b => b.id !== id);
}

// Add a block at its default size if there is room, else at its minimum.
// With (x, y) given, try there first (a drop from the tray).
function add(layout, meta, id, cols, rows, x, y) {
    const m = meta[id];
    if (!m || find(layout, id)) return null;
    const s = clampSize(m, m.w, m.h, cols, rows);
    const tries = [s, { w: m.minW || 1, h: m.minH || 1 }];
    for (let i = 0; i < tries.length; i++) {
        const t = tries[i];
        if (x !== undefined && y !== undefined) {
            const r = { id: id, x: x, y: y, w: t.w, h: t.h };
            if (inside(r, cols, rows) && free(layout, r, null)) return layout.concat([r]);
        }
        const spot = findSpot(layout, t.w, t.h, cols, rows);
        if (spot) return layout.concat([{ id: id, x: spot.x, y: spot.y, w: spot.w, h: spot.h }]);
    }
    return null;
}

// Move a button id into a list at index (or remove it with side = null).
// Returns { left, right } as new arrays.
function placeButton(left, right, id, side, index) {
    const l = left.filter(b => b !== id);
    const r = right.filter(b => b !== id);
    const target = side === "left" ? l : side === "right" ? r : null;
    if (target) {
        const i = Math.max(0, Math.min(index, target.length));
        target.splice(i, 0, id);
    }
    return { left: l, right: r };
}
