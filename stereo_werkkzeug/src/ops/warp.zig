//! Warp (version 1): a picture pulled along the slopes of a height picture (slope), or pushed one way by its height
//! (direction).
//! Why it is here: werkkzeug3's Distort moves a picture by a normal map at a size of its own; a warp by a height
//! at the canvas's resolution is how cracks follow a surface, grain bends round knots and edges are roughened in
//! today's material tools ("warp" and "directional warp").
//! slope: the place read is moved by amount * the height's slope (its rise over one part in 32 of the picture,
//! limited to -1..1 each way); direction: by amount * (height - 0.5) along the angle (in turns). The picture is
//! read between its pixels (bilinear). Its margin is the amount: it reads that far from its own place.
//! Pure function of the place and its neighbourhood: only + - * / and floor.
//! Licence: BSD 2-clause, see LICENSE.txt.
const c = @import("modernops").c;

pub const name = "Warp";
pub const version: u32 = 1;
pub const inputs: u8 = 2;
pub const params = [_]c.Param{
    .{ .kind = .int, .label = "version", .offset = 0, .def = 1, .min = 1, .max = 1 },
    .{ .kind = .cycle, .label = "by", .offset = 1, .def = 0, .min = 0, .max = 1, .choices = "slope|direction" },
    .{ .kind = .float, .label = "amount", .offset = 2, .def = 0.03, .min = 0, .max = 0.25, .step = 0.005 },
    .{ .kind = .float, .label = "angle", .offset = 3, .def = 0, .min = 0, .max = 1, .step = 0.01 },
};

pub fn margin(w: []const u32) f32 {
    if (w.len < 3) return 0;
    const a = c.f32of(w[2]);
    return if (a > 0 and a <= 0.25) a else 0;
}

/// the picture between its pixels; outside the canvas its edge
pub fn sample(p: c.Pix, x: f32, y: f32) [4]f32 {
    const fx = @min(@max(x, 0.0), @as(f32, @floatFromInt(p.w - 1)));
    const fy = @min(@max(y, 0.0), @as(f32, @floatFromInt(p.h - 1)));
    const x0: usize = @intFromFloat(@floor(fx));
    const y0: usize = @intFromFloat(@floor(fy));
    const x1 = @min(x0 + 1, p.w - 1);
    const y1 = @min(y0 + 1, p.h - 1);
    const tx = fx - @as(f32, @floatFromInt(x0));
    const ty = fy - @as(f32, @floatFromInt(y0));
    const a = c.getc(p, y0 * p.w + x0);
    const b = c.getc(p, y0 * p.w + x1);
    const d = c.getc(p, y1 * p.w + x0);
    const e = c.getc(p, y1 * p.w + x1);
    var o: [4]f32 = undefined;
    inline for (0..4) |k| o[k] = c.lerp(c.lerp(a[k], b[k], tx), c.lerp(d[k], e[k], tx), ty);
    return o;
}

/// the height a height picture holds at a pixel: its alpha
pub inline fn heightAt(p: c.Pix, i: usize, j: usize) f32 {
    return @as(f32, @floatFromInt((p.d + 4 * (j * p.w + i))[3])) / 32767.0;
}

pub fn draw(out: c.Pix, ins: []const c.Pix, w: []const u32) error{Refused}!void {
    try c.version(name, w, version);
    const by = try c.int(&params, w, 1);
    const amount = try c.flt(&params, w, 2);
    const angle = try c.flt(&params, w, 3);
    const h = ins[1];
    const pxs = c.cv.px();
    const sc = c.sincosTurns(angle);
    for (0..out.h) |j| {
        for (0..out.w) |i| {
            var dx: f32 = 0;
            var dy: f32 = 0;
            if (by == 0) {
                const il = if (i == 0) 0 else i - 1;
                const ir = @min(i + 1, out.w - 1);
                const ju = if (j == 0) 0 else j - 1;
                const jd = @min(j + 1, out.h - 1);
                // the rise over one part in 32 of the picture
                const k = 1.0 / (32.0 * pxs * @as(f32, @floatFromInt(@max(ir - il, 1))));
                const k2 = 1.0 / (32.0 * pxs * @as(f32, @floatFromInt(@max(jd - ju, 1))));
                dx = amount * @min(1.0, @max(-1.0, (heightAt(h, ir, j) - heightAt(h, il, j)) * k));
                dy = amount * @min(1.0, @max(-1.0, (heightAt(h, i, jd) - heightAt(h, i, ju)) * k2));
            } else {
                const d = amount * (heightAt(h, i, j) - 0.5);
                dx = d * sc[1];
                dy = d * sc[0];
            }
            c.putc(out, j * out.w + i, sample(ins[0], @as(f32, @floatFromInt(i)) + dx / pxs, @as(f32, @floatFromInt(j)) + dy / pxs));
        }
    }
}
