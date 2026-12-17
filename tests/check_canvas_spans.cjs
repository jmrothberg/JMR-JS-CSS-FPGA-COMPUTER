// Compare the renderer's calls to the media peripheral with a direct
// scan of every edge at every pixel-center row. No game source is needed.
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");

const actual = [];
const media = {
    _ku_minY: () => 22,
    _ku_view: () => [1, 1, 0, 0],
    _ku_originX: () => 0,
    _ku_originY: () => 0,
    strByte: (s, i) => s.charCodeAt(i),
    toolbox: (...args) => actual.push(args),
};
vm.runInNewContext(fs.readFileSync(path.join(__dirname, "../functional_model/media_canvas.js"), "utf8"), media);

function reference(paths, even, ink) {
    const spans = [];
    for (let y = 22; y < 600; ++y) {
        const hits = [];
        for (const points of paths) {
            for (let i = 0; i < points.length; ++i) {
                const [x0, y0] = points[i], [x1, y1] = points[(i + 1) % points.length];
                if ((y0 <= y + 0.5) === (y1 <= y + 0.5)) continue;
                hits.push([x0 + (y + 0.5 - y0) * (x1 - x0) / (y1 - y0), y1 > y0 ? 1 : -1]);
            }
        }
        let w = 0, start;
        for (const [x, sign] of hits.sort((a, b) => a[0] - b[0])) {
            const end = Math.ceil(x - 0.5);
            if (!w) start = Math.max(0, end);
            w = even ? 1 - w : w + sign;
            if (!w && start < Math.min(end, 800))
                spans.push([21, y * 65536 + start, Math.min(end, 800) - start, ink]);
        }
    }
    return spans;
}

// Equal-x crossings may split one run into touching spans. Coalesce
// them while retaining overlaps (which would double-apply alpha).
function runs(spans) {
    const result = [];
    for (const [mode, start, count, color] of spans) {
        const last = result.at(-1);
        if (last && last[0] === mode && last[3] === color && last[1] + last[2] === start)
            last[2] += count;
        else result.push([mode, start, count, color]);
    }
    return result;
}

const ctx = {fillStyle: "#12345680", strokeStyle: "#fff", lineWidth: 2.5};
function check(paths, even = false, close = true) {
    actual.length = 0;
    media._ku_begin(ctx);
    for (const points of paths) {
        media._ku_move(ctx, ...points[0]);
        for (const pt of points.slice(1)) media._ku_line(ctx, ...pt);
        if (close) media._ku_close(ctx);
    }
    media._ku_fill(ctx, even ? "evenodd" : "nonzero");
    assert.deepEqual(runs(actual), runs(reference(paths, even, 0x80123456)));
}

let seed = 34;
const coord = () => (seed = (seed * 48271) % 2147483647) % 260 / 2 - 15;
for (let i = 0; i < 120; ++i) {
    const points = Array.from({length: 3 + i % 10}, () => [coord(), coord()]);
    const quad = [[-20, 18.5], [844, 18.5], [coord(), 89.5], [coord(), 89.5]];
    if (i % 2) quad.push(quad.shift());
    check([quad], false, i % 3 !== 0);
    check([points, quad], !!(i % 2));
    const a = points[0], b = points[1];
    const dx = b[0] - a[0], dy = b[1] - a[1], len = Math.hypot(dx, dy);
    if (!len) continue;
    const nx = -dy * ctx.lineWidth / (2 * len), ny = dx * ctx.lineWidth / (2 * len);
    actual.length = 0;
    media._ku_begin(ctx);
    media._ku_move(ctx, ...a);
    media._ku_line(ctx, ...b);
    media._ku_stroke(ctx);
    const corners = [[a[0]+nx,a[1]+ny], [b[0]+nx,b[1]+ny], [b[0]-nx,b[1]-ny], [a[0]-nx,a[1]-ny]];
    assert.deepEqual(actual, reference([corners], false, 0xffffffff));
}
check([[[1, 590], [803, 590], [805, 630], [-1, 630]]]);
console.log("PASS clipped quads, winding, compound paths, alpha, strokes and path reuse");
