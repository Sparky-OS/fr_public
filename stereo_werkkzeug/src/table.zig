//! table: questions to the operator table that tools/gen_optable.zig makes from Farbrausch's sources.
const std = @import("std");
pub const gen = @import("optable");

pub const modern = @import("modern.zig");
pub const extra = @import("extra.zig");

pub const Class = gen.Class;
pub const Param = gen.Param;

/// Every class and every parameter line: Farbrausch's, from their own sources, then the modern operators', then
/// the ones of fr_public pull request #108.
pub const params = gen.params ++ modern.params ++ extra.params;
pub const classes = gen.classes ++ modern.classes(gen.params.len) ++ extra.classes(gen.params.len + modern.params.len);

pub const kc_bitmap = 1;
pub const kc_any = 255;
pub const class_load = 0x01;
pub const class_store = 0x02;
pub const class_nop = 0x03;
pub const class_text = 0x31;
pub const class_export = 0x41;

pub fn byId(id: u32) ?*const Class {
    for (&classes) |*c| if (c.id == id) return c;
    return null;
}

/// The class of that name. werkkzeug3 gives several classes one name when they make different kinds of thing
/// (Merge, Blur, Color, Grid ...): the one that makes a picture is taken first, then the first in the table.
pub fn byName(name: []const u8) ?*const Class {
    for (&classes) |*c| if (c.output == kc_bitmap and std.mem.eql(u8, c.name, name)) return c;
    for (&classes) |*c| if (std.mem.eql(u8, c.name, name)) return c;
    return null;
}

pub fn paramsOf(c: *const Class) []const Param {
    return params[c.first_param .. c.first_param + c.param_count];
}

pub const WordKind = enum { int, float, colour };

fn packingKind(ch: u8) WordKind {
    return switch (ch) {
        'f', 'e', 'g', 'F', 'E', 'G' => .float,
        'c', 'C' => .colour,
        else => .int,
    };
}

/// How the parameter word `index` of an operator of this class is written in text. The packing string has one
/// letter per word; where it does not cover the word, the parameter panel's line for that word decides.
pub fn wordKind(c: *const Class, index: usize, word_count: usize) WordKind {
    if (c.packing.len == word_count and index < c.packing.len) return packingKind(c.packing[index]);
    for (paramsOf(c)) |p| {
        if (p.offset < 0) continue;
        const o: usize = @intCast(p.offset);
        const z: usize = @intCast(@max(p.zones, 1));
        if (index < o or index >= o + z) continue;
        switch (p.kind) {
            .float, .angles, .pos2d => return .float,
            .rgba => return .colour,
            .int, .cycle, .boolean, .mask, .flags => return .int,
            else => {},
        }
    }
    return .int;
}

/// The panel's label for a parameter word, or "" when no line of the panel covers it.
pub fn wordLabel(c: *const Class, index: usize) struct { label: []const u8, zone: usize, zones: usize } {
    for (paramsOf(c)) |p| {
        if (p.offset < 0) continue;
        switch (p.kind) {
            .int, .float, .angles, .pos2d, .rgba, .cycle, .boolean, .mask, .flags => {},
            else => continue,
        }
        const o: usize = @intCast(p.offset);
        const z: usize = if (p.kind == .mask) 1 else @intCast(@max(p.zones, 1));
        if (index >= o and index < o + z) return .{ .label = p.label, .zone = index - o, .zones = z };
    }
    return .{ .label = "", .zone = 0, .zones = 0 };
}

/// The parameter words of a new operator of this class, as werkkzeug3's panel sets them the first time.
pub fn defaultWords(c: *const Class, out: []u32) void {
    @memset(out, 0);
    for (paramsOf(c)) |p| {
        if (p.offset < 0 or p.def.len == 0) continue;
        const o: usize = @intCast(p.offset);
        const set = struct {
            fn f(dst: []u32, i: usize, v: f64, as_float: bool) void {
                if (i >= dst.len or std.math.isNan(v)) return;
                if (as_float) {
                    dst[i] = @bitCast(@as(f32, @floatCast(v)));
                } else {
                    const clamped = std.math.clamp(v, -2147483648.0, 4294967295.0);
                    dst[i] = if (clamped < 0) @bitCast(@as(i32, @intFromFloat(clamped))) else @intFromFloat(clamped);
                }
            }
        }.f;
        switch (p.kind) {
            .float, .angles, .pos2d => for (0..@intCast(@max(p.zones, 1))) |z| set(out, o + z, p.def[0], true),
            .int => for (0..@intCast(@max(p.zones, 1))) |z| set(out, o + z, p.def[0], false),
            // several lines of flags can share a word, each owning some of its bits
            .rgba, .cycle, .boolean, .mask, .flags => if (o < out.len and !std.math.isNan(p.def[0])) {
                out[o] |= @intFromFloat(std.math.clamp(p.def[0], 0, 4294967295.0));
            },
            .defaults => for (p.def, 0..) |v, z| set(out, o + z, v, true),
            else => {},
        }
    }
}

test "table" {
    const c = byName("Perlin").?;
    try std.testing.expectEqual(@as(u32, 0x22), c.id);
    var w: [11]u32 = undefined;
    defaultWords(c, &w);
    try std.testing.expectEqual(@as(u32, 9), w[0]);
    try std.testing.expectEqual(@as(u32, 0xffffffff), w[10]);
}
