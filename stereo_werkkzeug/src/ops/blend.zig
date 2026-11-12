//! Blend (version 1): one picture laid over another with a blend mode, an opacity and, where given, a mask.
//! Why it is here: werkkzeug3's Merge adds, subtracts, multiplies and the like at full strength; the modes every
//! picture and material tool has today (screen, overlay, soft light, hard light, the dodges and burns) with an
//! opacity and a mask are how layers are mixed now.
//! The modes are the separable blend modes of W3C Compositing and Blending Level 1, section 10.1 ("Separable blend
//! modes"), written from its formulas: B(Cb, Cs) for the backdrop Cb (input 1) and the source Cs (input 2); add and
//! subtract are the plain sums, clamped. The result is Cb + (B - Cb) * opacity * mask; the mask is input 3's grey.
//! The height (alpha) is mixed linearly with the same weight.
//! Pure function of the place: only + - * / and sqrt.
//! Licence: BSD 2-clause, see LICENSE.txt.
const c = @import("modernops").c;

pub const name = "Blend";
pub const version: u32 = 1;
pub const inputs: u8 = 2;
pub const max_inputs: u8 = 3;
pub const params = [_]c.Param{
    .{ .kind = .int, .label = "version", .offset = 0, .def = 1, .min = 1, .max = 1 },
    .{ .kind = .cycle, .label = "mode", .offset = 1, .def = 0, .min = 0, .max = 13, .choices = "normal|multiply|screen|overlay|darken|lighten|colour dodge|colour burn|hard light|soft light|difference|exclusion|add|subtract" },
    .{ .kind = .float, .label = "opacity", .offset = 2, .def = 1, .min = 0, .max = 1, .step = 0.01 },
};

pub fn margin(w: []const u32) f32 {
    _ = w;
    return 0;
}

inline fn multiply(b: f32, s: f32) f32 {
    return b * s;
}
inline fn screen(b: f32, s: f32) f32 {
    return b + s - b * s;
}
inline fn hardLight(b: f32, s: f32) f32 {
    return if (s <= 0.5) multiply(b, 2.0 * s) else screen(b, 2.0 * s - 1.0);
}

fn mode(m: i32, b: f32, s: f32) f32 {
    return switch (m) {
        0 => s,
        1 => multiply(b, s),
        2 => screen(b, s),
        3 => hardLight(s, b), // overlay: hard light with the two exchanged
        4 => @min(b, s),
        5 => @max(b, s),
        6 => if (b == 0) 0 else if (s >= 1) 1 else @min(1.0, b / (1.0 - s)),
        7 => if (b >= 1) 1 else if (s <= 0) 0 else 1.0 - @min(1.0, (1.0 - b) / s),
        8 => hardLight(b, s),
        9 => blk: {
            if (s <= 0.5) break :blk b - (1.0 - 2.0 * s) * b * (1.0 - b);
            const d = if (b <= 0.25) ((16.0 * b - 12.0) * b + 4.0) * b else @sqrt(b);
            break :blk b + (2.0 * s - 1.0) * (d - b);
        },
        10 => @abs(b - s),
        11 => b + s - 2.0 * b * s,
        12 => @min(1.0, b + s),
        else => @max(0.0, b - s),
    };
}

pub fn draw(out: c.Pix, ins: []const c.Pix, w: []const u32) error{Refused}!void {
    try c.version(name, w, version);
    const m = try c.int(&params, w, 1);
    const op = try c.flt(&params, w, 2);
    for (0..out.w * out.h) |k| {
        const b = c.getc(ins[0], k);
        const s = c.getc(ins[1], k);
        const t = if (ins.len >= 3) op * c.grey(ins[2], k) else op;
        c.putc(out, k, .{
            c.lerp(b[0], mode(m, b[0], s[0]), t),
            c.lerp(b[1], mode(m, b[1], s[1]), t),
            c.lerp(b[2], mode(m, b[2], s[2]), t),
            c.lerp(b[3], s[3], t),
        });
    }
}
