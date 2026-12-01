//! modern: the operators beyond werkkzeug3's, as classes of their own beside Farbrausch's: the ones the fitter
//! builds with (Noise, Cells, Tiles, Ramp, Layer, Shade, Scatter, Wear, Tint, and Quad, Grid and Stack, which lay
//! whole procedures), then this tree's own (src/ops/: Blend, Levels, Warp, SlopeBlur, and ColorMatrix, which is OpenKTG's).
//!
//! They are the edition's own operators (the "procedures from pixels" work, fitter/pixels/ops/, BSD 2-clause),
//! carried unchanged: this file only gives them a place in the core. Each has a class id above every id of
//! werkkzeug3, a row in the operator table made from its own parameter table, and is drawn by its own code on
//! werkkzeug's pictures. In a .k file such an operator stands in the page's stream like any other, with its
//! own class id; werkkzeug3 itself knows no such class and shows it as an error operator (WerkOp::Init takes
//! class 0x04 for an id FindWerkClass does not know).
//!
//! A modern operator has no size of its own: it draws at the canvas the drawing is asked for, 512 pixels when
//! nothing else is said. Operators that read their neighbourhood (Shade, Wear) are drawn on a margin that is
//! cut away at the end, as the fitter draws them.
const std = @import("std");
pub const ops = @import("modernops");
const gen = @import("optable");
const own = @import("ops/own.zig");

/// Every modern operator: the fitter's list in its own order, then this tree's own, then the fitter's later ones
/// (row 1022: Carve, Swirl). An operator keeps its place for good (its class id is its place), so new ones are
/// added at the end.
pub const all = ops.list ++ own.list ++ ops.later;

/// The first class id; the operators follow in the order of `all`.
pub const base: u32 = 0x5300;
pub const count: usize = all.len;
pub const default_canvas: u32 = 512;
pub const min_canvas: u32 = 16;
pub const max_canvas: u32 = 8192;

fn paramsAt(comptime k: usize) []const ops.c.Param {
    return &all[k].params;
}
fn nameAt(comptime k: usize) [:0]const u8 {
    return all[k].name;
}
fn inputsAt(comptime k: usize) u8 {
    return all[k].inputs;
}
/// the words operator k stores at a version
fn wordsFor(k: usize, ver: u32) usize {
    inline for (all, 0..) |m, i| {
        if (i == k) {
            if (@hasDecl(m, "wordCount")) return m.wordCount(ver);
            return m.params.len;
        }
    }
    unreachable;
}

pub fn isModern(class: u32) bool {
    return class >= base and class < base + count;
}

/// The most inputs any modern operator takes (a Grid of eight by four tiles, row 1022 continuation 4).
pub const most_inputs = 32;

fn maxInputs(comptime k: usize) u16 {
    const name = nameAt(k);
    if (std.mem.eql(u8, name, "Grid")) return ops.grid.MAXT;
    if (std.mem.eql(u8, name, "Stack")) return ops.stack.MAXL;
    // a Scatter's second input is its seed's picture, a Wear's its source, a Shade's (version 2) the relief
    const extra: u16 = if (std.mem.eql(u8, name, "Scatter") or std.mem.eql(u8, name, "Wear") or std.mem.eql(u8, name, "Shade")) 1 else 0;
    if (@hasDecl(all[k], "max_inputs")) return all[k].max_inputs;
    return inputsAt(k) + extra;
}

/// Whether the class is the modern operator of that name.
pub fn isA(class: u32, comptime name: []const u8) bool {
    inline for (0..count) |k| {
        if (comptime std.mem.eql(u8, nameAt(k), name)) return class == base + k;
    }
    @compileError("no modern operator " ++ name);
}

/// Quad, Grid and Stack lay whole procedures, each drawn on a canvas of its own: a procedure's last operator.
pub fn laysProcedures(class: u32) bool {
    return isA(class, "Quad") or isA(class, "Grid") or isA(class, "Stack");
}

/// How far, in parts of the picture, an operator's neighbourhood reaches (0 when it reads only its own place).
pub fn reachOf(class: u32, w: []const u32) f32 {
    if (!isModern(class) or w.len == 0) return 0;
    const k = class - base;
    const n = @min(w.len, wordsFor(k, w[0]));
    inline for (all, 0..) |m, i| {
        if (i == k) return m.margin(w[0..n]);
    }
    return 0;
}

fn columnOf(comptime k: usize) u32 {
    // werkkzeug3's own columns for textures: 0x81 makes a picture, 0x82 changes one, 0x83 joins several
    return switch (inputsAt(k)) {
        0 => 0x81,
        1 => 0x82,
        else => 0x83,
    };
}

fn totalParams() usize {
    comptime {
        var n: usize = 0;
        for (0..count) |k| n += paramsAt(k).len;
        return n;
    }
}

/// The parameter lines, in the table's shape.
pub const params: [totalParams()]gen.Param = blk: {
    @setEvalBranchQuota(200000);
    var out: [totalParams()]gen.Param = undefined;
    var n: usize = 0;
    for (0..count) |k| {
        for (paramsAt(k)) |p| {
            const def = [1]f64{p.def};
            const d = def;
            out[n] = .{
                .kind = switch (p.kind) {
                    .int => .int,
                    .float => .float,
                    .rgba => .rgba,
                    .cycle => .cycle,
                },
                .label = p.label,
                .offset = @intCast(p.offset),
                .zones = 1,
                .def = &d,
                .min = p.min,
                .max = p.max,
                .step = if (p.step != 0) p.step else if (p.kind == .float) 0.01 else 1,
                .choices = p.choices,
            };
            n += 1;
        }
    }
    break :blk out;
};

/// The classes, in the table's shape; `first_param` counts from `first` (the place of `params` in the whole table).
pub fn classes(comptime first: u32) [count]gen.Class {
    comptime {
        @setEvalBranchQuota(200000);
        var out: [count]gen.Class = undefined;
        var n: u32 = first;
        for (0..count) |k| {
            const P = paramsAt(k);
            const kinds = ops.kindsOf(P);
            const mx = maxInputs(k);
            var in: [mx]u8 = undefined;
            for (&in) |*x| x.* = 1;
            const ins = in;
            out[k] = .{
                .name = nameAt(k),
                .id = base + @as(u32, @intCast(k)),
                .output = 1,
                .min_inputs = inputsAt(k),
                .max_inputs = mx,
                .conv = @as(u32, @intCast(P.len)) | (@as(u32, mx) << 8),
                .column = columnOf(k),
                .shortcut = 0,
                .packing = kinds,
                .first_param = n,
                .param_count = @intCast(P.len),
                .inputs = &ins,
                .links = &.{},
            };
            n += @intCast(P.len);
        }
        return out;
    }
}

pub fn nameOf(class: u32) []const u8 {
    inline for (0..count) |k| {
        if (class == base + k) return nameAt(k);
    }
    return "?";
}

/// How many parameter words an operator of this class holds in a document: its whole table, whatever its
/// version (an earlier version reads the first words only).
pub fn wordCount(class: u32) usize {
    inline for (0..count) |k| {
        if (class == base + k) return paramsAt(k).len;
    }
    return 0;
}

/// How many words an operator of this class holds at a version (0 for a version it does not have).
pub fn wordsAt(class: u32, ver: u32) usize {
    if (!isModern(class) or ver == 0) return 0;
    return wordsFor(class - base, ver);
}

pub const Picture = struct { data: [*]u16, w: usize, h: usize };

pub fn canvasSide() usize {
    return ops.c.cv.w;
}

/// Draw one modern operator into `out` (a picture of the canvas's size, zeroed). The sentence of a refusal is
/// written to `err` and its length returned; null when it drew.
pub fn draw(class: u32, w: []const u32, ins: []const Picture, out: Picture, err: []u8) ?usize {
    const k: usize = class - base;
    const say = struct {
        fn f(e: []u8, comptime fmt: []const u8, args: anytype) usize {
            const s = std.fmt.bufPrint(e, fmt, args) catch return 0;
            return s.len;
        }
    }.f;
    const cv = ops.c.cv;
    var pins: [most_inputs]ops.c.Pix = undefined;
    if (ins.len > pins.len) return say(err, "{s} takes at most {d} inputs, the graph gives {d}", .{ nameOf(class), pins.len, ins.len });
    for (ins, 0..) |p, i| {
        pins[i] = .{ .d = p.data, .w = p.w, .h = p.h };
        // every input is drawn on the canvas, except a Scatter's seed (its second input), which is a small picture
        const is_seed = std.mem.eql(u8, nameOf(class), "Scatter") and i == 1;
        if (!is_seed and (p.w != cv.w or p.h != cv.h))
            return say(err, "{s}: input {d} is {d}x{d} and the canvas is {d}x{d}; an operator of werkkzeug3 above a modern one must make a picture of the canvas's size", .{ nameOf(class), i + 1, p.w, p.h, cv.w, cv.h });
    }
    if (w.len == 0 or w[0] == 0) return say(err, "{s} has no version word (the first word must say the version)", .{nameOf(class)});
    var need: usize = 0;
    var most: usize = 0;
    inline for (0..count) |i| {
        if (i == k) {
            need = inputsAt(i);
            most = maxInputs(i);
        }
    }
    if (ins.len < need or ins.len > most) return say(err, "{s} takes {d} to {d} inputs, the graph gives {d}", .{ nameOf(class), need, most, ins.len });
    const n = @min(w.len, wordsFor(k, w[0]));
    const po: ops.c.Pix = .{ .d = out.data, .w = out.w, .h = out.h };
    var r: error{Refused}!void = {};
    inline for (all, 0..) |m, i| {
        if (i == k) r = m.draw(po, pins[0..ins.len], w[0..n]);
    }
    r catch return say(err, "{s}", .{ops.c.err_buf[0..ops.c.err_len]});
    return null;
}
