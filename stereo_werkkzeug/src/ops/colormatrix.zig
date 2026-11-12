//! ColorMatrix (version 1): every pixel's red, green, blue and alpha multiplied by a four by four matrix.
//! Why it is here: a channel mixer. One matrix turns the hue, mixes channels into each other, makes a sepia or a
//! grey by any weights, exchanges channels with a gain: werkkzeug3's Color, HSCB and ColorBalance and the pull
//! request's Swizzle each do one of these, none the general case.
//! It is OpenKTG's ColorMatrixTransform, by Fabian "ryg" Giesen (2007, public domain; fr_public's ktg/ folder),
//! called as published through src/ktg_bridge.cpp: out = M * (r, g, b, a), each row one output channel, in fixed
//! point with sixteen bits after the point; "clamp" keeps the colour at or below the alpha (OpenKTG's pictures hold
//! colour multiplied by alpha; werkkzeug's hold a height in alpha, so it is off unless asked for).
//! OpenKTG's other twelve operators are not carried: each is the ancestor of an operator already in the table
//! (see extra/openktg/README.md).
//! Licence of this file: BSD 2-clause, see LICENSE.txt.
const c = @import("modernops").c;
extern fn swzk_color_matrix(src: [*]const u16, dst: [*]u16, w: c_int, h: c_int, m16: [*]const f32, clamp_premult: c_int) c_int;

pub const name = "ColorMatrix";
pub const version: u32 = 1;
pub const inputs: u8 = 1;

fn row(comptime r: usize, comptime label: []const u8) [4]c.Param {
    const into = [_][]const u8{ "red", "green", "blue", "alpha" };
    var out: [4]c.Param = undefined;
    for (0..4) |k| out[k] = .{ .kind = .float, .label = label ++ " from " ++ into[k], .offset = 1 + 4 * r + k, .def = if (k == r) 1 else 0, .min = -127, .max = 127, .step = 0.01 };
    return out;
}
pub const params = [_]c.Param{.{ .kind = .int, .label = "version", .offset = 0, .def = 1, .min = 1, .max = 1 }} ++
    row(0, "red") ++ row(1, "green") ++ row(2, "blue") ++ row(3, "alpha") ++
    [_]c.Param{.{ .kind = .cycle, .label = "clamp", .offset = 17, .def = 0, .min = 0, .max = 1, .choices = "each channel|colour to alpha" }};

pub fn margin(w: []const u32) f32 {
    _ = w;
    return 0;
}

pub fn draw(out: c.Pix, ins: []const c.Pix, w: []const u32) error{Refused}!void {
    try c.version(name, w, version);
    var m: [16]f32 = undefined;
    inline for (0..16) |k| m[k] = try c.flt(&params, w, 1 + k);
    const clamp = try c.int(&params, w, 17);
    _ = swzk_color_matrix(ins[0].d, out.d, @intCast(out.w), @intCast(out.h), &m, clamp);
}
