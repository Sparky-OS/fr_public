//! Grid (version 1, milestone 2e): more procedures per picture than four. Daniel, 11 November 2026, on the pictures
//! four procedures did not help: "I double the bet - make it doulbe 4 tiles - 8 tiles on the failed ones - if it
//! happens to work well, we can work backwards to see where it breaks, if not, we increase once more".
//! Quad's rule for cols by rows tiles: its inputs are cols * rows whole procedures, row by row from the top left,
//! each fitted to one tile of the picture as a picture of its own. A tile of a picture cut cols by rows is a
//! rectangle when cols and rows differ (eight tiles on a square picture: four across and two down, or two across and
//! four down); its procedure is drawn at one scale in both directions, s = the smaller of cols and rows tiles to the
//! picture, so the tile (col, row) shows the places s * (x - col / cols), s * (y - row / rows) of its procedure: the
//! rectangle 0 to s / cols across and 0 to s / rows down of a square canvas (p2p.zig's drawGrid and the page's
//! drawGridGpu do that; the fitter fitted that square canvas to the tile with its mirror image beside or below it, so
//! the tile's own pixels are all the procedure saw). With cols = rows = 2 the places are Quad's.
//! Where tiles meet, Quad's seams (cut, mix, keep, smooth) with the band in parts of the picture; at a crossing the
//! two directions multiply. The smooth seam's field of means passes through every tile's centre. The height (alpha)
//! is always mixed linearly.
//! Version 2 (row 508, milestone 4) adds the overlap: Daniel's design asks that a tile's procedure come from its own
//! pixels "and its neighbours for the seams" ("each part can focus on completing the other"). With an overlap o (in
//! parts of a tile's longer side), each tile's procedure was fitted to the tile and a margin o of its neighbours' own
//! pixels on every side (the picture repeating), so its canvas shows the tile at its inner part: the tile (col, row)
//! shows the places (s * (x - col / cols) + o) / (1 + 2 o) of its procedure (tileWindow below; p2p.zig's drawGrid,
//! the core's render.zig and the page draw through it). Where tiles meet, a band no wider than the overlap mixes two
//! procedures that were both fitted to those pixels. Version 1 is the same with o = 0, drawn byte for byte as before.
//! Version 3 (row 1022, continuation 4): up to 8 tiles across and down, 32 in all (the next doubling of milestone 2e's
//! bet), and the tone the join lays: the tiles' own drawn means (as before) or the photograph's own tile means
//! (tone 1: each tile's colour is moved by its photograph mean less its drawn mean, and the smooth seam's field
//! passes through the photograph's means). The means of tiles 17 to 32 and the photograph's means follow the
//! overlap, so versions 1 and 2 keep their words where they were and are drawn byte for byte as before.
//! Pure function of the place, no maths library: only + - * /, sqrt and floor.
const std = @import("std");
const c = @import("common.zig");

pub const name = "Grid";
pub const version: u32 = 3;
/// the least inputs: a grid of one tile (the inputs are cols * rows, checked when it draws)
pub const inputs: u8 = 1;
pub const MAXT = 32;
pub const params = [_]c.Param{
    .{ .kind = .int, .label = "version", .offset = 0, .def = 2, .min = 1, .max = 3 },
    .{ .kind = .int, .label = "columns", .offset = 1, .def = 4, .min = 1, .max = 8 },
    .{ .kind = .int, .label = "rows", .offset = 2, .def = 2, .min = 1, .max = 8 },
    .{ .kind = .cycle, .label = "seam", .offset = 3, .def = 3, .min = 0, .max = 3, .choices = "cut|mix|keep|smooth" },
    .{ .kind = .float, .label = "band", .offset = 4, .def = 0.03, .min = 0, .max = 0.25, .step = 0.005 },
    .{ .kind = .rgba, .label = "mean 1", .offset = 5, .def = 0xff808080, .min = 0, .max = 0xffffffff },
    .{ .kind = .rgba, .label = "mean 2", .offset = 6, .def = 0xff808080, .min = 0, .max = 0xffffffff },
    .{ .kind = .rgba, .label = "mean 3", .offset = 7, .def = 0xff808080, .min = 0, .max = 0xffffffff },
    .{ .kind = .rgba, .label = "mean 4", .offset = 8, .def = 0xff808080, .min = 0, .max = 0xffffffff },
    .{ .kind = .rgba, .label = "mean 5", .offset = 9, .def = 0xff808080, .min = 0, .max = 0xffffffff },
    .{ .kind = .rgba, .label = "mean 6", .offset = 10, .def = 0xff808080, .min = 0, .max = 0xffffffff },
    .{ .kind = .rgba, .label = "mean 7", .offset = 11, .def = 0xff808080, .min = 0, .max = 0xffffffff },
    .{ .kind = .rgba, .label = "mean 8", .offset = 12, .def = 0xff808080, .min = 0, .max = 0xffffffff },
    .{ .kind = .rgba, .label = "mean 9", .offset = 13, .def = 0xff808080, .min = 0, .max = 0xffffffff },
    .{ .kind = .rgba, .label = "mean 10", .offset = 14, .def = 0xff808080, .min = 0, .max = 0xffffffff },
    .{ .kind = .rgba, .label = "mean 11", .offset = 15, .def = 0xff808080, .min = 0, .max = 0xffffffff },
    .{ .kind = .rgba, .label = "mean 12", .offset = 16, .def = 0xff808080, .min = 0, .max = 0xffffffff },
    .{ .kind = .rgba, .label = "mean 13", .offset = 17, .def = 0xff808080, .min = 0, .max = 0xffffffff },
    .{ .kind = .rgba, .label = "mean 14", .offset = 18, .def = 0xff808080, .min = 0, .max = 0xffffffff },
    .{ .kind = .rgba, .label = "mean 15", .offset = 19, .def = 0xff808080, .min = 0, .max = 0xffffffff },
    .{ .kind = .rgba, .label = "mean 16", .offset = 20, .def = 0xff808080, .min = 0, .max = 0xffffffff },
    .{ .kind = .float, .label = "overlap", .offset = 21, .def = 0.125, .min = 0, .max = 0.5, .step = 0.005 },
    // version 3
    .{ .kind = .cycle, .label = "tone", .offset = 22, .def = 0, .min = 0, .max = 1, .choices = "the tiles' own|the photograph's" },
} ++ moreMeans();

/// version 3's words after the tone: the means of tiles 17 to 32, then the photograph's means of tiles 1 to 32
fn moreMeans() [48]c.Param {
    @setEvalBranchQuota(20000);
    var a: [48]c.Param = undefined;
    for (0..16) |k| a[k] = .{ .kind = .rgba, .label = std.fmt.comptimePrint("mean {d}", .{17 + k}), .offset = 23 + k, .def = 0xff808080, .min = 0, .max = 0xffffffff };
    for (0..32) |k| a[16 + k] = .{ .kind = .rgba, .label = std.fmt.comptimePrint("photograph's mean {d}", .{1 + k}), .offset = 39 + k, .def = 0xff808080, .min = 0, .max = 0xffffffff };
    return a;
}

/// the word of tile q's drawn mean, and of its photograph's mean (version 3)
pub fn meanAt(q: usize) usize {
    return if (q < 16) 5 + q else 23 + (q - 16);
}
pub fn targetAt(q: usize) usize {
    return 39 + q;
}

/// the words stored: the five and one mean per tile; version 2 adds the overlap; version 3 the tone, 16 more means and
/// the photograph's 32
pub fn wordCount(ver: u32) usize {
    return if (ver <= 1) 21 else if (ver == 2) 22 else params.len;
}

/// the overlap a Grid's words hold: 0 for version 1 (a tile's procedure saw its own pixels only)
pub fn overlapOf(w: []const u32) f32 {
    if (w.len <= 21 or w[0] < 2) return 0;
    return c.f32of(w[21]);
}

/// Where a tile's procedure is drawn: the window (its left, top and side, in parts of the procedure's own canvas)
/// that shows the tile (col, row) of a picture cut cols by rows, for the window (x, y, side) of the whole picture.
/// s is scaleOf(cols, rows) (2 for a Quad); o the overlap. With o = 0 this is milestone 2e's s * (x - col / cols).
/// With an overlap the tile is only the inner part of its procedure's canvas, so the period of the procedure's places
/// (1) is no longer the tile's: wrap is the whole picture's period in the procedure's places (s / (1 + 2 o)), and
/// cx, cy the tile's centre there, for the canvas to wrap around (common.Canvas wp, wcx, wcy); 0 without an overlap.
/// With an overlap the window is the picture's own (x, y, s) and the procedure's places are (s_ * X + bx) / k
/// (common.Canvas ts, tbx, tby, tk), so a window of the picture draws exactly the pixels of the whole.
pub const TileWin = struct {
    x: f32,
    y: f32,
    s: f32,
    wrap: f32 = 0,
    cx: f32 = 0.5,
    cy: f32 = 0.5,
    ts: f32 = 1,
    bx: f32 = 0,
    by: f32 = 0,
    k: f32 = 1,
    /// the size of one of side pixels in the procedure's own places (the margin the neighbourhood operators need)
    pub fn pixel(t: TileWin, side: f32) f32 {
        return t.s / side * t.ts / t.k;
    }
};
pub fn tileWindow(x: f32, y: f32, side: f32, col: usize, row: usize, cols: usize, rows: usize, s: f32, o: f32) TileWin {
    const fc: f32 = @floatFromInt(cols);
    const fr: f32 = @floatFromInt(rows);
    const col_f: f32 = @floatFromInt(col);
    const row_f: f32 = @floatFromInt(row);
    if (o == 0) return .{ .x = s * (x - col_f / fc), .y = s * (y - row_f / fr), .s = s * side };
    const k = 1.0 + 2.0 * o;
    return .{ .x = x, .y = y, .s = side, .ts = s, .bx = o - s * col_f / fc, .by = o - s * row_f / fr, .k = k, .wrap = s / k, .cx = (s * 0.5 / fc + o) / k, .cy = (s * 0.5 / fr + o) / k };
}

pub fn margin(w: []const u32) f32 {
    _ = w;
    return 0;
}

/// the scale a tile's procedure is drawn at, in its own canvases to the picture: the smaller of cols and rows
pub fn scaleOf(cols: usize, rows: usize) f32 {
    return @floatFromInt(@min(cols, rows));
}

/// along one direction of n tiles: t is the place in tiles (n x); the weights of the tile t lies in and of the
/// neighbour across the nearer border (Quad's own(), the neighbour named), the picture repeating
pub fn weights(t: f32, b: f32, seam: i32, n: usize, wv: *[8]f32) void {
    for (wv) |*x| x.* = 0;
    const k: i32 = @intFromFloat(@floor(t));
    const ni: i32 = @intCast(n);
    const own_i: usize = @intCast(@mod(k, ni));
    const f = t - @floor(t);
    var own: f32 = 1.0;
    var nb: usize = own_i;
    if (seam != 0 and b > 0) {
        if (f < b) {
            own = 0.5 + 0.5 * c.smoothstep(0, 1, f / b);
            nb = @intCast(@mod(k - 1, ni));
        } else if (1.0 - f < b) {
            own = 0.5 + 0.5 * c.smoothstep(0, 1, (1.0 - f) / b);
            nb = @intCast(@mod(k + 1, ni));
        }
    }
    wv[own_i] += own;
    wv[nb] += 1.0 - own;
}

/// the smooth seam's field along one direction: a smoothstep between the centres of neighbouring tiles
pub fn centres(t: f32, n: usize, wv: *[8]f32) void {
    for (wv) |*x| x.* = 0;
    const s = t - 0.5;
    const a = c.smoothstep(0, 1, s - @floor(s));
    const k: i32 = @intFromFloat(@floor(s));
    const ni: i32 = @intCast(n);
    const c0: usize = @intCast(@mod(k, ni));
    const c1: usize = @intCast(@mod(k + 1, ni));
    wv[c0] += 1.0 - a;
    wv[c1] += a;
}

inline fn moved(p: [4]f32, d: [3]f32) [4]f32 {
    return .{ p[0] + d[0], p[1] + d[1], p[2] + d[2], p[3] };
}

pub fn draw(out: c.Pix, ins: []const c.Pix, w: []const u32) error{Refused}!void {
    const ver = try c.versionUpTo(name, w, version);
    if (w.len < wordCount(ver)) return c.refuse("{s} version {d} holds {d} words, the graph gives {d}", .{ "Grid", ver, wordCount(ver), w.len });
    if (ver >= 2) _ = try c.flt(&params, w, 21);
    const cols: usize = @intCast(try c.int(&params, w, 1));
    const rows: usize = @intCast(try c.int(&params, w, 2));
    const seam = try c.int(&params, w, 3);
    const band = try c.flt(&params, w, 4);
    const nt = cols * rows;
    if (ver < 3 and (cols > 4 or rows > 4)) return c.refuse("Grid: {d} by {d} tiles need version 3 (version {d} lays up to 4 by 4)", .{ cols, rows, ver });
    if (nt > MAXT) return c.refuse("Grid: {d} by {d} tiles are {d}; a Grid lays up to {d}", .{ cols, rows, nt, MAXT });
    if (ins.len != nt) return c.refuse("Grid: {d} by {d} tiles take {d} procedures, the graph gives {d}", .{ cols, rows, nt, ins.len });
    var mean: [MAXT][3]f32 = undefined;
    // the tone the join lays (version 3): each tile's colour moved by its photograph mean less its drawn mean
    var shift = [_][3]f32{.{ 0, 0, 0 }} ** MAXT;
    const tone = if (ver >= 3) try c.int(&params, w, 22) else 0;
    for (0..nt) |q| {
        mean[q] = c.rgb(w[meanAt(q)]);
        if (tone == 1) {
            const t = c.rgb(w[targetAt(q)]);
            inline for (0..3) |ch| shift[q][ch] = t[ch] - mean[q][ch];
            mean[q] = t;
        }
    }
    const fc: f32 = @floatFromInt(cols);
    const fr: f32 = @floatFromInt(rows);
    const bx = fc * band;
    const by = fr * band;
    var wy: [8]f32 = undefined;
    var wx: [8]f32 = undefined;
    var my: [8]f32 = undefined;
    var mx: [8]f32 = undefined;
    for (0..out.h) |j| {
        const ty = fr * c.cv.v(j);
        weights(ty, by, seam, rows, &wy);
        centres(ty, rows, &my);
        for (0..out.w) |i| {
            const k = j * out.w + i;
            const tx = fc * c.cv.u(i);
            weights(tx, bx, seam, cols, &wx);
            var o = [4]f32{ 0, 0, 0, 0 };
            if (seam == 3) {
                centres(tx, cols, &mx);
                var mu = [3]f32{ 0, 0, 0 };
                for (0..nt) |q| {
                    const mw = my[q / cols] * mx[q % cols];
                    if (mw == 0) continue;
                    inline for (0..3) |ch| mu[ch] += mw * mean[q][ch];
                }
                for (0..nt) |q| {
                    const wq = wy[q / cols] * wx[q % cols];
                    if (wq == 0) continue;
                    const p = moved(c.getc(ins[q], k), shift[q]);
                    inline for (0..3) |ch| o[ch] += wq * (p[ch] - mean[q][ch]);
                    o[3] += wq * p[3];
                }
                inline for (0..3) |ch| o[ch] += mu[ch];
            } else if (seam == 2) {
                var s2: f32 = 0;
                for (0..nt) |q| {
                    const wq = wy[q / cols] * wx[q % cols];
                    s2 += wq * wq;
                }
                const inv = 1.0 / @sqrt(s2);
                var mu = [3]f32{ 0, 0, 0 };
                for (0..nt) |q| {
                    const wq = wy[q / cols] * wx[q % cols];
                    if (wq == 0) continue;
                    const p = moved(c.getc(ins[q], k), shift[q]);
                    inline for (0..3) |ch| {
                        mu[ch] += wq * mean[q][ch];
                        o[ch] += wq * (p[ch] - mean[q][ch]);
                    }
                    o[3] += wq * p[3];
                }
                inline for (0..3) |ch| o[ch] = mu[ch] + o[ch] * inv;
            } else {
                for (0..nt) |q| {
                    const wq = wy[q / cols] * wx[q % cols];
                    if (wq == 0) continue;
                    const p = moved(c.getc(ins[q], k), shift[q]);
                    inline for (0..4) |ch| o[ch] += wq * p[ch];
                }
            }
            c.putc(out, k, o);
        }
    }
}
