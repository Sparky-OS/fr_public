//! stg: one texture's operators in the edition's two portable forms, typed text and the packed graph "STG2".
//!
//! Both forms are those of the edition's stereo texture module (ORDER 503, src/stereotex.zig), which draws
//! them in a browser: typed text is one operator per line, `NAME OPERATOR INPUTS VALUES...`, optionally
//! followed by `lit NAME`, `height NAME` or `height luma`, `depth SUNK POP BLACK SURFACE WHITE` and
//! `edge wrap|cut`; STG2 is the same in bytes. The operator numbers and the kind of every value are that
//! module's table, repeated here in its order, because the packed form stores an operator as its number.
//! A graph packed here is byte for byte what that module packs from the same text (tests/run-all.sh).
const std = @import("std");
const msg = @import("msg.zig");
const graph = @import("graph.zig");
const table = @import("table.zig");
const modern = @import("modern.zig");

const Alloc = std.mem.Allocator;
const Refused = msg.Refused;
const Flat = graph.Flat;

pub const magic = "STG2";
const header_len = 19;
pub const max_ops = 250;
pub const max_inputs = 16;
pub const name_len = 24;
pub const height_none: u8 = 0xff;
pub const height_luma: u8 = 0xfe;
const any_inputs = 0xff;

/// i a whole number, f a decimal, c a colour; `class` is werkkzeug3's class id (0x03, Nop, for Pass).
const Entry = struct { name: []const u8, pack: []const u8, inputs: u8, class: u32 };
/// The stereo texture module's table, then the modern operators (src/modern.zig) and the ones of pull request
/// #108 (src/extra.zig) with numbers after it: a graph without them packs to the bytes that module packs.
pub const entries = module_entries ++ modernEntries() ++ extraEntries();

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
    .{ .name = "Text", .pack = "ffficiiif", .inputs = 1, .class = 0x31 },
};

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
    h[7] = @as(u8, @intFromBool(f.edge_cut)) | (@as(u8, @intFromBool(f.depth_set)) << 1);
    std.mem.writeInt(u32, h[8..12], @bitCast(f.depth[0]), .little);
    std.mem.writeInt(u32, h[12..16], @bitCast(f.depth[1]), .little);
    h[16] = @intFromFloat(f.depth[2]);
    h[17] = @intFromFloat(f.depth[3]);
    h[18] = @intFromFloat(f.depth[4]);
    out.appendSlice(f.a, &h) catch return oom();
    for (f.nodes.items, 0..) |n, i| {
        const e = byClass(n.class).?;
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
    return out.toOwnedSlice(f.a) catch return oom();
}

fn addNode(f: *Flat, class: u32, words: []const u32, ins: []const u32) Refused!void {
    const w = f.a.dupe(u32, words) catch return msg.oom("the graph");
    f.nodes.append(f.a, .{ .class = class, .op = 0xffffffff, .words = w, .first_input = @intCast(f.inputs.items.len), .input_count = @intCast(ins.len) }) catch {
        if (w.len != 0) f.a.free(w);
        return msg.oom("the graph");
    };
    f.inputs.appendSlice(f.a, ins) catch return msg.oom("the graph");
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
    var f: Flat = .{ .a = a, .owns_words = true };
    errdefer f.deinit();
    const count = b[4];
    if (count == 0) return msg.refuse("the packed graph has no operator", .{});
    if (count > max_ops) return msg.refuse("the packed graph counts {d} operators; the form holds {d}", .{ count, max_ops });
    f.edge_cut = b[7] & 1 != 0;
    f.depth_set = b[7] & 2 != 0;
    if (b[7] & 0xfc != 0) return msg.refuse("the packed graph has flags this version does not know (0x{x})", .{b[7]});
    f.depth = .{ @bitCast(std.mem.readInt(u32, b[8..12], .little)), @bitCast(std.mem.readInt(u32, b[12..16], .little)), @floatFromInt(b[16]), @floatFromInt(b[17]), @floatFromInt(b[18]) };
    if (!std.math.isFinite(f.depth[0]) or !std.math.isFinite(f.depth[1])) return msg.refuse("the packed graph's depth is not a number", .{});
    try checkDepth(f.depth, 0);
    var p: usize = header_len;
    var words: [32]u32 = undefined;
    var ins: [max_inputs]u32 = undefined;
    for (0..count) |i| {
        if (p + 2 > b.len) return msg.refuse("the packed graph ends inside operator #{d}", .{i});
        const e = b[p];
        const nin = b[p + 1];
        p += 2;
        if (e >= entries.len) return msg.refuse("operator #{d}: the number {d} is not an operator", .{ i, e });
        const info = entries[e];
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
        try addNode(&f, info.class, words[0..info.pack.len], ins[0..nin]);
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
        var t = raw;
        if (std.mem.indexOf(u8, t, "#!")) |i| t = t[0..i];
        t = std.mem.trim(u8, t, " \t\r\n");
        if (t.len == 0 or t[0] == '#') continue;
        var tok: [48][]const u8 = undefined;
        var nt: usize = 0;
        var it = std.mem.tokenizeAny(u8, t, " \t");
        while (it.next()) |w| {
            if (nt == tok.len) return msg.refuse("line {d}: more than {d} words", .{ line_no, tok.len });
            tok[nt] = w;
            nt += 1;
        }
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
        const e = byName(tok[1]) orelse return msg.refuse("line {d}: {s}: there is no operator {s}", .{ line_no, tok[0], tok[1] });
        const info = entries[e];
        const vals = tok[3..nt];
        // an earlier version of a modern operator holds fewer words than its table has today
        const earlier = modern.isModern(info.class) and vals.len >= 1 and vals.len < info.pack.len and
            vals.len == modern.wordsAt(info.class, std.fmt.parseInt(u32, vals[0], 10) catch 0);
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
        var words: [32]u32 = undefined;
        for (vals, 0..) |v, k| words[k] = try parseValue(info.pack[k], v, line_no, tok[1]);
        try addNode(&f, info.class, words[0..vals.len], ins[0..nin]);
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
        const e = entries[byClass(n.class).?];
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
