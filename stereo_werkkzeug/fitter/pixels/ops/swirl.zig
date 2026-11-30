//! Swirl (version 1, row 1022): a knot. The picture is turned about a centre, by `turn` (in turns) at the centre and
//! by nothing at the rim, so the lines around it bend as a trunk's lines bend round a cut branch; the colour and the
//! height are turned together, and the height is raised there by `rise` at the centre, falling smoothly to nothing
//! at the rim: the knot stands out of the bark. Daniel Campos Ramos, 30 November 2026: "where the trunk has swrils,
//! that is a cut brench, so in the poped place"; confirmed the same day, "knots popped, ordinary bark at the screen
//! level, fissures sunk": "correct.".
//! The knot is an ellipse of radius `radius` across and `radius` times `aspect` down (parts of the picture's width),
//! at `centre across`, `centre down` of the whole picture; the picture repeats, so the knot stands at every repeat.
//! werkkzeug3's Twirl (kkrieger's twirled letters) turns a picture about a place of the picture it is drawn on; this
//! one turns it about a place of the whole picture, so a tile shows the knot where the whole does.
//! Bounded: a place reads its input within the ellipse, at most twice the larger radius away: that is its margin.
const std = @import("std");
const c = @import("common.zig");

pub const name = "Swirl";
pub const version: u32 = 1;
pub const inputs: u8 = 1;
pub const params = [_]c.Param{
    .{ .kind = .int, .label = "version", .offset = 0, .def = 1, .min = 1, .max = 1 },
    .{ .kind = .float, .label = "centre across", .offset = 1, .def = 0.5, .min = 0, .max = 1, .step = 0.001 },
    .{ .kind = .float, .label = "centre down", .offset = 2, .def = 0.5, .min = 0, .max = 1, .step = 0.001 },
    .{ .kind = .float, .label = "radius", .offset = 3, .def = 0.05, .min = 0.002, .max = 0.25, .step = 0.001 },
    .{ .kind = .float, .label = "aspect", .offset = 4, .def = 1, .min = 0.25, .max = 4, .step = 0.05 },
    .{ .kind = .float, .label = "turn", .offset = 5, .def = 0.2, .min = -1, .max = 1, .step = 0.01 },
    .{ .kind = .float, .label = "rise", .offset = 6, .def = 0.5, .min = -1, .max = 1, .step = 0.01 },
};

/// the farthest a place reads its input: at normalized distance d it is turned by turn times (1 - smoothstep(d)) of
/// a turn, so it reads 2 d |sin(pi turn f)| radii away (two radii at most); the largest over d (sampled every
/// fortieth), in the larger radius (the drawing adds a pixel or two)
pub fn margin(w: []const u32) f32 {
    const r = c.f32of(w[3]) * @max(1.0, c.f32of(w[4]));
    const turn = @abs(c.f32of(w[5]));
    var most: f32 = 0;
    var k: usize = 1;
    while (k <= 40) : (k += 1) {
        const d = @as(f32, @floatFromInt(k)) / 40.0;
        const f = 1.0 - c.smoothstep(0.0, 1.0, d);
        const sc = c.sincosTurns(0.5 * turn * f);
        most = @max(most, 2.0 * d * @abs(sc[0]));
    }
    return @max(1e-9, most * r);
}

/// the picture's value at a place between pixels, the canvas's edge repeated
fn sample(p: c.Pix, x: f32, y: f32) [4]f32 {
    const fx = @min(@max(x, 0), @as(f32, @floatFromInt(p.w - 1)));
    const fy = @min(@max(y, 0), @as(f32, @floatFromInt(p.h - 1)));
    const x0: usize = @intFromFloat(@floor(fx));
    const y0: usize = @intFromFloat(@floor(fy));
    const x1 = @min(x0 + 1, p.w - 1);
    const y1 = @min(y0 + 1, p.h - 1);
    const ax = fx - @as(f32, @floatFromInt(x0));
    const ay = fy - @as(f32, @floatFromInt(y0));
    const a = c.getc(p, y0 * p.w + x0);
    const b = c.getc(p, y0 * p.w + x1);
    const d = c.getc(p, y1 * p.w + x0);
    const e = c.getc(p, y1 * p.w + x1);
    var o: [4]f32 = undefined;
    inline for (0..4) |q| o[q] = c.lerp(c.lerp(a[q], b[q], ax), c.lerp(d[q], e[q], ax), ay);
    return o;
}

pub fn draw(out: c.Pix, ins: []const c.Pix, w: []const u32) error{Refused}!void {
    try c.version(name, w, version);
    const cx = try c.flt(&params, w, 1);
    const cy = try c.flt(&params, w, 2);
    const r = try c.flt(&params, w, 3);
    const aspect = try c.flt(&params, w, 4);
    const turn = try c.flt(&params, w, 5);
    const rise = try c.flt(&params, w, 6);
    const ry = r * aspect;
    const pxs = c.cv.px();
    for (0..out.h) |j| {
        const v = c.cv.v(j);
        // the nearest repeat of the centre
        const dy = v - cy - @round(v - cy);
        for (0..out.w) |i| {
            const k = j * out.w + i;
            const u = c.cv.u(i);
            const dx = u - cx - @round(u - cx);
            const qx = dx / r;
            const qy = dy / ry;
            const d = @sqrt(qx * qx + qy * qy);
            if (d >= 1.0) {
                c.putc(out, k, c.getc(ins[0], k));
                continue;
            }
            const f = 1.0 - c.smoothstep(0.0, 1.0, d);
            // the place this one shows: turned back by the knot's turn at its distance from the centre
            const sc = c.sincosTurns(-turn * f);
            const sx = qx * sc[1] - qy * sc[0];
            const sy = qx * sc[0] + qy * sc[1];
            const xi = @as(f32, @floatFromInt(i)) + (sx * r - dx) / pxs;
            const yj = @as(f32, @floatFromInt(j)) + (sy * ry - dy) / pxs;
            var o = sample(ins[0], xi, yj);
            o[3] = o[3] + rise * f;
            c.putc(out, k, o);
        }
    }
}
