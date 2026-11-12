//! SlopeBlur (version 1): a picture smeared down (or up) the slopes of a height picture.
//! Why it is here: it is the erosion and wear tool of today's material programs (edges that crumble along the
//! relief, streaks that run downhill), and neither werkkzeug3's Blur (the same in every direction) nor the
//! fitter's Wear (streaks along one fixed direction) follows a relief.
//! From each place, `samples` steps are taken along the height's slope there, each step length / samples long, the
//! slope read again at every step; the result is the mean of the picture along that path (blur), or its darkest
//! (min) or lightest (max) value. Its margin is the length.
//! Pure function of the place and its neighbourhood: only + - * /, sqrt and floor.
//! Licence: BSD 2-clause, see LICENSE.txt.
const c = @import("modernops").c;
const warp = @import("warp.zig");

pub const name = "SlopeBlur";
pub const version: u32 = 1;
pub const inputs: u8 = 2;
pub const params = [_]c.Param{
    .{ .kind = .int, .label = "version", .offset = 0, .def = 1, .min = 1, .max = 1 },
    .{ .kind = .float, .label = "length", .offset = 1, .def = 0.02, .min = 0, .max = 0.25, .step = 0.005 },
    .{ .kind = .int, .label = "samples", .offset = 2, .def = 8, .min = 1, .max = 32 },
    .{ .kind = .cycle, .label = "keep", .offset = 3, .def = 0, .min = 0, .max = 2, .choices = "mean|darkest|lightest" },
    .{ .kind = .cycle, .label = "run", .offset = 4, .def = 0, .min = 0, .max = 1, .choices = "downhill|uphill" },
};

pub fn margin(w: []const u32) f32 {
    if (w.len < 2) return 0;
    const a = c.f32of(w[1]);
    return if (a > 0 and a <= 0.25) a else 0;
}

fn slopeAt(h: c.Pix, x: f32, y: f32) [2]f32 {
    const i: usize = @intFromFloat(@min(@max(@floor(x + 0.5), 0.0), @as(f32, @floatFromInt(h.w - 1))));
    const j: usize = @intFromFloat(@min(@max(@floor(y + 0.5), 0.0), @as(f32, @floatFromInt(h.h - 1))));
    const il = if (i == 0) 0 else i - 1;
    const ir = @min(i + 1, h.w - 1);
    const ju = if (j == 0) 0 else j - 1;
    const jd = @min(j + 1, h.h - 1);
    return .{ warp.heightAt(h, ir, j) - warp.heightAt(h, il, j), warp.heightAt(h, i, jd) - warp.heightAt(h, i, ju) };
}

pub fn draw(out: c.Pix, ins: []const c.Pix, w: []const u32) error{Refused}!void {
    try c.version(name, w, version);
    const length = try c.flt(&params, w, 1);
    const samples = try c.int(&params, w, 2);
    const keep = try c.int(&params, w, 3);
    const run = try c.int(&params, w, 4);
    if (length == 0) {
        @memcpy(out.d[0 .. out.w * out.h * 4], ins[0].d[0 .. out.w * out.h * 4]);
        return;
    }
    const step = length / c.cv.px() / @as(f32, @floatFromInt(samples));
    const sign: f32 = if (run == 0) -1.0 else 1.0;
    for (0..out.h) |j| {
        for (0..out.w) |i| {
            var x: f32 = @floatFromInt(i);
            var y: f32 = @floatFromInt(j);
            var acc = c.getc(ins[0], j * out.w + i);
            var n: f32 = 1;
            var s: i32 = 0;
            while (s < samples) : (s += 1) {
                const g = slopeAt(ins[1], x, y);
                const len = @sqrt(g[0] * g[0] + g[1] * g[1]);
                if (len < 1.0 / 32767.0) break; // level ground: the path ends
                x += sign * step * g[0] / len;
                y += sign * step * g[1] / len;
                const p = warp.sample(ins[0], x, y);
                inline for (0..4) |k| {
                    acc[k] = switch (keep) {
                        0 => acc[k] + p[k],
                        1 => @min(acc[k], p[k]),
                        else => @max(acc[k], p[k]),
                    };
                }
                n += 1;
            }
            if (keep == 0) {
                inline for (0..4) |k| acc[k] /= n;
            }
            c.putc(out, j * out.w + i, acc);
        }
    }
}
