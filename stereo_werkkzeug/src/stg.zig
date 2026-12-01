//! stg: one texture's operators in the edition's two portable forms, typed text and the packed graph "STG2".
//!
//! Both forms are those of the edition's stereo texture module (ORDER 503, src/stereotex.zig), which draws
//! them in a browser: typed text is one operator per line, `NAME OPERATOR INPUTS VALUES...`, optionally
//! followed by `lit NAME`, `height NAME` or `height luma`, `depth SUNK POP BLACK SURFACE WHITE` and
//! `edge wrap|cut`; STG2 is the same in bytes. The operator numbers and the kind of every value are that
//! module's table, repeated here in its order, because the packed form stores an operator as its number.
//! A graph packed here is byte for byte what that module packs from the same text (tests/run-all.sh).
//!
//! Text is the one operator with strings. In typed text they follow its values in quotes, written as JSON writes
//! a string, as the fitter's own scripts write them (ORDER 508): the text, the font's name, and for version 2
//! (twelve values: any font, any character) the variable font's axis values. werkkzeug3's own Text holds 8-bit
//! strings (each character of the typed string is one byte); version 2 holds UTF-8. In the packed form a graph
//! with a Text sets a flag of the header and carries, after its operators, every Text's three strings and what
//! the document keeps about its fonts; a graph without a Text packs to the bytes it always did.
//!
//! The operators after the module's table (the modern ones, those of pull request #108 and Text version 2) are
//! numbered and packed by a table that has changed: an operator was added (Carve and Swirl) and versions added
//! words (Quad, Grid, Tiles). Each table is a generation (`gens`). Since row 1012 a graph that holds such an
//! operator says its generation in the header (a flag and one byte), and is read by that generation's table; a
//! graph written before that says none, and is read by every generation that reads it: when they all read the same
//! graph it is that graph, when two read different graphs, or none reads it, it is refused with a sentence. A graph
//! of the module's operators only packs to the bytes it always did, which every generation reads alike.
const std = @import("std");
const msg = @import("msg.zig");
const graph = @import("graph.zig");
const table = @import("table.zig");
const modern = @import("modern.zig");
const kfile = @import("kfile.zig");

const Alloc = std.mem.Allocator;
const Refused = msg.Refused;
const Flat = graph.Flat;

pub const magic = "STG2";
const header_len = 19;
pub const max_ops = 250;
pub const max_inputs = 32; // a Grid of 32 tiles (row 1022, continuation 4); a byte holds the count
pub const name_len = 24;
pub const height_none: u8 = 0xff;
pub const height_luma: u8 = 0xfe;
const any_inputs = 0xff;

/// i a whole number, f a decimal, c a colour; `class` is werkkzeug3's class id (0x03, Nop, for Pass).
const Entry = struct { name: []const u8, pack: []const u8, inputs: u8, class: u32 };
/// The stereo texture module's table, then the modern operators (src/modern.zig) and the ones of pull request
/// #108 (src/extra.zig) with numbers after it: a graph without them packs to the bytes that module packs.
pub const entries = module_entries ++ modernEntries() ++ extraEntries() ++ [_]Entry{text2_entry};
/// the most values one operator packs (a Grid of version 3: 71, row 1022 continuation 4)
const max_values = blk: {
    var m: usize = 0;
    for (entries) |e| m = @max(m, e.pack.len);
    break :blk m;
};
/// Text version 2 (the edition's extension, ORDER 508): werkkzeug3's nine words, then the version (2), the font's
/// colour palette and the glyph form. It has the last number, after every other operator's.
const text2_entry: Entry = .{ .name = "Text", .pack = "ffffciiffiii", .inputs = 1, .class = 0x31 };
const text2_index: u8 = entries.len - 1;
const flag_strings: u8 = 4;
/// the graph says the generation of its table in the byte after the header (row 1012)
const flag_generation: u8 = 8;

/// One table of the operators after the module's: how many modern operators it numbered (17 before Carve and Swirl,
/// which came after the core's own and moved the operators of pull request #108 and Text version 2 two numbers up),
/// and how many values Tiles, Quad and Grid packed. Every other operator packs as today, and an older packing is
/// the start of today's (a version adds its words at the end), as the older programs' own `wz classes` show.
const Gen = struct { modern: u8, tiles: u8, quad: u8, grid: u8, since: []const u8 };
const gens = [_]Gen{
    .{ .modern = 17, .tiles = 28, .quad = 7, .grid = 21, .since = "row 514, 18d2502 and before" },
    .{ .modern = 17, .tiles = 28, .quad = 8, .grid = 22, .since = "a tile's margin, 38c6fa9 (29 November 2026)" },
    .{ .modern = 19, .tiles = 28, .quad = 8, .grid = 22, .since = "Carve and Swirl, 451d3ae (30 November 2026)" },
    .{ .modern = 19, .tiles = 32, .quad = 8, .grid = 22, .since = "Tiles version 5, d7b01b3 (30 November 2026)" },
    .{ .modern = 19, .tiles = 32, .quad = 13, .grid = 71, .since = "Quad and Grid version 3, 0ceb0ca (1 December 2026)" },
};
/// The generation this program writes: the last one, which is today's table.
pub const generation: u8 = gens.len;
const class_tiles = modern.base + 2;
const class_quad = modern.base + 9;
const class_grid = modern.base + 10;
/// Today's table of the operators after the module's, as one number. A change to it (an operator added, a version
/// that adds words) needs a new generation in `gens`, or a packed graph written before it would be misread: the
/// build stops until one is added and this number follows it.
const table_hash: u32 = 0x95ac3673;
comptime {
    @setEvalBranchQuota(200000);
    var h = std.hash.Fnv1a_32.init();
    for (entries[module_entries.len..]) |e| {
        h.update(e.name);
        h.update(&.{0});
        h.update(e.pack);
        h.update(&.{ 0, e.inputs });
    }
    const now = gens[gens.len - 1];
    if (h.final() != table_hash or modern.count != now.modern or entries[byClassAt(class_tiles)].pack.len != now.tiles or
        entries[byClassAt(class_quad)].pack.len != now.quad or entries[byClassAt(class_grid)].pack.len != now.grid)
        @compileError(std.fmt.comptimePrint("the packed graph's table of the edition's operators changed (it is 0x{x:0>8} now, 0x{x:0>8} in stg.zig): add a generation to stg.gens for it, then set table_hash", .{ h.final(), table_hash }));
}

fn byClassAt(comptime class: u32) usize {
    for (entries, 0..) |e, i| if (e.class == class) return i;
    unreachable;
}

/// Whether an earlier generation's table gave this operator this many values.
fn olderCount(class: u32, count: usize) bool {
    for (gens[0 .. gens.len - 1]) |t| {
        const c: usize = if (class == class_tiles) t.tiles else if (class == class_quad) t.quad else if (class == class_grid) t.grid else continue;
        if (c == count) return true;
    }
    return false;
}

/// An operator's number in a graph of generation g, as today's number and how many values it packs there; null for
/// a number that generation does not have.
fn entryAt(g: u8, e: u8) ?struct { index: u8, values: u8 } {
    const t = gens[g - 1];
    var i: usize = e;
    if (e >= module_entries.len + t.modern) {
        // after the modern operators: pull request #108's, then Text version 2, moved by the ones added since
        i = @as(usize, e) + (modern.count - t.modern);
        if (e >= module_entries.len + t.modern + table.extra.count + 1) return null;
    }
    if (i >= entries.len) return null;
    const c = entries[i].class;
    const values: usize = if (c == class_tiles) t.tiles else if (c == class_quad) t.quad else if (c == class_grid) t.grid else entries[i].pack.len;
    return .{ .index = @intCast(i), .values = @intCast(values) };
}

fn extraEntries() [table.extra.count]Entry {
    comptime {
        @setEvalBranchQuota(400000);
        var out: [table.extra.count]Entry = undefined;
        for (0..table.extra.count) |k| {
            const cls = table.byId(table.extra.base + k).?;
            out[k] = .{ .name = cls.name, .pack = cls.packing, .inputs = if (cls.min_inputs == cls.max_inputs) @intCast(cls.min_inputs) else any_inputs, .class = cls.id };
        }
        return out;
    }
}

fn modernEntries() [modern.count]Entry {
    comptime {
        @setEvalBranchQuota(100000);
        var out: [modern.count]Entry = undefined;
        for (0..modern.count) |k| {
            const cls = table.byId(modern.base + k).?;
            out[k] = .{ .name = cls.name, .pack = cls.packing, .inputs = if (cls.min_inputs == cls.max_inputs) @intCast(cls.min_inputs) else any_inputs, .class = cls.id };
        }
        return out;
    }
}

const module_entries = [_]Entry{
    .{ .name = "Flat", .pack = "iic", .inputs = 0, .class = 0x21 },
    .{ .name = "Perlin", .pack = "iiiififffcc", .inputs = 0, .class = 0x22 },
    .{ .name = "Cell", .pack = "iiccciiffifif", .inputs = 0, .class = 0x32 },
    .{ .name = "Gradient", .pack = "iiccfffi", .inputs = 0, .class = 0x34 },
    .{ .name = "Bricks", .pack = "iicccffiiiiiff", .inputs = 0, .class = 0x3d },
    .{ .name = "Color", .pack = "ic", .inputs = 1, .class = 0x23 },
    .{ .name = "Range", .pack = "icc", .inputs = 1, .class = 0x35 },
    .{ .name = "Merge", .pack = "i", .inputs = any_inputs, .class = 0x24 },
    .{ .name = "Mask", .pack = "i", .inputs = 3, .class = 0x2a },
    .{ .name = "GlowRect", .pack = "ffffffcffii", .inputs = 1, .class = 0x39 },
    .{ .name = "GlowRectOld", .pack = "ffffffcffii", .inputs = 1, .class = 0x27 },
    .{ .name = "Dots", .pack = "ccii", .inputs = 1, .class = 0x28 },
    .{ .name = "Blur", .pack = "ifff", .inputs = 1, .class = 0x29 },
    .{ .name = "Sharpen", .pack = "ifff", .inputs = 1, .class = 0x38 },
    .{ .name = "HSCB", .pack = "ffff", .inputs = 1, .class = 0x2b },
    .{ .name = "ColorBalance", .pack = "fffffffff", .inputs = 1, .class = 0x3b },
    .{ .name = "Transform", .pack = "fffffiii", .inputs = 1, .class = 0x2c },
    .{ .name = "TransformMul", .pack = "ffffficiic", .inputs = 1, .class = 0x36 },
    .{ .name = "Twirl", .pack = "ffffffi", .inputs = 1, .class = 0x37 },
    .{ .name = "Distort", .pack = "fi", .inputs = 2, .class = 0x2d },
    .{ .name = "Normals", .pack = "fi", .inputs = 1, .class = 0x2e },
    .{ .name = "Light", .pack = "ifffffccfff", .inputs = 1, .class = 0x2f },
    .{ .name = "Bump", .pack = "ifffffccfffcff", .inputs = 2, .class = 0x30 },
    .{ .name = "Unwrap", .pack = "i", .inputs = 1, .class = 0x3c },
    .{ .name = "Bulge", .pack = "f", .inputs = 1, .class = 0x3e },
    .{ .name = "Paste", .pack = "fffffffi", .inputs = 2, .class = 0x43 },
    .{ .name = "Format", .pack = "", .inputs = 1, .class = 0x25 },
    .{ .name = "Pass", .pack = "", .inputs = 1, .class = 0x03 },
    // werkkzeug3's own packing for Text is "eeggcbbgg": position, size and stretch, the colour, the flags and
    // the outer space as whole numbers, the inner space and the leading. (The stereo texture module's table had
    // the stretch and the inner space as whole numbers; it never drew a Text.)
    .{ .name = "Text", .pack = "ffffciiff", .inputs = 1, .class = 0x31 },
};

fn isText2(n: graph.Node) bool {
    return n.class == table.class_text and n.words.len > 9 and n.words[9] != 0;
}

/// The table's entry for an operator of a graph.
fn entryOf(n: graph.Node) ?u8 {
    if (isText2(n)) return text2_index;
    return byClass(n.class);
}

fn byName(name: []const u8) ?u8 {
    for (entries, 0..) |e, i| if (std.mem.eql(u8, e.name, name)) return @intCast(i);
    return null;
}

/// The table's entry for a werkkzeug3 class; Export (0x41) hands its input on and is written as Pass.
fn byClass(class: u32) ?u8 {
    const c: u32 = if (class == 0x41 or class == 0x02) 0x03 else class;
    for (entries, 0..) |e, i| if (e.class == c) return @intCast(i);
    return null;
}

fn word(n: graph.Node, k: usize) u32 {
    return if (k < n.words.len) n.words[k] else 0;
}

fn checkPortable(f: *const Flat) Refused!void {
    if (f.nodes.items.len == 0) return msg.refuse("the graph has no operator", .{});
    if (f.nodes.items.len > max_ops) return msg.refuse("the graph has {d} operators; the portable forms hold {d}", .{ f.nodes.items.len, max_ops });
    for (f.nodes.items, 0..) |n, i| {
        const e = byClass(n.class) orelse return msg.refuse("operator {d} is of class 0x{x}, which the portable forms do not have", .{ i, n.class });
        if (n.input_count > max_inputs) return msg.refuse("operator {d} ({s}) has {d} inputs; the portable forms hold {d}", .{ i, entries[e].name, n.input_count, max_inputs });
        const want = entries[e].inputs;
        if ((want != any_inputs and n.input_count != want) or (want == any_inputs and n.input_count < 1))
            return msg.refuse("operator {d} ({s}) has {d} inputs and takes {d}", .{ i, entries[e].name, n.input_count, if (want == any_inputs) 1 else want });
    }
}

// ---- packed ---------------------------------------------------------------------------------------------------

/// The graph as STG2 bytes; the caller frees them with the graph's allocator.
pub fn pack(f: *const Flat) Refused![]u8 {
    try checkPortable(f);
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(f.a);
    const oom = struct {
        fn no() Refused {
            return msg.oom("the packed graph");
        }
    }.no;
    var h: [header_len]u8 = undefined;
    @memcpy(h[0..4], magic);
    h[4] = @intCast(f.nodes.items.len);
    h[5] = @intCast(f.top);
    h[6] = f.height;
    var has_text = false;
    var edition_ops = false;
    for (f.nodes.items) |n| {
        if (n.class == table.class_text) has_text = true;
        if (entryOf(n).? >= module_entries.len) edition_ops = true;
    }
    h[7] = @as(u8, @intFromBool(f.edge_cut)) | (@as(u8, @intFromBool(f.depth_set)) << 1) | (if (has_text) flag_strings else 0) |
        (if (edition_ops) flag_generation else 0);
    std.mem.writeInt(u32, h[8..12], @bitCast(f.depth[0]), .little);
    std.mem.writeInt(u32, h[12..16], @bitCast(f.depth[1]), .little);
    h[16] = @intFromFloat(f.depth[2]);
    h[17] = @intFromFloat(f.depth[3]);
    h[18] = @intFromFloat(f.depth[4]);
    out.appendSlice(f.a, &h) catch return oom();
    if (edition_ops) out.append(f.a, generation) catch return oom();
    for (f.nodes.items, 0..) |n, i| {
        const e = entryOf(n).?;
        out.append(f.a, e) catch return oom();
        out.append(f.a, @intCast(n.input_count)) catch return oom();
        for (f.inputsOf(i)) |x| out.append(f.a, @intCast(x)) catch return oom();
        for (entries[e].pack, 0..) |kind, k| {
            const w = word(n, k);
            if (kind == 'i') {
                const s: i32 = @bitCast(w);
                var z: u32 = @bitCast((s << 1) ^ (s >> 31));
                while (z >= 0x80) {
                    out.append(f.a, @as(u8, @truncate(z)) | 0x80) catch return oom();
                    z >>= 7;
                }
                out.append(f.a, @truncate(z)) catch return oom();
            } else {
                var b: [4]u8 = undefined;
                std.mem.writeInt(u32, &b, w, .little);
                out.appendSlice(f.a, &b) catch return oom();
            }
        }
    }
    if (has_text) {
        // every Text's three strings, in the operators' order, then what the document keeps about its fonts
        const put16 = struct {
            fn put(o: *std.ArrayList(u8), al: Alloc, t: []const u8) Refused!void {
                if (t.len > 0xffff) return msg.refuse("a text of {d} bytes is longer than the packed graph holds (65535)", .{t.len});
                var b: [2]u8 = undefined;
                std.mem.writeInt(u16, &b, @intCast(t.len), .little);
                o.appendSlice(al, &b) catch return msg.oom("the packed graph");
                o.appendSlice(al, t) catch return msg.oom("the packed graph");
            }
        }.put;
        for (f.nodes.items) |n| {
            if (n.class != table.class_text) continue;
            for (n.strings) |t| try put16(&out, f.a, t);
        }
        var used: usize = 0;
        for (f.fonts) |r| {
            if (fontUsed(f, r.get("key"))) used += 1;
        }
        var cb: [2]u8 = undefined;
        std.mem.writeInt(u16, &cb, @intCast(used), .little);
        out.appendSlice(f.a, &cb) catch return oom();
        for (f.fonts) |r| {
            if (!fontUsed(f, r.get("key"))) continue;
            for (r.f) |x| try put16(&out, f.a, x);
        }
    }
    return out.toOwnedSlice(f.a) catch return oom();
}

/// Whether a Text of the graph names the font with this key.
fn fontUsed(f: *const Flat, key: []const u8) bool {
    for (f.nodes.items) |n| {
        if (n.class == table.class_text and std.mem.eql(u8, n.strings[1], key)) return true;
    }
    return false;
}

fn addNode(f: *Flat, class: u32, words: []const u32, ins: []const u32) Refused!void {
    const w = f.a.dupe(u32, words) catch return msg.oom("the graph");
    f.nodes.append(f.a, .{ .class = class, .op = 0xffffffff, .words = w, .first_input = @intCast(f.inputs.items.len), .input_count = @intCast(ins.len) }) catch {
        if (w.len != 0) f.a.free(w);
        return msg.oom("the graph");
    };
    f.inputs.appendSlice(f.a, ins) catch return msg.oom("the graph");
}

/// Give the last node added its own copy of a string.
fn setString(f: *Flat, k: usize, t: []const u8) Refused!void {
    if (t.len == 0) return;
    const n = &f.nodes.items[f.nodes.items.len - 1];
    n.strings[k] = f.a.dupe(u8, t) catch return msg.oom("the graph");
}

fn checkDepth(d: [5]f32, line_no: usize) Refused!void {
    if (!(d[0] >= 0 and d[1] >= 0) or std.math.isInf(d[0]) or std.math.isInf(d[1])) return msg.refuse("line {d}: depth: sunk {d} and pop {d} are distances: each must be 0 or more, and a number", .{ line_no, d[0], d[1] });
    for (d[2..5]) |l| {
        if (!(l >= 0 and l <= 255) or l != @floor(l)) return msg.refuse("line {d}: depth: the levels black, surface and white are whole numbers 0 to 255, not {d}", .{ line_no, l });
    }
    if (d[0] > 0 and !(d[2] < d[3])) return msg.refuse("line {d}: depth: black ({d}) must be below surface ({d}) when something sinks", .{ line_no, d[2], d[3] });
    if (d[1] > 0 and !(d[3] < d[4])) return msg.refuse("line {d}: depth: surface ({d}) must be below white ({d}) when something pops", .{ line_no, d[3], d[4] });
}

pub fn unpack(a: Alloc, b: []const u8) Refused!Flat {
    if (b.len >= 3 and std.mem.eql(u8, b[0..3], "STG") and (b.len < 4 or b[3] != '2'))
        return msg.refuse("these bytes are a packed graph of another version ({s}); this reads STG2", .{b[0..@min(b.len, 4)]});
    if (b.len < header_len or !std.mem.eql(u8, b[0..4], magic)) return msg.refuse("the bytes are not a packed graph (STG2)", .{});
    if (b[7] & 0xf0 != 0) return msg.refuse("the packed graph has flags this version does not know (0x{x})", .{b[7]});
    if (b[7] & flag_generation != 0) {
        if (b.len < header_len + 1) return msg.refuse("the packed graph ends before the generation of its table", .{});
        const g = b[header_len];
        if (g == 0 or g > generation)
            return msg.refuse("the packed graph was written with the table of generation {d}, and this program reads generations 1 to {d}: open it with a newer Stereo Werkkzeug", .{ g, generation });
        return unpackAs(a, b, g, header_len + 1);
    }
    // Written before graphs said their generation (or holding the module's operators only, which every generation
    // reads alike): every generation that reads the bytes must read the same graph. Where they read different
    // graphs, a reading that holds a decimal which is not a number is set aside (no typed text can say one, and an
    // operator read with another generation's numbers takes such values from the wrong bytes); the rest must agree.
    var readings: [gens.len]Flat = undefined;
    var from: [gens.len]u8 = undefined;
    var n: usize = 0;
    defer for (readings[0..n]) |*r| r.deinit();
    var k: usize = gens.len;
    while (k > 0) : (k -= 1) {
        const g: u8 = @intCast(k);
        readings[n] = unpackAs(a, b, g, header_len) catch continue;
        from[n] = g;
        n += 1;
    }
    // no generation reads it: today's reading says why
    if (n == 0) return unpackAs(a, b, generation, header_len);
    var pick: ?usize = null;
    for (0..2) |pass| {
        var first: ?usize = null;
        var other: ?usize = null;
        for (0..n) |i| {
            if (pass == 1 and !decimalsAreNumbers(&readings[i])) continue;
            if (first) |j| {
                if (other == null and !sameGraph(&readings[j], &readings[i])) other = i;
            } else first = i;
        }
        if (first != null and other == null) {
            pick = first;
            break;
        }
        if (pass == 1) {
            const i = first orelse 0;
            const j = other orelse @min(1, n - 1);
            return msg.refuse("the packed graph was written before packed graphs said the generation of their table, and generations {d} and {d} read it as two different graphs: open it with the program that wrote it and save its typed text, which names every operator", .{ from[j], from[i] });
        }
    }
    // hand the chosen reading to the caller and free the others
    const keep = readings[pick.?];
    readings[pick.?] = readings[n - 1];
    n -= 1;
    return keep;
}

/// Whether every decimal of a reading is a number. Typed text cannot say one that is not, so a reading that holds one
/// is set aside when generations read the same bytes as different graphs.
fn decimalsAreNumbers(f: *const Flat) bool {
    for (f.nodes.items) |nd| {
        const e = entries[entryOf(nd) orelse return false];
        for (e.pack, 0..) |kind, j| {
            if (kind == 'f' and j < nd.words.len and !std.math.isFinite(@as(f32, @bitCast(nd.words[j])))) return false;
        }
    }
    return true;
}

/// How many of an operator's words its version uses (a modern operator's first word is its version); the rest are
/// the zeros of a table that grew after it.
fn usedWords(n: graph.Node) usize {
    if (modern.isModern(n.class) and n.words.len > 0) {
        const w = modern.wordsAt(n.class, n.words[0]);
        if (w != 0 and w < n.words.len) return w;
    }
    return n.words.len;
}

/// Whether two readings of the same bytes are the same graph: the same operators, inputs, used values, strings,
/// fonts and stereo fields.
fn sameGraph(x: *const Flat, y: *const Flat) bool {
    if (x.nodes.items.len != y.nodes.items.len or x.top != y.top or x.height != y.height or x.edge_cut != y.edge_cut or
        x.depth_set != y.depth_set or x.fonts.len != y.fonts.len) return false;
    for (x.depth, y.depth) |p, q| if (@as(u32, @bitCast(p)) != @as(u32, @bitCast(q))) return false;
    for (x.nodes.items, y.nodes.items, 0..) |m, n, i| {
        if (m.class != n.class or m.input_count != n.input_count or !std.mem.eql(u32, x.inputsOf(i), y.inputsOf(i))) return false;
        for (0..@max(usedWords(m), usedWords(n))) |j| if (word(m, j) != word(n, j)) return false;
        for (m.strings, n.strings) |s, t| if (!std.mem.eql(u8, s, t)) return false;
    }
    for (x.fonts, y.fonts) |r, s| for (r.f, s.f) |p, q| if (!std.mem.eql(u8, p, q)) return false;
    return true;
}

/// The packed graph read with the table of generation g, its operators from byte `start` on.
fn unpackAs(a: Alloc, b: []const u8, g: u8, start: usize) Refused!Flat {
    var f: Flat = .{ .a = a, .owns_words = true };
    errdefer f.deinit();
    const count = b[4];
    if (count == 0) return msg.refuse("the packed graph has no operator", .{});
    if (count > max_ops) return msg.refuse("the packed graph counts {d} operators; the form holds {d}", .{ count, max_ops });
    f.edge_cut = b[7] & 1 != 0;
    f.depth_set = b[7] & 2 != 0;
    const has_strings = b[7] & flag_strings != 0;
    f.depth = .{ @bitCast(std.mem.readInt(u32, b[8..12], .little)), @bitCast(std.mem.readInt(u32, b[12..16], .little)), @floatFromInt(b[16]), @floatFromInt(b[17]), @floatFromInt(b[18]) };
    if (!std.math.isFinite(f.depth[0]) or !std.math.isFinite(f.depth[1])) return msg.refuse("the packed graph's depth is not a number", .{});
    try checkDepth(f.depth, 0);
    var p: usize = start;
    var words: [max_values]u32 = undefined;
    var ins: [max_inputs]u32 = undefined;
    for (0..count) |i| {
        if (p + 2 > b.len) return msg.refuse("the packed graph ends inside operator #{d}", .{i});
        const e = b[p];
        const nin = b[p + 1];
        p += 2;
        const at = entryAt(g, e) orelse return msg.refuse("operator #{d}: the number {d} is not an operator", .{ i, e });
        const full = entries[at.index];
        const info: Entry = .{ .name = full.name, .pack = full.pack[0..at.values], .inputs = full.inputs, .class = full.class };
        if (nin > max_inputs or p + nin > b.len) return msg.refuse("operator #{d} ({s}): bad input list", .{ i, info.name });
        if ((info.inputs != any_inputs and nin != info.inputs) or (info.inputs == any_inputs and nin < 1))
            return msg.refuse("operator #{d} ({s}): takes {d} input(s), the graph gives {d}", .{ i, info.name, info.inputs, nin });
        for (0..nin) |k| {
            if (b[p + k] >= i) return msg.refuse("operator #{d} ({s}): input {d} is not defined above it", .{ i, info.name, b[p + k] });
            ins[k] = b[p + k];
        }
        p += nin;
        for (info.pack, 0..) |kind, k| {
            if (kind == 'i') {
                var z: u32 = 0;
                var sh: u6 = 0;
                while (true) {
                    if (p >= b.len or sh > 28) return msg.refuse("operator #{d} ({s}): a whole number is cut short", .{ i, info.name });
                    const c = b[p];
                    p += 1;
                    z |= @as(u32, c & 0x7f) << @intCast(sh);
                    if (c & 0x80 == 0) break;
                    sh += 7;
                }
                const s: i32 = @bitCast(z >> 1);
                words[k] = @bitCast(s ^ -@as(i32, @intCast(z & 1)));
            } else {
                if (p + 4 > b.len) return msg.refuse("operator #{d} ({s}): a value is cut short", .{ i, info.name });
                words[k] = std.mem.readInt(u32, b[p..][0..4], .little);
                p += 4;
            }
        }
        if (info.class == table.class_text and !has_strings) return msg.refuse("operator #{d} is a Text and the packed graph carries no strings", .{i});
        try addNode(&f, info.class, words[0..info.pack.len], ins[0..nin]);
    }
    if (has_strings) {
        const take16 = struct {
            fn take(bytes: []const u8, at: *usize) Refused![]const u8 {
                if (at.* + 2 > bytes.len) return msg.refuse("the packed graph ends inside its strings or its fonts", .{});
                const n: usize = std.mem.readInt(u16, bytes[at.*..][0..2], .little);
                at.* += 2;
                if (at.* + n > bytes.len) return msg.refuse("the packed graph ends inside its strings or its fonts", .{});
                at.* += n;
                return bytes[at.* - n .. at.*];
            }
        }.take;
        for (f.nodes.items) |*n| {
            if (n.class != table.class_text) continue;
            for (0..graph.max_strings) |k| {
                const t = try take16(b, &p);
                if (t.len != 0) n.strings[k] = a.dupe(u8, t) catch return msg.oom("the graph");
            }
        }
        if (p + 2 > b.len) return msg.refuse("the packed graph ends inside its strings or its fonts", .{});
        const nf: usize = std.mem.readInt(u16, b[p..][0..2], .little);
        p += 2;
        if (nf > kfile.fonts_max) return msg.refuse("{d} fonts are named; a document holds at most {d}", .{ nf, kfile.fonts_max });
        if (nf != 0) {
            const list = a.alloc(kfile.FontRec, nf) catch return msg.oom("the graph");
            for (list) |*r| r.* = .{};
            f.fonts = list;
            f.owns_fonts = true;
            for (list) |*r| {
                for (0..kfile.FontRec.field_count) |k| {
                    const t = try take16(b, &p);
                    if (t.len != 0) r.f[k] = a.dupe(u8, t) catch return msg.oom("the graph");
                }
            }
        }
    }
    if (p != b.len) return msg.refuse("{d} bytes follow the packed graph", .{b.len - p});
    f.top = b[5];
    f.height = b[6];
    if (f.top >= count) return msg.refuse("the packed graph's lit operator {d} does not exist", .{f.top});
    if (f.height != height_none and f.height != height_luma and f.height >= count) return msg.refuse("the packed graph's height operator {d} does not exist", .{f.height});
    return f;
}

// ---- typed text --------------------------------------------------------------------------------------------------

fn parseValue(kind: u8, s: []const u8, line: usize, opname: []const u8) Refused!u32 {
    switch (kind) {
        'c' => {
            const t = std.mem.trimStart(u8, s, "#");
            return std.fmt.parseInt(u32, t, 16) catch msg.refuse("line {d}: {s}: \"{s}\" is not a colour (#aarrggbb)", .{ line, opname, s });
        },
        'f' => {
            const d = std.fmt.parseFloat(f64, s) catch return msg.refuse("line {d}: {s}: \"{s}\" is not a decimal number", .{ line, opname, s });
            if (!std.math.isFinite(d)) return msg.refuse("line {d}: {s}: \"{s}\" is not a finite number", .{ line, opname, s });
            const v: f32 = @floatCast(d);
            return @bitCast(v);
        },
        else => {
            const v = std.fmt.parseInt(i64, s, 10) catch return msg.refuse("line {d}: {s}: \"{s}\" is not a whole number", .{ line, opname, s });
            if (v < -2147483648 or v > 4294967295) return msg.refuse("line {d}: {s}: \"{s}\" does not fit 32 bits", .{ line, opname, s });
            return @truncate(@as(u64, @bitCast(v)));
        },
    }
}

/// A string in quotes, as JSON writes one, to its bytes. `eight_bit`: each character is one byte (werkkzeug3's
/// own Text: Windows code page 1252, the byte's number as the character's); otherwise the bytes are UTF-8.
fn unquote(q: []const u8, eight_bit: bool, out: []u8, line_no: usize) Refused![]const u8 {
    var n: usize = 0;
    var i: usize = 1;
    const end = q.len - 1;
    while (i < end) {
        var cp: u21 = 0;
        if (q[i] == '\\') {
            if (i + 1 >= end) return msg.refuse("line {d}: a string in quotes is not written as JSON writes one (UTF-8; the escapes are \\\" \\\\ \\n \\r \\t and \\u with four hexadecimal digits)", .{line_no});
            const c = q[i + 1];
            i += 2;
            switch (c) {
                '"' => cp = '"',
                '\\' => cp = '\\',
                '/' => cp = '/',
                'b' => cp = 8,
                'f' => cp = 12,
                'n' => cp = '\n',
                'r' => cp = '\r',
                't' => cp = '\t',
                'u' => {
                    if (i + 4 > end) return msg.refuse("line {d}: a string in quotes is not written as JSON writes one (UTF-8; the escapes are \\\" \\\\ \\n \\r \\t and \\u with four hexadecimal digits)", .{line_no});
                    var v: u21 = std.fmt.parseInt(u16, q[i .. i + 4], 16) catch return msg.refuse("line {d}: a string in quotes is not written as JSON writes one (UTF-8; the escapes are \\\" \\\\ \\n \\r \\t and \\u with four hexadecimal digits)", .{line_no});
                    i += 4;
                    if (v >= 0xd800 and v < 0xdc00 and i + 6 <= end and q[i] == '\\' and q[i + 1] == 'u') {
                        const lo = std.fmt.parseInt(u16, q[i + 2 .. i + 6], 16) catch 0;
                        if (lo >= 0xdc00 and lo < 0xe000) {
                            v = 0x10000 + ((v - 0xd800) << 10) + (lo - 0xdc00);
                            i += 6;
                        }
                    }
                    cp = v;
                },
                else => return msg.refuse("line {d}: a string in quotes is not written as JSON writes one (UTF-8; the escapes are \\\" \\\\ \\n \\r \\t and \\u with four hexadecimal digits)", .{line_no}),
            }
        } else {
            const len = std.unicode.utf8ByteSequenceLength(q[i]) catch return msg.refuse("line {d}: a string in quotes is not written as JSON writes one (UTF-8; the escapes are \\\" \\\\ \\n \\r \\t and \\u with four hexadecimal digits)", .{line_no});
            if (i + len > end) return msg.refuse("line {d}: a string in quotes is not written as JSON writes one (UTF-8; the escapes are \\\" \\\\ \\n \\r \\t and \\u with four hexadecimal digits)", .{line_no});
            cp = std.unicode.utf8Decode(q[i .. i + len]) catch return msg.refuse("line {d}: a string in quotes is not written as JSON writes one (UTF-8; the escapes are \\\" \\\\ \\n \\r \\t and \\u with four hexadecimal digits)", .{line_no});
            i += len;
        }
        if (eight_bit) {
            if (cp > 0xff) return msg.refuse("line {d}: werkkzeug3's own Text holds 8-bit text, and U+{X:0>4} is not one byte; give the Text twelve values (version 2) for any character", .{ line_no, cp });
            if (n + 1 > out.len) return msg.refuse("line {d}: a string is longer than {d} bytes", .{ line_no, out.len });
            out[n] = @intCast(cp);
            n += 1;
        } else {
            if (cp >= 0xd800 and cp < 0xe000) return msg.refuse("line {d}: a string in quotes is not written as JSON writes one (UTF-8; the escapes are \\\" \\\\ \\n \\r \\t and \\u with four hexadecimal digits)", .{line_no});
            var b: [4]u8 = undefined;
            const len = std.unicode.utf8Encode(cp, &b) catch return msg.refuse("line {d}: a string in quotes is not written as JSON writes one (UTF-8; the escapes are \\\" \\\\ \\n \\r \\t and \\u with four hexadecimal digits)", .{line_no});
            if (n + len > out.len) return msg.refuse("line {d}: a string is longer than {d} bytes", .{ line_no, out.len });
            @memcpy(out[n .. n + len], b[0..len]);
            n += len;
        }
    }
    return out[0..n];
}

/// Bytes as a string in quotes. `eight_bit`: each byte is the character of its number; otherwise the bytes are
/// UTF-8 and stay as they are.
fn quote(o: *std.ArrayList(u8), al: Alloc, t: []const u8, eight_bit: bool) Refused!void {
    const oom = struct {
        fn no() Refused {
            return msg.oom("the typed text");
        }
    }.no;
    o.append(al, '"') catch return oom();
    for (t) |c| {
        var b: [8]u8 = undefined;
        const piece: []const u8 = switch (c) {
            '"' => "\\\"",
            '\\' => "\\\\",
            '\n' => "\\n",
            '\r' => "\\r",
            '\t' => "\\t",
            else => blk: {
                if (c < 0x20 or c == 0x7f) break :blk std.fmt.bufPrint(&b, "\\u{x:0>4}", .{c}) catch unreachable;
                if (eight_bit and c >= 0x80) {
                    const len = std.unicode.utf8Encode(c, b[0..4]) catch unreachable;
                    break :blk b[0..len];
                }
                b[0] = c;
                break :blk b[0..1];
            },
        };
        o.appendSlice(al, piece) catch return oom();
    }
    o.append(al, '"') catch return oom();
}

/// Typed text to a graph. The names are kept only while reading: a graph knows its operators by number.
pub fn parseText(a: Alloc, text: []const u8) Refused!Flat {
    var f: Flat = .{ .a = a, .owns_words = true };
    errdefer f.deinit();
    var names: [max_ops][]const u8 = undefined;
    var lit_name: ?[]const u8 = null;
    var height_name: ?[]const u8 = null;
    var line_no: usize = 0;
    var lines = std.mem.splitScalar(u8, text, '\n');
    const find = struct {
        fn among(ns: []const []const u8, n: []const u8) ?u32 {
            for (ns, 0..) |x, i| if (std.mem.eql(u8, x, n)) return @intCast(i);
            return null;
        }
    }.among;
    while (lines.next()) |raw| {
        line_no += 1;
        const t = std.mem.trim(u8, raw, " \t\r\n");
        if (t.len == 0 or t[0] == '#') continue;
        // words between blanks; a string in quotes is one word and may hold blanks; "#!" outside a string
        // starts a remark
        var tok: [max_values + 16][]const u8 = undefined; // a name, an operator, its inputs and every value, room for strings
        var strs: [graph.max_strings][]const u8 = undefined;
        var nt: usize = 0;
        var ns: usize = 0;
        var at: usize = 0;
        while (at < t.len) {
            while (at < t.len and (t[at] == ' ' or t[at] == '\t')) at += 1;
            if (at >= t.len) break;
            if (t[at] == '#' and at + 1 < t.len and t[at + 1] == '!') break;
            const from = at;
            if (t[at] == '"') {
                at += 1;
                while (at < t.len and t[at] != '"') at += if (t[at] == '\\' and at + 1 < t.len) 2 else 1;
                if (at >= t.len) return msg.refuse("line {d}: a quote is never closed", .{line_no});
                at += 1;
                if (ns == strs.len) return msg.refuse("line {d}: more than {d} strings in quotes", .{ line_no, strs.len });
                strs[ns] = t[from..at];
                ns += 1;
                continue;
            }
            while (at < t.len and t[at] != ' ' and t[at] != '\t') at += 1;
            if (nt == tok.len) return msg.refuse("line {d}: more than {d} words", .{ line_no, tok.len });
            tok[nt] = t[from..at];
            nt += 1;
        }
        if (nt == 0) continue;
        const n = f.nodes.items.len;
        if (nt == 2 and (std.mem.eql(u8, tok[0], "lit") or std.mem.eql(u8, tok[0], "height"))) {
            if (std.mem.eql(u8, tok[0], "lit")) lit_name = tok[1] else height_name = tok[1];
            continue;
        }
        if (nt == 2 and std.mem.eql(u8, tok[0], "edge") and byName(tok[1]) == null) {
            if (std.mem.eql(u8, tok[1], "wrap")) f.edge_cut = false else if (std.mem.eql(u8, tok[1], "cut")) f.edge_cut = true else return msg.refuse("line {d}: edge is wrap or cut, not {s}", .{ line_no, tok[1] });
            continue;
        }
        if (nt != 6 and nt >= 2 and std.mem.eql(u8, tok[0], "depth") and byName(tok[1]) == null)
            return msg.refuse("line {d}: depth takes five numbers: sunk and pop in pixels for an eye 1920 wide, then the heights of black, surface and white", .{line_no});
        if (nt == 6 and std.mem.eql(u8, tok[0], "depth") and byName(tok[1]) == null) {
            for (0..5) |k| {
                const d = std.fmt.parseFloat(f64, tok[1 + k]) catch return msg.refuse("line {d}: depth: \"{s}\" is not a number", .{ line_no, tok[1 + k] });
                if (!std.math.isFinite(d)) return msg.refuse("line {d}: depth: \"{s}\" is not a finite number", .{ line_no, tok[1 + k] });
                f.depth[k] = @floatCast(d);
            }
            f.depth_set = true;
            try checkDepth(f.depth, line_no);
            continue;
        }
        if (nt < 3) return msg.refuse("line {d}: an operator line is NAME OPERATOR INPUTS VALUES...", .{line_no});
        if (n == max_ops) return msg.refuse("line {d}: more than {d} operators", .{ line_no, max_ops });
        var e = byName(tok[1]) orelse return msg.refuse("line {d}: {s}: there is no operator {s}", .{ line_no, tok[0], tok[1] });
        const vals = tok[3..nt];
        // a Text with twelve values is version 2
        if (entries[e].class == table.class_text and vals.len == text2_entry.pack.len) e = text2_index;
        const info = entries[e];
        if (ns != 0 and info.class != table.class_text) return msg.refuse("line {d}: {s} {s}: only a Text has strings in quotes", .{ line_no, tok[0], tok[1] });
        // an earlier version of a modern operator holds fewer words than its table has today; an earlier program
        // wrote its own table's count of values (row 1012), which is read when it holds every word the version uses
        const used = if (modern.isModern(info.class) and vals.len >= 1) modern.wordsAt(info.class, std.fmt.parseInt(u32, vals[0], 10) catch 0) else 0;
        const earlier = used != 0 and vals.len < info.pack.len and (vals.len == used or (vals.len > used and olderCount(info.class, vals.len)));
        if (vals.len != info.pack.len and !earlier) return msg.refuse("line {d}: {s} {s}: {d} values, the operator takes {d}", .{ line_no, tok[0], tok[1], vals.len, info.pack.len });
        if (tok[0].len >= name_len) return msg.refuse("line {d}: the name {s} is longer than {d} letters", .{ line_no, tok[0], name_len - 1 });
        if (find(names[0..n], tok[0]) != null) return msg.refuse("line {d}: the name {s} is used twice", .{ line_no, tok[0] });
        var ins: [max_inputs]u32 = undefined;
        var nin: usize = 0;
        if (!std.mem.eql(u8, tok[2], "-")) {
            var parts = std.mem.splitScalar(u8, tok[2], ',');
            while (parts.next()) |p| {
                const src = find(names[0..n], p) orelse return msg.refuse("line {d}: {s}: the input {s} is not defined above it", .{ line_no, tok[0], p });
                if (nin == max_inputs) return msg.refuse("line {d}: {s}: more than {d} inputs", .{ line_no, tok[0], max_inputs });
                ins[nin] = src;
                nin += 1;
            }
        }
        if (info.inputs != any_inputs and nin != info.inputs) return msg.refuse("line {d}: {s} {s}: takes {d} input(s), the graph gives {d}", .{ line_no, tok[0], tok[1], info.inputs, nin });
        if (info.inputs == any_inputs and nin < 1) return msg.refuse("line {d}: {s} {s}: takes at least one input", .{ line_no, tok[0], tok[1] });
        var words: [max_values]u32 = undefined;
        for (vals, 0..) |v, k| words[k] = try parseValue(info.pack[k], v, line_no, tok[1]);
        try addNode(&f, info.class, words[0..vals.len], ins[0..nin]);
        if (info.class == table.class_text) {
            const v2 = e == text2_index;
            if (v2 and words[9] != 2) return msg.refuse("line {d}: {s}: Text version {d} is not known (the tenth value is 2 for any font, any character; werkkzeug3's own Text has nine values)", .{ line_no, tok[0], words[9] });
            if (ns > (if (v2) @as(usize, 3) else 2)) return msg.refuse("line {d}: more than {d} strings in quotes", .{ line_no, if (v2) @as(usize, 3) else 2 });
            for (strs[0..ns], 0..) |q, k| {
                var buf: [4096]u8 = undefined;
                const txt = try unquote(q, !v2, &buf, line_no);
                try setString(&f, k, txt);
            }
        }
        names[n] = tok[0];
    }
    const n = f.nodes.items.len;
    if (n == 0) return msg.refuse("the graph has no operator", .{});
    f.top = @intCast(n - 1);
    if (lit_name) |nm| f.top = find(names[0..n], nm) orelse return msg.refuse("lit {s}: no operator has that name", .{nm});
    if (height_name) |nm| {
        if (std.mem.eql(u8, nm, "luma") and find(names[0..n], "luma") == null) {
            f.height = height_luma;
        } else f.height = @intCast(find(names[0..n], nm) orelse return msg.refuse("height {s}: no operator has that name", .{nm}));
    }
    return f;
}

/// Bytes that are typed text or a packed graph.
pub fn parse(a: Alloc, bytes: []const u8) Refused!Flat {
    if (bytes.len >= 3 and std.mem.eql(u8, bytes[0..3], "STG")) return unpack(a, bytes);
    for (bytes[0..@min(bytes.len, 64)]) |c| if (c == 0 or (c < 32 and c != '\n' and c != '\r' and c != '\t')) return msg.refuse("the bytes are neither typed text nor a packed graph (STG2)", .{});
    return parseText(a, bytes);
}

/// The graph as typed text, operators named v0, v1, ...; the caller frees it with the graph's allocator.
pub fn printText(f: *const Flat) Refused![]u8 {
    try checkPortable(f);
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(f.a);
    var b: [128]u8 = undefined;
    const P = struct {
        fn put(o: *std.ArrayList(u8), al: Alloc, s: []const u8) Refused!void {
            o.appendSlice(al, s) catch return msg.oom("the typed text");
        }
    };
    for (f.nodes.items, 0..) |n, i| {
        const e = entries[entryOf(n).?];
        try P.put(&out, f.a, std.fmt.bufPrint(&b, "v{d} {s} ", .{ i, e.name }) catch unreachable);
        if (n.input_count == 0) try P.put(&out, f.a, "-");
        for (f.inputsOf(i), 0..) |x, k| try P.put(&out, f.a, std.fmt.bufPrint(&b, "{s}v{d}", .{ if (k == 0) "" else ",", x }) catch unreachable);
        for (e.pack, 0..) |kind, k| {
            const w = word(n, k);
            const s = switch (kind) {
                'c' => std.fmt.bufPrint(&b, " #{x:0>8}", .{w}) catch unreachable,
                'f' => blk: {
                    const v: f32 = @bitCast(w);
                    if (!std.math.isFinite(v)) return msg.refuse("operator {d} ({s}): value {d} is not a finite number, which typed text cannot say", .{ i, e.name, k });
                    const t = std.fmt.bufPrint(&b, " {d}", .{v}) catch return msg.refuse("operator {d} ({s}): value {d} is too long to type", .{ i, e.name, k });
                    const back: f32 = @floatCast(std.fmt.parseFloat(f64, t[1..]) catch 0);
                    if (@as(u32, @bitCast(back)) != w) return msg.refuse("operator {d} ({s}): value {d} does not read back as the same number", .{ i, e.name, k });
                    break :blk t;
                },
                else => std.fmt.bufPrint(&b, " {d}", .{@as(i32, @bitCast(w))}) catch unreachable,
            };
            try P.put(&out, f.a, s);
        }
        if (n.class == table.class_text) {
            const v2 = isText2(n);
            for (n.strings[0..if (v2) 3 else 2]) |t| {
                try P.put(&out, f.a, " ");
                try quote(&out, f.a, t, !v2);
            }
        }
        try P.put(&out, f.a, "\n");
    }
    if (f.top != f.nodes.items.len - 1) try P.put(&out, f.a, std.fmt.bufPrint(&b, "lit v{d}\n", .{f.top}) catch unreachable);
    if (f.height == height_luma) {
        try P.put(&out, f.a, "height luma\n");
    } else if (f.height != height_none) try P.put(&out, f.a, std.fmt.bufPrint(&b, "height v{d}\n", .{f.height}) catch unreachable);
    if (f.depth_set) try P.put(&out, f.a, std.fmt.bufPrint(&b, "depth {d} {d} {d} {d} {d}\n", .{ f.depth[0], f.depth[1], f.depth[2], f.depth[3], f.depth[4] }) catch unreachable);
    if (f.edge_cut) try P.put(&out, f.a, "edge cut\n");
    return out.toOwnedSlice(f.a) catch return msg.oom("the typed text");
}
