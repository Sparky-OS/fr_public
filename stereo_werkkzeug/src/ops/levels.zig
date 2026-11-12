//! Levels (version 1): the black point, the white point and the gamma of a picture, then the range it is put out in.
//! Why it is here: werkkzeug3's Range maps between two colours and its HSCB scales contrast around the middle; the
//! levels control (what counts as black, what as white, where the middle lies) is the first tone tool of every
//! picture program, and a height picture is shaped with it before it is lit.
//! v = clamp((x - black) / (white - black)); v = v ^ (1 / gamma); out = out black + v * (out white - out black),
//! for red, green and blue, or for the height (alpha) alone, or for all four.
//! The power is the tree's carried powf (maths/), the same arithmetic on every processor.
//! Licence: BSD 2-clause, see LICENSE.txt.
const c = @import("modernops").c;
extern fn swzm_powf(x: f32, y: f32) f32;

pub const name = "Levels";
pub const version: u32 = 1;
pub const inputs: u8 = 1;
pub const params = [_]c.Param{
    .{ .kind = .int, .label = "version", .offset = 0, .def = 1, .min = 1, .max = 1 },
    .{ .kind = .float, .label = "black", .offset = 1, .def = 0, .min = 0, .max = 1, .step = 0.01 },
    .{ .kind = .float, .label = "white", .offset = 2, .def = 1, .min = 0, .max = 1, .step = 0.01 },
    .{ .kind = .float, .label = "gamma", .offset = 3, .def = 1, .min = 0.1, .max = 10, .step = 0.01 },
    .{ .kind = .float, .label = "out black", .offset = 4, .def = 0, .min = 0, .max = 1, .step = 0.01 },
    .{ .kind = .float, .label = "out white", .offset = 5, .def = 1, .min = 0, .max = 1, .step = 0.01 },
    .{ .kind = .cycle, .label = "on", .offset = 6, .def = 0, .min = 0, .max = 2, .choices = "colour|height|both" },
};

pub fn margin(w: []const u32) f32 {
    _ = w;
    return 0;
}

pub fn draw(out: c.Pix, ins: []const c.Pix, w: []const u32) error{Refused}!void {
    try c.version(name, w, version);
    const black = try c.flt(&params, w, 1);
    const white = try c.flt(&params, w, 2);
    const gamma = try c.flt(&params, w, 3);
    const ob = try c.flt(&params, w, 4);
    const ow = try c.flt(&params, w, 5);
    const on = try c.int(&params, w, 6);
    if (!(white > black)) return c.refuse("Levels: white {d} is not above black {d}", .{ white, black });
    const inv = 1.0 / gamma;
    // one table for the 32768 values a channel holds: the power is taken once per value
    var table: [32768]u16 = undefined;
    for (&table, 0..) |*t, i| {
        var v = c.clamp01((@as(f32, @floatFromInt(i)) / 32767.0 - black) / (white - black));
        if (gamma != 1 and v > 0 and v < 1) v = swzm_powf(v, inv);
        t.* = c.q15(ob + v * (ow - ob));
    }
    const n = out.w * out.h * 4;
    for (0..n) |k| {
        const x = ins[0].d[k];
        const height = (k & 3) == 3;
        const take = if (height) on != 0 else on != 1;
        out.d[k] = if (take) table[@min(x, 32767)] else x;
    }
}
