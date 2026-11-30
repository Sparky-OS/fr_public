//! Carve (version 1, row 1022): a surface's height cut down where its own picture is darker than the picture around
//! it. Daniel Campos Ramos, 30 November 2026, on bark: "the dark parts on the photocraft are sunk, the depth should
//! reflect that"; "it is a tree texture, and so it's dark colors as I said are fissures on it"; "the tree fissures
//! are different, they can be softnened in one side and 90 degree, or even negative degree, deppending on the
//! texture orientation and shadow levels of the dark part".
//! The height becomes the level (the surface, where a kind's relief has no parallax) less the depth times the cut;
//! the cut is how much darker a place is than the mean of its neighbourhood (a box of `around` each way), in a straight
//! line from `hi` (no cut) down to `lo` (the whole depth). So a fissure sinks as deep as it is dark, and each of its
//! two walls has the slope of the shading on that side of it: a dark part that fades slowly
//! gives a soft wall, one that ends sharply a steep one, fissure by fissure, as the picture draws them. A height
//! cannot overhang: the steepest wall it holds is upright. The darkness is the second input's when there is one,
//! else the material's own. The colour is the material's, unchanged.
//! Bounded: one box blur of exact sums (common.boxBlur); the drawing gives it a margin of `around`.
const std = @import("std");
const c = @import("common.zig");

pub const name = "Carve";
pub const version: u32 = 1;
pub const inputs: u8 = 1; // the material; a second input is the picture whose darkness is read
pub const max_inputs: u16 = 2;
pub const params = [_]c.Param{
    .{ .kind = .int, .label = "version", .offset = 0, .def = 1, .min = 1, .max = 1 },
    .{ .kind = .float, .label = "level", .offset = 1, .def = 0.5, .min = 0, .max = 1, .step = 0.01 },
    .{ .kind = .float, .label = "depth", .offset = 2, .def = 0.5, .min = 0, .max = 1, .step = 0.01 },
    .{ .kind = .float, .label = "around", .offset = 3, .def = 0.02, .min = 0.001, .max = 0.1, .step = 0.001 },
    .{ .kind = .float, .label = "lo", .offset = 4, .def = -0.08, .min = -1, .max = 1, .step = 0.005 },
    .{ .kind = .float, .label = "hi", .offset = 5, .def = -0.01, .min = -1, .max = 1, .step = 0.005 },
};

pub fn margin(w: []const u32) f32 {
    return c.f32of(w[3]);
}

pub fn draw(out: c.Pix, ins: []const c.Pix, w: []const u32) error{Refused}!void {
    try c.version(name, w, version);
    const level = try c.flt(&params, w, 1);
    const depth = try c.flt(&params, w, 2);
    const around = try c.flt(&params, w, 3);
    const lo = try c.flt(&params, w, 4);
    const hi = try c.flt(&params, w, 5);
    const W = out.w;
    const H = out.h;
    const n = W * H;
    const alloc = std.heap.c_allocator;
    const src = alloc.alloc(i32, n) catch return c.refuse("{s}: no memory for a {d}x{d} picture", .{ name, W, H });
    defer alloc.free(src);
    const from = if (ins.len >= 2) ins[1] else ins[0];
    for (0..n) |i| src[i] = @intFromFloat(@floor(c.grey(from, i) * 32767.0 + 0.5));
    const bl = alloc.alloc(f32, n) catch return c.refuse("{s}: no memory for a {d}x{d} picture", .{ name, W, H });
    defer alloc.free(bl);
    const tmp = alloc.alloc(i64, n) catch return c.refuse("{s}: no memory for a {d}x{d} picture", .{ name, W, H });
    defer alloc.free(tmp);
    // the neighbourhood in whole pixels of this canvas (a tenth of the picture at most: 819 pixels at 8192)
    const r: usize = @intFromFloat(@floor(around / c.cv.px() + 0.5));
    c.boxBlur(src, bl, tmp, W, H, @max(1, r));
    for (0..n) |k| {
        const d = (@as(f32, @floatFromInt(src[k])) - bl[k]) / 32767.0;
        // lo below hi: the whole depth below lo, none above hi, in a straight line between; with lo at or above hi
        // the cut is a step at lo
        const cut = if (hi > lo) c.clamp01((hi - d) / (hi - lo)) else (if (d <= lo) @as(f32, 1) else 0);
        const o = c.getc(ins[0], k);
        c.putc(out, k, .{ o[0], o[1], o[2], level - depth * cut });
    }
}
