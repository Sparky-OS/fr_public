//! partners: the tools an AI partner has on one open werkkzeug3 project, whoever holds the project: the
//! partners' server on its own (swz-mcp --project) or a front end with a window (the editor, which the server
//! attaches to). A partner reads pages, operators and parameters by the names of Farbrausch's own table, draws
//! textures, and changes the project only by journalled steps signed with its name, under the way of working
//! the person chose. It never types a procedure from a description: it edits the document the person has open.
//!
//! Everything here goes through the core's C interface only (include/stereo_werkkzeug.h). What a tool says to
//! a partner is English: its reader is a model. What the person reads is said by the front end.
//!
//! Licence: BSD 2-clause, see LICENSE.txt. The operators are Farbrausch's.
const std = @import("std");

/// What a front end that draws a partner's picture itself heard the drawing say, in the words it shows the
/// person (its language): set before the second half of draw_texture, said in the tool's answer as "notes".
pub var front_notes: [4096]u8 = undefined;
pub var front_notes_len: usize = 0;
pub const c = @cImport({
    @cInclude("stereo_werkkzeug.h");
});

pub const Alloc = std.mem.Allocator;
const Value = std.json.Value;

pub const Refusal = error{Refused};

pub const mode_names = [_][]const u8{ "not chosen", "apply and show", "suggest only", "ask each time" };
pub const mode_keys = [_][]const u8{ "", "ApplyAndShow", "SuggestOnly", "AskEachTime" };

/// The person's kept choice, as the holder of the project reads it.
pub const ModeRead = union(enum) { mode: u32, not_chosen, unknown: []const u8 };
/// What became of a step the person was asked about.
pub const Asked = enum { took, dropped, nobody, no_answer };

/// Who holds the project, and how its person is reached. The holder fills it in before a tool is called.
pub const Session = struct {
    doc: *c.swz_doc,
    /// The project's file name without its folder, as project_info says it.
    project_name: []const u8 = "",
    limits: c.swz_limits_t = .{ .memory_mb = 256, .seconds = 30, .text_rule = 0, .apart = 1 },
    /// One sentence for a partner: how the person chooses the way of working with this holder.
    how_to_choose: []const u8 = "",
    /// The person's kept choice, read every time it matters. Never written by a tool.
    read_mode: *const fn (a: Alloc) ModeRead,
    /// "Ask each time": ask the person about the suggestion that now waits; the holder takes or drops it.
    ask: *const fn () Asked,
    /// "Suggest only": tell the person that a suggestion waits.
    suggestion_waits: *const fn () void,
    /// A holder with a window draws a partner's picture outside its own thread: draw_texture then runs in two
    /// halves around the holder's own drawing (see front.zig, swz_partner_draw_begin).
    split: ?*Split = null,
    /// The stand-alone server can format numbered notes in its caller's requested language.
    note_language: usize = 0,
    format_notes: ?*const fn (Alloc, usize, []const u8) ?[]const u8 = null,
};

/// draw_texture in two halves. `prepare` only finds the texture and says which it is; `finish` is handed the
/// picture the holder drew meanwhile and answers as the whole tool does.
pub const Split = struct {
    phase: enum { prepare, finish },
    id: u32 = 0,
    text_rule: u32 = 0,
    pic: ?*const c.swz_picture_t = null,
    /// draw_stereo: the eye width asked for (prepare), and the two eyes the holder drew (finish)
    eye_width: u32 = 0,
    pair: ?*const c.swz_pair_t = null,
    /// fit_picture: which picture is to be fitted (prepare: fit_chosen, fit_photograph), and what the fitter
    /// found (finish): one procedure for the chosen picture, or two, the left eye's first, for the photograph
    which: u32 = 0,
    name: [24]u8 = undefined,
    name_len: usize = 0,
    scripts: [2][]const u8 = .{ "", "" },
    script_count: usize = 0,
    /// fit_picture: what the partner asked of the fit, as arguments for the fitter's adapter (swz-fit), each ended
    /// by a zero byte: "--procedures", "4x2", "--option", "bands=7" ...
    fit_args: [320]u8 = undefined,
    fit_args_len: usize = 0,
    /// draw_material: the view asked for (prepare; `id` is the texture)
    view: c.swz_material_t = undefined,
};
pub const fit_chosen: u32 = 0;
pub const fit_photograph: u32 = 1;

pub var st: Session = undefined;

// ---- text out --------------------------------------------------------------------------------------------------------

/// A growing piece of JSON text. When memory runs out the piece is marked, and the request ends as -32603.
pub const Out = struct {
    a: Alloc,
    b: std.ArrayList(u8) = .empty,
    failed: bool = false,

    pub fn raw(o: *Out, s: []const u8) void {
        o.b.appendSlice(o.a, s) catch {
            o.failed = true;
        };
    }
    pub fn print(o: *Out, comptime fmt: []const u8, args: anytype) void {
        o.b.print(o.a, fmt, args) catch {
            o.failed = true;
        };
    }
    fn byteEscaped(o: *Out, ch: u21) void {
        switch (ch) {
            '"' => o.raw("\\\""),
            '\\' => o.raw("\\\\"),
            '\n' => o.raw("\\n"),
            '\r' => o.raw("\\r"),
            '\t' => o.raw("\\t"),
            else => {
                if (ch < 0x20 or ch == 0x7f) {
                    o.print("\\u{x:0>4}", .{@as(u32, ch)});
                } else {
                    var u: [4]u8 = undefined;
                    const n = std.unicode.utf8Encode(ch, &u) catch 0;
                    o.raw(u[0..n]);
                }
            },
        }
    }
    /// A JSON string from UTF-8 text (text this program wrote, or text checked before).
    pub fn str(o: *Out, s: []const u8) void {
        o.raw("\"");
        var i: usize = 0;
        while (i < s.len) {
            const n = std.unicode.utf8ByteSequenceLength(s[i]) catch 1;
            if (n == 1 or i + n > s.len) {
                o.byteEscaped(if (s[i] < 0x80) s[i] else 0xfffd);
                i += 1;
            } else {
                const cp = std.unicode.utf8Decode(s[i .. i + n]) catch 0xfffd;
                o.byteEscaped(cp);
                i += n;
            }
        }
        o.raw("\"");
    }
    /// A JSON string from the project's own text. werkkzeug3 keeps names as single bytes (Latin-1); JSON is UTF-8.
    pub fn latin1(o: *Out, s: []const u8) void {
        o.raw("\"");
        for (s) |ch| o.byteEscaped(ch);
        o.raw("\"");
    }
};

/// UTF-8 from a partner to the project's single bytes. A character the project cannot hold is refused by name.
fn toLatin1(cx: *Ctx, what: []const u8, s: []const u8) Refusal![]u8 {
    const buf = cx.a.alloc(u8, s.len) catch return cx.fail("out of memory", .{});
    var n: usize = 0;
    var view = std.unicode.Utf8View.init(s) catch return cx.fail("{s} is not valid UTF-8 text", .{what});
    var it = view.iterator();
    while (it.nextCodepoint()) |cp| {
        if (cp > 0xff) return cx.fail("{s} holds the character U+{X:0>4}; a werkkzeug3 project keeps text as single bytes (Latin-1), which cannot hold it", .{ what, @as(u32, cp) });
        if (cp == 0) return cx.fail("{s} holds a zero byte, which ends a text in a werkkzeug3 project", .{what});
        buf[n] = @intCast(cp);
        n += 1;
    }
    return buf[0..n];
}

/// One request's working memory and what its tool says.
pub const Ctx = struct {
    a: Alloc,
    out: Out,
    said: [1024]u8 = undefined,
    said_len: usize = 0,
    image: ?[]const u8 = null, // a PNG, to be sent as image content
    partner: []const u8 = "",

    pub fn fail(cx: *Ctx, comptime fmt: []const u8, args: anytype) Refusal {
        const s = std.fmt.bufPrint(&cx.said, fmt, args) catch blk: {
            const cut = "(the reason was too long to say in full)";
            @memcpy(cx.said[0..cut.len], cut);
            break :blk cx.said[0..cut.len];
        };
        cx.said_len = s.len;
        return error.Refused;
    }
    /// The core refused: its sentence is the reason.
    pub fn core(cx: *Ctx) Refusal {
        return cx.fail("{s}", .{std.mem.sliceTo(c.swz_message(), 0)});
    }
};

/// Bring the document's partner mode in line with the person's kept choice. Refuses when there is none.
pub fn applyMode(cx: *Ctx) Refusal!u32 {
    switch (st.read_mode(cx.a)) {
        .not_chosen => return cx.fail("The change was refused: the person has not yet chosen how partners work on this project. All three ways are offered: apply and show, suggest only, ask each time. {s}", .{st.how_to_choose}),
        .unknown => |v| return cx.fail("The change was refused: the settings file names a way of working this server does not know (\"{s}\"), so nothing is assumed. The three ways are apply and show, suggest only and ask each time. {s}", .{ v, st.how_to_choose }),
        .mode => |m| {
            if (c.swz_partner_mode(st.doc) != m) {
                if (c.swz_set_partner_mode(st.doc, m) != 0) return cx.core();
            }
            return m;
        },
    }
}

// ---- arguments ---------------------------------------------------------------------------------------------------------

pub const Args = struct {
    cx: *Ctx,
    obj: ?std.json.ObjectMap,
    tool: []const u8,

    /// Every argument must be one the tool has: a misspelt name is said, never dropped.
    fn only(g: Args, comptime names: []const []const u8) Refusal!void {
        const o = g.obj orelse return;
        var it = o.iterator();
        while (it.next()) |e| {
            var known = false;
            inline for (names) |n| {
                if (std.mem.eql(u8, e.key_ptr.*, n)) known = true;
            }
            if (!known) return g.cx.fail("{s} has no argument \"{s}\"", .{ g.tool, e.key_ptr.* });
        }
    }
    fn get(g: Args, name: []const u8) ?Value {
        const o = g.obj orelse return null;
        return o.get(name);
    }
    fn int(g: Args, name: []const u8, lo: i64, hi: i64) Refusal!i64 {
        const v = g.get(name) orelse return g.cx.fail("{s} needs the argument \"{s}\" (a whole number)", .{ g.tool, name });
        return g.intOf(name, v, lo, hi);
    }
    fn intOf(g: Args, name: []const u8, v: Value, lo: i64, hi: i64) Refusal!i64 {
        const n: i64 = switch (v) {
            .integer => |i| i,
            .float => |f| if (f == @floor(f) and f >= -9.0e15 and f <= 9.0e15) @intFromFloat(f) else return g.cx.fail("\"{s}\" must be a whole number, not {d}", .{ name, f }),
            else => return g.cx.fail("\"{s}\" must be a whole number", .{name}),
        };
        if (n < lo or n > hi) return g.cx.fail("\"{s}\" is {d}; it must be from {d} to {d}", .{ name, n, lo, hi });
        return n;
    }
    fn intOr(g: Args, name: []const u8, lo: i64, hi: i64, default: i64) Refusal!i64 {
        const v = g.get(name) orelse return default;
        return g.intOf(name, v, lo, hi);
    }
    fn text(g: Args, name: []const u8) Refusal![]const u8 {
        const v = g.get(name) orelse return g.cx.fail("{s} needs the argument \"{s}\" (a text)", .{ g.tool, name });
        return switch (v) {
            .string => |s| s,
            else => g.cx.fail("\"{s}\" must be a text", .{name}),
        };
    }
    fn textOr(g: Args, name: []const u8, default: []const u8) Refusal![]const u8 {
        if (g.get(name) == null) return default;
        return g.text(name);
    }
    fn flag(g: Args, name: []const u8) Refusal!bool {
        const v = g.get(name) orelse return g.cx.fail("{s} needs the argument \"{s}\" (true or false)", .{ g.tool, name });
        return switch (v) {
            .bool => |b| b,
            else => g.cx.fail("\"{s}\" must be true or false", .{name}),
        };
    }
    fn flagOr(g: Args, name: []const u8, default: bool) Refusal!bool {
        if (g.get(name) == null) return default;
        return g.flag(name);
    }
};

// ---- the operator table, as the C interface gives it --------------------------------------------------------------------

fn classIndex(class_id: u32) ?u32 {
    var i: u32 = 0;
    const n = c.swz_class_count();
    while (i < n) : (i += 1) {
        var ci: c.swz_class_info_t = undefined;
        if (c.swz_class_at(i, &ci) != 0) return null;
        if (ci.id == class_id) return i;
    }
    return null;
}

/// The class of that name; where several classes share a name (werkkzeug3's Merge, Blur, Grid ...), the one that
/// makes a picture, as the core's own table does.
fn classByName(name: []const u8) ?u32 {
    const n = c.swz_class_count();
    var first: ?u32 = null;
    var i: u32 = 0;
    while (i < n) : (i += 1) {
        var ci: c.swz_class_info_t = undefined;
        if (c.swz_class_at(i, &ci) != 0) return null;
        if (!std.mem.eql(u8, std.mem.sliceTo(ci.name, 0), name)) continue;
        if (ci.output == 1) return i;
        if (first == null) first = i;
    }
    return first;
}

pub const WordKind = enum { int, float, colour };

pub fn isWordLine(kind: u32) bool {
    return switch (kind) {
        c.SWZ_PARAM_INT, c.SWZ_PARAM_FLOAT, c.SWZ_PARAM_ANGLES, c.SWZ_PARAM_POS2D, c.SWZ_PARAM_RGBA, c.SWZ_PARAM_CYCLE, c.SWZ_PARAM_BOOLEAN, c.SWZ_PARAM_MASK, c.SWZ_PARAM_FLAGS => true,
        else => false,
    };
}

fn lineKind(kind: u32) WordKind {
    return switch (kind) {
        c.SWZ_PARAM_FLOAT, c.SWZ_PARAM_ANGLES, c.SWZ_PARAM_POS2D => .float,
        c.SWZ_PARAM_RGBA => .colour,
        else => .int,
    };
}

/// How a parameter word is stored: the class's packing string has one letter per word (the core's own rule,
/// table.wordKind); where it does not cover the word, the panel line decides.
pub fn wordKind(ci: *const c.swz_class_info_t, index: usize, word_count: usize, line_kind: u32) WordKind {
    const packing = std.mem.sliceTo(ci.packing, 0);
    if (packing.len == word_count and index < packing.len) {
        return switch (packing[index]) {
            'f', 'e', 'g', 'F', 'E', 'G' => .float,
            'c', 'C' => .colour,
            else => .int,
        };
    }
    return lineKind(line_kind);
}

const kind_names = [_][]const u8{ "whole number", "decimal number", "angles", "position", "colour", "choice", "yes or no", "mask", "flags", "link", "string", "file", "text", "spline", "group", "blob", "button", "defaults" };

/// One line of a class's parameter panel that stands for parameter words, under the name a partner uses for it:
/// the panel's label without werkkzeug3's leading "*" (its mark for "can be animated"); a label the panel uses
/// twice gets the word it stands for added, so that every name is one line.
const Line = struct {
    key: []const u8,
    p: c.swz_param_info_t,
    zones: usize,
    /// How many more lines the panel has for the same words under the same label: werkkzeug3 shows one of
    /// them, depending on the operator's other values (Blur's "Passes" with the old or the new parameters).
    more: u32 = 0,
};

pub fn bare(label: [*c]const u8) []const u8 {
    // werkkzeug3's own rule (WinPara::Label): "*" marks a value an animation can drive, and one digit may follow
    var l: []const u8 = std.mem.sliceTo(label, 0);
    if (l.len == 0 or l[0] != '*') return l;
    l = l[1..];
    if (l.len != 0 and l[0] >= '0' and l[0] <= '9') l = l[1..];
    return l;
}

fn linesOf(a: Alloc, ci_index: u32) ?[]Line {
    var ci: c.swz_class_info_t = undefined;
    if (c.swz_class_at(ci_index, &ci) != 0) return null;
    var list: std.ArrayList(Line) = .empty;
    var k: u32 = 0;
    while (k < ci.param_count) : (k += 1) {
        var p: c.swz_param_info_t = undefined;
        if (c.swz_class_param(ci_index, k, &p) != 0) return null;
        if (!isWordLine(p.kind) or p.offset < 0) continue;
        const zones: usize = if (p.kind == c.SWZ_PARAM_MASK) 1 else @intCast(@max(p.zones, 1));
        // the same label for the same words is one parameter, however many lines the panel has for it
        const again = for (list.items) |*l| {
            if (l.p.offset == p.offset and l.zones == zones and std.mem.eql(u8, bare(l.p.label), bare(p.label))) break l;
        } else null;
        if (again) |l| {
            l.more += 1;
            continue;
        }
        list.append(a, .{ .key = bare(p.label), .p = p, .zones = zones }) catch return null;
    }
    // a name the panel uses for other words too, or no name at all, gets its word: every name is one line
    for (list.items, 0..) |*l, i| {
        var twice = bare(l.p.label).len == 0;
        for (list.items, 0..) |m, j| {
            if (i != j and std.mem.eql(u8, bare(m.p.label), bare(l.p.label))) twice = true;
        }
        if (twice) l.key = std.fmt.allocPrint(a, "{s}{s}[word {d}]", .{ l.key, if (l.key.len != 0) " " else "", l.p.offset }) catch return null;
    }
    return list.items;
}

fn writeWord(o: *Out, kind: WordKind, w: u32) void {
    switch (kind) {
        .int => o.print("{d}", .{@as(i32, @bitCast(w))}),
        .colour => o.print("\"#{x:0>8}\"", .{w}),
        .float => {
            const f: f32 = @bitCast(w);
            if (std.math.isFinite(f)) o.print("{d}", .{f}) else o.print("\"0x{x:0>8}\"", .{w});
        },
    }
}

/// The panel's own range for a number, where the table gives one: what a person could not type, a partner
/// cannot set.
fn inRange(cx: *Ctx, name: []const u8, kind: WordKind, line: *const Line, w: u32) Refusal!void {
    const numeric = switch (line.p.kind) {
        c.SWZ_PARAM_INT, c.SWZ_PARAM_FLOAT, c.SWZ_PARAM_ANGLES, c.SWZ_PARAM_POS2D => true,
        else => false,
    };
    if (!numeric or kind == .colour) return;
    const x: f64 = if (kind == .float) @as(f32, @bitCast(w)) else @floatFromInt(@as(i32, @bitCast(w)));
    if (std.math.isNan(x)) return cx.fail("\"{s}\": the word 0x{x:0>8} is not a number", .{ name, w });
    if (std.math.isFinite(line.p.min) and x < line.p.min) return cx.fail("\"{s}\" is {d}; werkkzeug3's panel takes {d} to {d}", .{ name, x, line.p.min, line.p.max });
    if (std.math.isFinite(line.p.max) and x > line.p.max) return cx.fail("\"{s}\" is {d}; werkkzeug3's panel takes {d} to {d}", .{ name, x, line.p.min, line.p.max });
}

fn parseWord(cx: *Ctx, name: []const u8, kind: WordKind, v: Value) Refusal!u32 {
    switch (v) {
        .string => |s| {
            if (s.len == 10 and std.mem.startsWith(u8, s, "0x")) {
                return std.fmt.parseInt(u32, s[2..], 16) catch return cx.fail("\"{s}\": \"{s}\" is not a word written as 0x and eight hexadecimal digits", .{ name, s });
            }
            if (kind == .colour) {
                if (s.len == 9 and s[0] == '#') {
                    return std.fmt.parseInt(u32, s[1..], 16) catch return cx.fail("\"{s}\": \"{s}\" is not a colour; write #aarrggbb", .{ name, s });
                }
                return cx.fail("\"{s}\": \"{s}\" is not a colour; write #aarrggbb, alpha first", .{ name, s });
            }
            return cx.fail("\"{s}\" is a {s}; \"{s}\" is a text", .{ name, if (kind == .int) "whole number" else "decimal number", s });
        },
        .bool => |b| {
            if (kind != .int) return cx.fail("\"{s}\" is not a yes-or-no parameter", .{name});
            return @intFromBool(b);
        },
        .integer => |i| switch (kind) {
            .int => {
                if (i < -2147483648 or i > 4294967295) return cx.fail("\"{s}\": {d} does not fit a 32-bit word", .{ name, i });
                return if (i < 0) @bitCast(@as(i32, @intCast(i))) else @intCast(i);
            },
            .float => return @bitCast(@as(f32, @floatFromInt(i))),
            .colour => return cx.fail("\"{s}\" is a colour; write it as \"#aarrggbb\"", .{name}),
        },
        .float => |f| switch (kind) {
            .float => {
                const x: f32 = @floatCast(f);
                if (!std.math.isFinite(x)) return cx.fail("\"{s}\": {d} is outside what a single-precision number holds", .{ name, f });
                return @bitCast(x);
            },
            .int => {
                if (f != @floor(f) or f < -2147483648.0 or f > 4294967295.0) return cx.fail("\"{s}\" is a whole number; {d} is not", .{ name, f });
                const i: i64 = @intFromFloat(f);
                return if (i < 0) @bitCast(@as(i32, @intCast(i))) else @intCast(i);
            },
            .colour => return cx.fail("\"{s}\" is a colour; write it as \"#aarrggbb\"", .{name}),
        },
        else => return cx.fail("\"{s}\" must be a number, a colour or a word written as 0x and eight hexadecimal digits", .{name}),
    }
}

// ---- reading the project ---------------------------------------------------------------------------------------------------

fn opById(cx: *Ctx, id: i64) Refusal!c.swz_op_info_t {
    const index = c.swz_op_index(st.doc, @intCast(id));
    if (index < 0) return cx.fail("no operator has the id {d} (ids come from list_operators and list_textures and hold while the project is open)", .{id});
    var op: c.swz_op_info_t = undefined;
    if (c.swz_op_at(st.doc, @intCast(index), &op) != 0) return cx.core();
    return op;
}

pub fn sha256Hex(bytes: []const u8) [64]u8 {
    var d: [32]u8 = undefined;
    std.crypto.hash.sha2.Sha256.hash(bytes, &d, .{});
    return std.fmt.bytesToHex(d, .lower);
}

fn projectChecksum(cx: *Ctx) Refusal![64]u8 {
    var bytes: [*c]u8 = null;
    var len: usize = 0;
    if (c.swz_write_k(st.doc, &bytes, &len) != 0) return cx.core();
    defer c.swz_free(bytes);
    return sha256Hex(bytes[0..len]);
}

fn writeJournalState(o: *Out) void {
    var ji: c.swz_journal_info_t = undefined;
    c.swz_journal_info(st.doc, &ji);
    o.print("\"journal\":{{\"steps\":{d},\"applied\":{d},\"suggestion_waiting\":{s}}}", .{ ji.steps, ji.applied, if (ji.held != 0) "true" else "false" });
}

fn toolProjectInfo(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{});
    var di: c.swz_doc_info_t = undefined;
    c.swz_doc_info(st.doc, &di);
    var ids: [*c]u32 = null;
    var count: u32 = 0;
    if (c.swz_textures(st.doc, &ids, &count) != 0) return cx.core();
    c.swz_free(ids);
    const sum = try projectChecksum(cx);
    const o = &cx.out;
    o.raw("{\"file\":");
    o.str(st.project_name);
    o.print(",\"format_version\":{d},\"outer_form\":\"{s}\",\"pages\":{d},\"operators\":{d},\"events\":{d},\"named_textures\":{d},\"bits_per_channel\":{d},\"sha256_as_it_would_be_written\":\"{s}\",", .{ di.version, if (di.outer_nova != 0) "nova" else "plain", di.pages, di.ops, di.events, count, c.swz_bits(st.doc), &sum });
    writeJournalState(o);
    o.raw(",\"partner_mode\":");
    switch (st.read_mode(cx.a)) {
        .not_chosen => o.raw("\"not chosen\""),
        .unknown => o.raw("\"not chosen (the settings file names a way this server does not know)\""),
        .mode => |m| o.str(mode_names[m]),
    }
    o.raw(",\"partner_mode_note\":");
    o.str(st.how_to_choose);
    o.raw(",\"core\":");
    o.str(std.mem.sliceTo(c.swz_version(), 0));
    o.raw("}");
}

fn toolListPages(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{});
    var di: c.swz_doc_info_t = undefined;
    c.swz_doc_info(st.doc, &di);
    const o = &cx.out;
    o.raw("{\"pages\":[");
    var i: u32 = 0;
    while (i < di.pages) : (i += 1) {
        var pi: c.swz_page_info_t = undefined;
        if (c.swz_page_info(st.doc, i, &pi) != 0) return cx.core();
        if (i != 0) o.raw(",");
        o.print("{{\"page\":{d},\"name\":", .{i});
        o.latin1(pi.name[0..pi.name_len]);
        o.print(",\"operators\":{d}}}", .{pi.ops});
    }
    o.raw("]}");
}

fn writeOpBrief(cx: *Ctx, op: *const c.swz_op_info_t) void {
    const o = &cx.out;
    o.print("{{\"id\":{d},\"class\":", .{op.id});
    if (classIndex(op.op_class)) |ci_index| {
        var ci: c.swz_class_info_t = undefined;
        _ = c.swz_class_at(ci_index, &ci);
        o.str(std.mem.sliceTo(ci.name, 0));
    } else o.print("null,\"class_id\":{d}", .{op.op_class});
    o.raw(",\"name\":");
    o.latin1(op.name[0..op.name_len]);
    o.print(",\"x\":{d},\"y\":{d},\"width\":{d}", .{ op.x, op.y, op.width });
    if (op.bypass != 0) o.raw(",\"bypass\":true");
    if (op.hide != 0) o.raw(",\"hidden\":true");
    if (op.scratch != 0) o.raw(",\"on_scratch_list\":true");
    o.raw("}");
}

fn toolListOperators(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{ "page", "offset", "limit" });
    var di: c.swz_doc_info_t = undefined;
    c.swz_doc_info(st.doc, &di);
    if (di.pages == 0) return cx.fail("the project has no pages", .{});
    const page = try g.int("page", 0, @as(i64, di.pages) - 1);
    const offset = try g.intOr("offset", 0, 1 << 30, 0);
    const limit = try g.intOr("limit", 1, 1000, 200);
    const o = &cx.out;
    o.print("{{\"page\":{d},\"operators\":[", .{page});
    var seen: i64 = 0;
    var written: i64 = 0;
    var i: u32 = 0;
    while (i < di.ops) : (i += 1) {
        var op: c.swz_op_info_t = undefined;
        if (c.swz_op_at(st.doc, i, &op) != 0) return cx.core();
        if (op.page != page) continue;
        if (seen >= offset and written < limit) {
            if (written != 0) o.raw(",");
            writeOpBrief(cx, &op);
            written += 1;
        }
        seen += 1;
    }
    o.print("],\"on_page\":{d},\"offset\":{d},\"returned\":{d}", .{ seen, offset, written });
    if (offset + written < seen) o.print(",\"next_offset\":{d}", .{offset + written});
    o.raw("}");
}

fn toolReadOperator(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{"id"});
    const op = try opById(cx, try g.int("id", 0, 0xffffffff));
    const index: u32 = @intCast(c.swz_op_index(st.doc, op.id));
    const o = &cx.out;
    o.print("{{\"id\":{d},\"class\":", .{op.id});
    const ci_index = classIndex(op.op_class);
    var ci: c.swz_class_info_t = undefined;
    if (ci_index) |x| {
        _ = c.swz_class_at(x, &ci);
        o.str(std.mem.sliceTo(ci.name, 0));
    } else o.raw("null");
    o.print(",\"class_id\":{d},\"name\":", .{op.op_class});
    o.latin1(op.name[0..op.name_len]);
    var pi: c.swz_page_info_t = undefined;
    if (c.swz_page_info(st.doc, op.page, &pi) != 0) return cx.core();
    o.print(",\"page\":{d},\"page_name\":", .{op.page});
    o.latin1(pi.name[0..pi.name_len]);
    o.print(",\"x\":{d},\"y\":{d},\"width\":{d},\"bypass\":{s},\"hidden\":{s},\"on_scratch_list\":{s}", .{ op.x, op.y, op.width, if (op.bypass != 0) "true" else "false", if (op.hide != 0) "true" else "false", if (op.scratch != 0) "true" else "false" });
    if (op.why != 0) {
        o.raw(",\"not_drawn_because\":");
        o.str(std.mem.sliceTo(c.swz_why_text(op.why), 0));
    }
    // inputs
    var inputs: [256]u32 = undefined;
    const n_in = c.swz_op_inputs(st.doc, index, &inputs, inputs.len);
    o.raw(",\"inputs\":[");
    for (inputs[0..@min(n_in, inputs.len)], 0..) |id, k| {
        if (k != 0) o.raw(",");
        o.print("{d}", .{id});
    }
    o.raw("]");
    // parameters by the table's names
    const words = if (op.word_count != 0) op.words[0..op.word_count] else &[_]u32{};
    const covered = cx.a.alloc(bool, words.len) catch return cx.fail("out of memory", .{});
    @memset(covered, false);
    o.raw(",\"parameters\":{");
    if (ci_index) |x| {
        const lines = linesOf(cx.a, x) orelse return cx.fail("out of memory", .{});
        var first = true;
        for (lines) |l| {
            const off: usize = @intCast(l.p.offset);
            if (off + l.zones > words.len) continue; // an older file's operator may hold fewer words than today's panel
            if (!first) o.raw(",");
            first = false;
            o.str(l.key);
            o.raw(":");
            if (l.zones > 1) o.raw("[");
            for (0..l.zones) |z| {
                if (z != 0) o.raw(",");
                writeWord(o, wordKind(&ci, off + z, words.len, l.p.kind), words[off + z]);
                covered[off + z] = true;
            }
            if (l.zones > 1) o.raw("]");
        }
    }
    o.raw("},\"words_without_a_panel_line\":{");
    var first = true;
    for (words, 0..) |w, i| {
        if (covered[i]) continue;
        if (!first) o.raw(",");
        first = false;
        o.print("\"{d}\":\"0x{x:0>8}\"", .{ i, w });
    }
    o.raw("},\"links\":[");
    var k: u32 = 0;
    while (k < op.link_count) : (k += 1) {
        var t: [*c]const u8 = null;
        var len: u32 = 0;
        if (c.swz_op_link(st.doc, op.id, k, &t, &len) != 0) return cx.core();
        if (k != 0) o.raw(",");
        o.latin1(t[0..len]);
    }
    o.raw("],\"strings\":[");
    k = 0;
    while (k < op.string_count) : (k += 1) {
        var t: [*c]const u8 = null;
        var len: u32 = 0;
        if (c.swz_op_string(st.doc, op.id, k, &t, &len) != 0) return cx.core();
        if (k != 0) o.raw(",");
        o.latin1(t[0..len]);
    }
    o.raw("]}");
}

fn latin1Contains(hay: []const u8, needle_utf8: []const u8) bool {
    // compare on the project's bytes; a needle that is plain ASCII is the common case
    return std.mem.indexOf(u8, hay, needle_utf8) != null;
}

fn toolListTextures(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{ "contains", "offset", "limit" });
    const contains_utf8 = try g.textOr("contains", "");
    const contains = try toLatin1(cx, "\"contains\"", contains_utf8);
    const offset = try g.intOr("offset", 0, 1 << 30, 0);
    const limit = try g.intOr("limit", 1, 1000, 200);
    var ids: [*c]u32 = null;
    var count: u32 = 0;
    if (c.swz_textures(st.doc, &ids, &count) != 0) return cx.core();
    defer c.swz_free(ids);
    const o = &cx.out;
    o.raw("{\"textures\":[");
    var seen: i64 = 0;
    var written: i64 = 0;
    for (ids[0..count]) |id| {
        const op = try opById(cx, id);
        const name = op.name[0..op.name_len];
        if (contains.len != 0 and !latin1Contains(name, contains)) continue;
        if (seen >= offset and written < limit) {
            if (written != 0) o.raw(",");
            o.print("{{\"id\":{d},\"name\":", .{id});
            o.latin1(name);
            o.print(",\"page\":{d},\"operators\":{d}}}", .{ op.page, c.swz_graph_size(st.doc, id) });
            written += 1;
        }
        seen += 1;
    }
    o.print("],\"matching\":{d},\"offset\":{d},\"returned\":{d}", .{ seen, offset, written });
    if (offset + written < seen) o.print(",\"next_offset\":{d}", .{offset + written});
    o.raw("}");
}

fn toolListClasses(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{"only_textures"});
    const only_tex = try g.flagOr("only_textures", false);
    const o = &cx.out;
    o.raw("{\"classes\":[");
    var i: u32 = 0;
    var first = true;
    const n = c.swz_class_count();
    while (i < n) : (i += 1) {
        var ci: c.swz_class_info_t = undefined;
        if (c.swz_class_at(i, &ci) != 0) return cx.core();
        if (only_tex and ci.output != 1) continue;
        if (!first) o.raw(",");
        first = false;
        o.raw("{\"class\":");
        o.str(std.mem.sliceTo(ci.name, 0));
        o.print(",\"class_id\":{d},\"makes_kind\":{d},\"inputs\":[{d},{d}],\"drawn_by_this_build\":{s}}}", .{ ci.id, ci.output, ci.min_inputs, ci.max_inputs, if (ci.draws != 0) "true" else "false" });
    }
    o.raw("],\"note\":\"The table is made from Farbrausch's werkkzeug3 sources (WerkClasses[] and the Edit_ functions). makes_kind 1 is a texture.\"}");
}

fn writeNumberOrNull(o: *Out, v: f64) void {
    if (std.math.isFinite(v)) o.print("{d}", .{v}) else o.raw("null");
}

/// The JSON Schema of one class's parameters, made from the table: what set_parameters accepts as "values".
fn writeClassSchema(o: *Out, ci: *const c.swz_class_info_t, lines: []const Line) void {
    const packing = std.mem.sliceTo(ci.packing, 0);
    o.raw("{\"type\":\"object\",\"additionalProperties\":false,\"properties\":{");
    for (lines, 0..) |l, i| {
        if (i != 0) o.raw(",");
        o.str(l.key);
        o.raw(":");
        if (l.zones > 1) o.print("{{\"type\":\"array\",\"minItems\":{d},\"maxItems\":{d},\"items\":", .{ l.zones, l.zones });
        const off: usize = @intCast(l.p.offset);
        const kind = wordKind(ci, off, packing.len, l.p.kind);
        switch (kind) {
            .colour => o.raw("{\"type\":\"string\",\"pattern\":\"^#[0-9a-fA-F]{8}$\"}"),
            .float => {
                o.raw("{\"type\":\"number\"");
                if (std.math.isFinite(l.p.min)) o.print(",\"minimum\":{d}", .{l.p.min});
                if (std.math.isFinite(l.p.max)) o.print(",\"maximum\":{d}", .{l.p.max});
                o.raw("}");
            },
            .int => {
                if (l.p.kind == c.SWZ_PARAM_BOOLEAN) {
                    o.raw("{\"type\":[\"boolean\",\"integer\"]}");
                } else {
                    o.raw("{\"type\":\"integer\"");
                    if (l.p.kind == c.SWZ_PARAM_INT) {
                        if (std.math.isFinite(l.p.min)) o.print(",\"minimum\":{d}", .{l.p.min});
                        if (std.math.isFinite(l.p.max)) o.print(",\"maximum\":{d}", .{l.p.max});
                    }
                    o.raw("}");
                }
            },
        }
        if (l.zones > 1) o.raw("}");
    }
    o.raw("}}");
}

fn toolDescribeClass(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{"class"});
    const name = try g.text("class");
    const ci_index = classByName(name) orelse return cx.fail("the table has no class named \"{s}\"; list_classes gives the names", .{name});
    var ci: c.swz_class_info_t = undefined;
    _ = c.swz_class_at(ci_index, &ci);
    const lines = linesOf(cx.a, ci_index) orelse return cx.fail("out of memory", .{});
    const packing = std.mem.sliceTo(ci.packing, 0);
    const o = &cx.out;
    o.raw("{\"class\":");
    o.str(name);
    o.print(",\"class_id\":{d},\"makes_kind\":{d},\"inputs\":[{d},{d}],\"drawn_by_this_build\":{s},\"parameter_words\":{d},\"parameters\":[", .{ ci.id, ci.output, ci.min_inputs, ci.max_inputs, if (ci.draws != 0) "true" else "false", ci.conv & 0xff });
    for (lines, 0..) |l, i| {
        if (i != 0) o.raw(",");
        o.raw("{\"name\":");
        o.str(l.key);
        o.raw(",\"panel_label\":");
        o.str(std.mem.sliceTo(l.p.label, 0));
        o.raw(",\"kind\":");
        o.str(kind_names[@min(l.p.kind, kind_names.len - 1)]);
        o.print(",\"first_word\":{d},\"words\":{d},\"stored_as\":\"{s}\",\"default\":", .{ l.p.offset, l.zones, @tagName(wordKind(&ci, @intCast(l.p.offset), packing.len, l.p.kind)) });
        if (std.mem.sliceTo(l.p.def_text, 0).len != 0) o.str(std.mem.sliceTo(l.p.def_text, 0)) else o.raw("null");
        o.raw(",\"minimum\":");
        writeNumberOrNull(o, l.p.min);
        o.raw(",\"maximum\":");
        writeNumberOrNull(o, l.p.max);
        const choices = std.mem.sliceTo(l.p.choices, 0);
        if (choices.len != 0) {
            o.raw(",\"choices_as_werkkzeug3_writes_them\":");
            o.str(choices);
        }
        if (l.more != 0) o.print(",\"further_panel_lines_for_the_same_words\":{d}", .{l.more});
        o.raw("}");
    }
    o.raw("],\"other_panel_lines\":[");
    var k: u32 = 0;
    var first = true;
    while (k < ci.param_count) : (k += 1) {
        var p: c.swz_param_info_t = undefined;
        if (c.swz_class_param(ci_index, k, &p) != 0) return cx.core();
        if (isWordLine(p.kind) and p.offset >= 0) continue;
        if (!first) o.raw(",");
        first = false;
        o.raw("{\"panel_label\":");
        o.str(std.mem.sliceTo(p.label, 0));
        o.raw(",\"kind\":");
        o.str(kind_names[@min(p.kind, kind_names.len - 1)]);
        o.print(",\"index\":{d}}}", .{p.offset});
    }
    o.raw("],\"values_schema\":");
    writeClassSchema(o, &ci, lines);
    o.raw(",\"note\":\"A choice, mask or flags line is the whole word as a whole number; several flags lines can share one word, each owning some of its bits, in werkkzeug3's own choice notation. Where the panel has further lines for the same words, werkkzeug3 shows one of them depending on the operator's other values; the first is given here. A number outside the panel's range is refused, as the panel would not take it. Links and strings are set with set_link and set_string by their index.\"}");
}

// ---- pictures ---------------------------------------------------------------------------------------------------------------

/// A PNG with stored (uncompressed) data: every byte of the picture, readable everywhere.
fn png(a: Alloc, w: u32, h: u32, rgba: []const u8) ?[]u8 {
    const row = @as(usize, w) * 4 + 1;
    const raw_len = row * h;
    var o: std.ArrayList(u8) = .empty;
    const Chunk = struct {
        fn f(list: *std.ArrayList(u8), al: Alloc, kind: *const [4]u8, data: []const u8) bool {
            var b: [4]u8 = undefined;
            std.mem.writeInt(u32, &b, @intCast(data.len), .big);
            list.appendSlice(al, &b) catch return false;
            list.appendSlice(al, kind) catch return false;
            list.appendSlice(al, data) catch return false;
            var crc = std.hash.Crc32.init();
            crc.update(kind);
            crc.update(data);
            std.mem.writeInt(u32, &b, crc.final(), .big);
            list.appendSlice(al, &b) catch return false;
            return true;
        }
    };
    o.appendSlice(a, "\x89PNG\r\n\x1a\n") catch return null;
    var ihdr: [13]u8 = undefined;
    std.mem.writeInt(u32, ihdr[0..4], w, .big);
    std.mem.writeInt(u32, ihdr[4..8], h, .big);
    ihdr[8] = 8;
    ihdr[9] = 6; // red, green, blue, alpha
    ihdr[10] = 0;
    ihdr[11] = 0;
    ihdr[12] = 0;
    if (!Chunk.f(&o, a, "IHDR", &ihdr)) return null;
    var z: std.ArrayList(u8) = .empty;
    z.appendSlice(a, &.{ 0x78, 0x01 }) catch return null;
    var pos: usize = 0;
    var line: usize = 0;
    var raw = a.alloc(u8, raw_len) catch return null;
    while (line < h) : (line += 1) {
        raw[line * row] = 0;
        @memcpy(raw[line * row + 1 ..][0 .. row - 1], rgba[line * (row - 1) ..][0 .. row - 1]);
    }
    while (pos < raw_len) {
        const n = @min(raw_len - pos, 65535);
        const last: u8 = if (pos + n == raw_len) 1 else 0;
        var hd: [5]u8 = undefined;
        hd[0] = last;
        std.mem.writeInt(u16, hd[1..3], @intCast(n), .little);
        std.mem.writeInt(u16, hd[3..5], ~@as(u16, @intCast(n)), .little);
        z.appendSlice(a, &hd) catch return null;
        z.appendSlice(a, raw[pos .. pos + n]) catch return null;
        pos += n;
    }
    var ad: [4]u8 = undefined;
    std.mem.writeInt(u32, &ad, std.hash.Adler32.hash(raw), .big);
    z.appendSlice(a, &ad) catch return null;
    if (!Chunk.f(&o, a, "IDAT", z.items)) return null;
    if (!Chunk.f(&o, a, "IEND", "")) return null;
    return o.items;
}

// ---- stereo -----------------------------------------------------------------------------------------------------------------

const stereo_kinds = [_][]const u8{ "none", "relief", "pair", "photograph" };

fn writeStereo(o: *Out) void {
    var v: c.swz_stereo_t = undefined;
    c.swz_stereo(st.doc, &v);
    o.raw("{\"kind\":");
    o.str(stereo_kinds[v.kind]);
    switch (v.kind) {
        c.SWZ_STEREO_RELIEF => {
            o.print(",\"picture\":{d},\"relief_is_brightness\":{},", .{ v.first, v.luma != 0 });
            if (v.luma == 0) o.print("\"relief\":{d},", .{v.second});
            o.print("\"edge\":\"{s}\",\"behind\":{d},\"front\":{d},\"deepest\":{d},\"surface\":{d},\"highest\":{d}", .{ if (v.edge_cut != 0) "cut" else "wrap", v.behind, v.front, v.deepest, v.surface, v.highest });
            o.raw(",\"said\":\"One picture and its relief: the relief's brightness is the height. The height `surface` lies in the picture's plane, `deepest` lies `behind` pixels of parallax behind it and `highest` lies `front` pixels in front, for an eye 1920 pixels wide; the pixels scale with the eye's width. An operator id 0 is not named yet.\"");
        },
        c.SWZ_STEREO_PAIR, c.SWZ_STEREO_PHOTOGRAPH => {
            o.print(",\"left\":{d},\"right\":{d}", .{ v.first, v.second });
            if (v.kind == c.SWZ_STEREO_PHOTOGRAPH) {
                o.raw(",\"source\":");
                o.str(v.source[0..v.source_len]);
                o.raw(",\"said\":\"A stereo photograph is the source: its two eyes are the targets of two procedures, one for each eye. Only the person names the photograph. An operator id 0 is not named yet.\"");
            } else o.raw(",\"said\":\"Two procedures, one for each eye, each drawn as any texture. An operator id 0 is not named yet.\"");
        },
        else => o.raw(",\"said\":\"The project is not stereo: its file is a file as werkkzeug3 writes it.\""),
    }
    o.raw("}");
}

fn toolReadStereo(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{});
    writeStereo(&cx.out);
}

fn numberOr(g: Args, name: []const u8, default: f32) Refusal!f32 {
    const v = g.get(name) orelse return default;
    return switch (v) {
        .integer => |i| @floatFromInt(i),
        .float => |f| @floatCast(f),
        else => g.cx.fail("\"{s}\" must be a number", .{name}),
    };
}

fn toolSetStereo(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{ "kind", "picture", "relief", "relief_is_brightness", "left", "right", "edge", "behind", "front", "deepest", "surface", "highest", "why" });
    var v: c.swz_stereo_t = undefined;
    c.swz_stereo(st.doc, &v);
    const kind_text = try g.text("kind");
    var kind: u32 = 99;
    for (stereo_kinds, 0..) |k, i| {
        if (std.mem.eql(u8, k, kind_text)) kind = @intCast(i);
    }
    if (kind == 99) return cx.fail("\"kind\" is \"none\", \"relief\", \"pair\" or \"photograph\", not \"{s}\"", .{kind_text});
    if (kind == c.SWZ_STEREO_PHOTOGRAPH and v.kind != c.SWZ_STEREO_PHOTOGRAPH)
        return cx.fail("only the person names a stereo photograph as the source (it is a file of theirs); once it is named, set_stereo with kind \"photograph\" names the two eyes' procedures", .{});
    const relief_only = [_][]const u8{ "picture", "relief", "relief_is_brightness", "edge", "behind", "front", "deepest", "surface", "highest" };
    const eyes_only = [_][]const u8{ "left", "right" };
    for (relief_only) |n| {
        if (kind != c.SWZ_STEREO_RELIEF and g.get(n) != null) return cx.fail("\"{s}\" belongs to the kind \"relief\"", .{n});
    }
    for (eyes_only) |n| {
        if (kind != c.SWZ_STEREO_PAIR and kind != c.SWZ_STEREO_PHOTOGRAPH and g.get(n) != null) return cx.fail("\"{s}\" belongs to the kinds \"pair\" and \"photograph\"", .{n});
    }
    const eyes_before = v.kind == c.SWZ_STEREO_PAIR or v.kind == c.SWZ_STEREO_PHOTOGRAPH;
    const eyes_after = kind == c.SWZ_STEREO_PAIR or kind == c.SWZ_STEREO_PHOTOGRAPH;
    if (kind != v.kind and !(eyes_before and eyes_after)) {
        // another way: its values start as a new document's
        v.first = 0;
        v.second = 0;
        v.luma = 0;
        v.edge_cut = 0;
        v.behind = 10;
        v.front = 0;
        v.deepest = 0;
        v.surface = 255;
        v.highest = 255;
    }
    v.kind = kind;
    if (kind == c.SWZ_STEREO_RELIEF) {
        if (g.get("picture") != null) v.first = (try opById(cx, try g.int("picture", 1, 0xffffffff))).id;
        if (g.get("relief") != null) {
            v.second = (try opById(cx, try g.int("relief", 1, 0xffffffff))).id;
            v.luma = 0;
        }
        if (g.get("relief_is_brightness") != null) v.luma = @intFromBool(try g.flag("relief_is_brightness"));
        const edge = try g.textOr("edge", if (v.edge_cut != 0) "cut" else "wrap");
        if (std.mem.eql(u8, edge, "cut")) v.edge_cut = 1 else if (std.mem.eql(u8, edge, "wrap")) v.edge_cut = 0 else return cx.fail("\"edge\" is \"wrap\" (the picture tiles) or \"cut\"", .{});
        v.behind = try numberOr(g, "behind", v.behind);
        v.front = try numberOr(g, "front", v.front);
        v.deepest = @intCast(try g.intOr("deepest", 0, 255, v.deepest));
        v.surface = @intCast(try g.intOr("surface", 0, 255, v.surface));
        v.highest = @intCast(try g.intOr("highest", 0, 255, v.highest));
    } else if (eyes_after) {
        if (g.get("left") != null) v.first = (try opById(cx, try g.int("left", 1, 0xffffffff))).id;
        if (g.get("right") != null) v.second = (try opById(cx, try g.int("right", 1, 0xffffffff))).id;
    }
    const mode = try begin(cx, g, "stereo: {s}", .{kind_text});
    try simpleChange(cx, g, mode, c.swz_set_stereo(st.doc, &v));
}

fn toolDrawStereo(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{ "eye_width", "picture", "text_hands_on" });
    const want = try g.textOr("picture", "png");
    const as_png = std.mem.eql(u8, want, "png");
    if (!as_png and !std.mem.eql(u8, want, "none")) return cx.fail("\"picture\" is \"png\" (the picture is sent) or \"none\" (only its size and checksum)", .{});
    var lim = st.limits;
    lim.text_rule = if (try g.flagOr("text_hands_on", false)) 1 else 0;
    lim.bits = c.swz_bits(st.doc);
    var pr: c.swz_pair_t = undefined;
    var own = true;
    const eye_width: u32 = @intCast(try g.intOr("eye_width", 0, 16384, 0));
    if (st.split) |sp| switch (sp.phase) {
        .prepare => {
            // a holder with a window draws the two eyes outside its own thread, from the job of this moment
            sp.eye_width = eye_width;
            sp.text_rule = lim.text_rule;
            return;
        },
        .finish => {
            pr = sp.pair.?.*;
            own = false;
        },
    } else if (c.swz_draw_stereo(st.doc, eye_width, &lim, &pr) != 0) return cx.core();
    defer if (own) c.swz_free(pr.pair.rgba);
    const n = @as(usize, pr.pair.width) * pr.pair.height * (if (pr.pair.bits == 16) @as(usize, 8) else 4);
    const hex = sha256Hex(pr.pair.rgba[0..n]);
    const o = &cx.out;
    o.print("{{\"bits_per_channel\":{d},", .{pr.pair.bits});
    o.print("\"eye_width\":{d},\"eye_height\":{d},\"layout\":\"full side by side, the left eye first: the left eye is columns 0 to {d}, the right eye the columns after it\",\"cut_columns_each_side\":{d},\"parallax_behind_px\":{d},\"parallax_front_px\":{d},\"operators\":{d},\"sha256\":\"{s}\",\"sha256_covers\":\"red, green, blue and alpha of every pixel of the two eyes side by side\"", .{ pr.eye_width, pr.pair.height, pr.eye_width - 1, pr.cut, pr.behind_px, pr.front_px, pr.pair.ops, hex });
    if (as_png) {
        var b: [*c]u8 = null;
        var len: usize = 0;
        if (c.swz_pns_bits(pr.pair.rgba, pr.eye_width, pr.pair.height, pr.pair.bits, &b, &len) != 0) return cx.core();
        defer c.swz_free(b);
        cx.image = cx.a.dupe(u8, b[0..len]) catch return cx.fail("out of memory for the picture", .{});
        o.raw(",\"picture\":\"a PNG with the stereo mark sTER (mode 1, the left eye on the left); clear columns stand between the eyes where the mark's padding rule asks for them\"");
    }
    o.raw("}");
}

/// A picture of 16 bits a channel as a PNG (eye_width 0), or a pair as a PNG with sTER.
fn deepPng(cx: *Ctx, rgba: [*c]const u8, width: u32, height: u32, eye_width: u32) Refusal![]u8 {
    var b: [*c]u8 = null;
    var len: usize = 0;
    const rc = if (eye_width != 0) c.swz_pns_bits(rgba, eye_width, height, 16, &b, &len) else c.swz_png_bits(rgba, width, height, 16, &b, &len);
    if (rc != 0) return cx.core();
    defer c.swz_free(b);
    return cx.a.dupe(u8, b[0..len]) catch return cx.fail("out of memory for the picture", .{});
}

const shape_names = [_][]const u8{ "sphere", "plane", "cube" };

/// The material view: the texture on a lit sphere, plane or cube with its relief, drawn with two cameras.
fn toolDrawMaterial(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{ "texture", "shape", "eye_width", "eye_height", "yaw", "pitch", "relief", "relief_from", "repeats", "one_camera", "quality", "picture", "text_hands_on" });
    const id = try textureId(cx, g);
    const want = try g.textOr("picture", "png");
    const as_png = std.mem.eql(u8, want, "png");
    if (!as_png and !std.mem.eql(u8, want, "none")) return cx.fail("\"picture\" is \"png\" (the picture is sent) or \"none\" (only its size and checksum)", .{});
    const shape_text = try g.textOr("shape", "sphere");
    var shape: u32 = 99;
    for (shape_names, 0..) |nm, i| {
        if (std.mem.eql(u8, nm, shape_text)) shape = @intCast(i);
    }
    if (shape == 99) return cx.fail("\"shape\" is \"sphere\", \"plane\" or \"cube\", not \"{s}\"", .{shape_text});
    const ew: u32 = @intCast(try g.intOr("eye_width", 16, 4096, 512));
    var view: c.swz_material_t = .{
        .shape = shape,
        .two_cameras = if (try g.flagOr("one_camera", false)) 0 else 1,
        .eye_width = ew,
        .height = @intCast(try g.intOr("eye_height", 16, 4096, ew)),
        .yaw = try numberOr(g, "yaw", 0.08),
        .pitch = try numberOr(g, "pitch", 0.06),
        .relief = try numberOr(g, "relief", 0.06),
        .repeats = @intCast(try g.intOr("repeats", 1, 16, 1)),
        .quality = @intCast(try g.intOr("quality", 1, 2, 1)),
        .relief_from = 0,
    };
    const from = try g.textOr("relief_from", "rule");
    if (std.mem.eql(u8, from, "brightness")) view.relief_from = 1 else if (std.mem.eql(u8, from, "alpha")) view.relief_from = 2 else if (!std.mem.eql(u8, from, "rule"))
        return cx.fail("\"relief_from\" is \"rule\" (a modern operator's height is its alpha, any other picture's is its brightness), \"brightness\" or \"alpha\"", .{});
    var lim = st.limits;
    lim.text_rule = if (try g.flagOr("text_hands_on", false)) 1 else 0;
    lim.bits = c.swz_bits(st.doc);
    var pr: c.swz_pair_t = undefined;
    var own = true;
    if (st.split) |sp| switch (sp.phase) {
        .prepare => {
            // a holder with a window draws the view outside its own thread, from the job of this moment
            sp.id = id;
            sp.view = view;
            sp.text_rule = lim.text_rule;
            return;
        },
        .finish => {
            pr = sp.pair.?.*;
            own = false;
        },
    } else {
        var job: [*c]u8 = null;
        var job_len: usize = 0;
        if (c.swz_material_job(st.doc, id, &view, &job, &job_len) != 0) return cx.core();
        defer c.swz_free(job);
        if (c.swz_draw_stereo_job(job, job_len, &lim, &pr) != 0) return cx.core();
    }
    defer if (own) c.swz_free(pr.pair.rgba);
    const n = @as(usize, pr.pair.width) * pr.pair.height * (if (pr.pair.bits == 16) @as(usize, 8) else 4);
    const hex = sha256Hex(pr.pair.rgba[0..n]);
    var scene: [7]f32 = undefined;
    c.swz_material_scene(&scene);
    const o = &cx.out;
    o.print("{{\"shape\":\"{s}\",\"cameras\":{d},\"bits_per_channel\":{d},\"eye_width\":{d},\"eye_height\":{d},\"layout\":\"{s}\"", .{ shape_names[shape], if (view.two_cameras != 0) @as(u32, 2) else 1, pr.pair.bits, pr.eye_width, pr.pair.height, if (view.two_cameras != 0) "full side by side, the left eye first" else "one camera: the two halves are the same picture" });
    o.print(",\"parallax_front_px\":{d:.3},\"parallax_behind_px\":{d:.3},\"parallax_note\":\"the object's nearest point lies this many pixels in front of the screen, the wall behind it this many behind; the plane through the object's centre has none\"", .{ pr.front_px, pr.behind_px });
    o.print(",\"scene\":{{\"camera_distance\":{d},\"window_half_height\":{d},\"cameras_apart\":{d:.6},\"wall_distance\":{d},\"sphere_radius\":{d},\"plane_half_side\":{d},\"cube_half_side\":{d},\"axes\":\"parallel; both cameras look through the one window at the object's centre\"}}", .{ scene[0], scene[1], scene[2], scene[3], scene[4], scene[5], scene[6] });
    o.print(",\"operators\":{d},\"sha256\":\"{s}\",\"sha256_covers\":\"red, green, blue and alpha of every pixel of the two eyes side by side\"", .{ pr.pair.ops, hex });
    if (as_png) {
        var b: [*c]u8 = null;
        var len: usize = 0;
        if (c.swz_pns_bits(pr.pair.rgba, pr.eye_width, pr.pair.height, pr.pair.bits, &b, &len) != 0) return cx.core();
        defer c.swz_free(b);
        cx.image = cx.a.dupe(u8, b[0..len]) catch return cx.fail("out of memory for the picture", .{});
        o.raw(",\"picture\":\"a PNG with the stereo mark sTER (mode 1, the left eye on the left)\"");
    }
    o.raw("}");
}

/// The bits of each channel of the project's pictures.
fn toolSetPictureDepth(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{ "bits", "why" });
    const bits = try g.int("bits", 8, 16);
    if (bits != 8 and bits != 16) return cx.fail("\"bits\" is 8 or 16", .{});
    const mode = try begin(cx, g, "pictures of {d} bits a channel", .{bits});
    try simpleChange(cx, g, mode, c.swz_set_bits(st.doc, @intCast(bits)));
}

/// The fitter as a partner's tool: it reads a picture the person chose and lays the procedure it found on a page.
/// A partner names no file and types no procedure: the picture is the person's, the procedure comes from the
/// picture's pixels. The fit runs in the person's editor (the holder with a window), outside its thread.
fn toolFitPicture(cx: *Ctx, g: Args) Refusal!void {
    // what the picture shows (swz-fit --kind) is the person's to say, in How to Fit; a partner never says it (row 1022)
    if (g.get("kind") != null) return cx.fail("fit_picture cannot say what the picture shows (\"kind\"): only the person says it, in How to Fit", .{});
    try g.only(&.{ "picture", "name", "procedures", "under", "laid_by", "amount", "seam", "tile_tone", "join_tone", "bands", "thin_joints", "ask_for", "glyph_seeds", "why" });
    var v: c.swz_stereo_t = undefined;
    c.swz_stereo(st.doc, &v);
    const has_photo = v.kind == c.SWZ_STEREO_PHOTOGRAPH;
    // what is asked of the fit, as the adapter's arguments; every value is one of the adapter's own words
    var fa: [320]u8 = undefined;
    var fl: usize = 0;
    const Add = struct {
        fn word(buf: []u8, at: *usize, w: []const u8) void {
            @memcpy(buf[at.*..][0..w.len], w);
            buf[at.* + w.len] = 0;
            at.* += w.len + 1;
        }
    };
    const counts = [_][]const u8{ "1", "4", "4x2", "2x4", "16", "8x4", "4x8", "32" };
    const procedures = try g.textOr("procedures", "1");
    var known = false;
    for (counts) |k| known = known or std.mem.eql(u8, k, procedures);
    if (!known) return cx.fail("\"procedures\" is how many procedures the picture gets: \"1\", \"4\", \"4x2\" (eight, four across), \"2x4\" (eight, two across), \"16\", \"8x4\" or \"32\" (thirty-two, eight across) or \"4x8\" (thirty-two, four across)", .{});
    const under = try g.textOr("under", "none");
    if (std.mem.eql(u8, under, "none")) {
        if (!std.mem.eql(u8, procedures, "1")) {
            Add.word(&fa, &fl, "--procedures");
            Add.word(&fa, &fl, procedures);
        }
        if (g.get("laid_by") != null or g.get("amount") != null) return cx.fail("\"laid_by\" and \"amount\" say how a result is laid over another: they need \"under\"", .{});
    } else {
        known = false;
        for (counts) |k| known = known or std.mem.eql(u8, k, under);
        if (!known or std.mem.eql(u8, under, procedures)) return cx.fail("\"under\" is the result laid underneath: \"none\", or another count than \"procedures\" (\"1\", \"4\", \"4x2\", \"2x4\", \"16\")", .{});
        var lb: [16]u8 = undefined;
        Add.word(&fa, &fl, "--layers");
        Add.word(&fa, &fl, std.fmt.bufPrint(&lb, "{s},{s}", .{ under, procedures }) catch unreachable);
        const laid = try g.textOr("laid_by", "alpha");
        if (!(std.mem.eql(u8, laid, "alpha") or std.mem.eql(u8, laid, "height") or std.mem.eql(u8, laid, "dark") or std.mem.eql(u8, laid, "light")))
            return cx.fail("\"laid_by\" is \"alpha\" (everywhere), \"height\" (where the upper result stands high), \"dark\" (its dark marks) or \"light\" (its light ink)", .{});
        Add.word(&fa, &fl, "--mask");
        Add.word(&fa, &fl, laid);
        const amount = try numberOr(g, "amount", 0.5);
        if (!(amount >= 0 and amount <= 1)) return cx.fail("\"amount\" is 0 to 1", .{});
        var ab: [16]u8 = undefined;
        Add.word(&fa, &fl, "--amount");
        Add.word(&fa, &fl, std.fmt.bufPrint(&ab, "{d:.3}", .{amount}) catch unreachable);
    }
    const seam = try g.textOr("seam", "smooth");
    if (!(std.mem.eql(u8, seam, "cut") or std.mem.eql(u8, seam, "mix") or std.mem.eql(u8, seam, "keep") or std.mem.eql(u8, seam, "smooth")))
        return cx.fail("\"seam\" is how the tiles meet: \"cut\", \"mix\", \"keep\" or \"smooth\"", .{});
    if (!std.mem.eql(u8, seam, "smooth")) {
        Add.word(&fa, &fl, "--seam");
        Add.word(&fa, &fl, seam);
    }
    // the tone between tiles (row 1022, continuation 4): swz-fit --tile-tone and --join-tone
    // each starts as swz-fit starts it (own, photograph), and is sent only when the partner asks for the other
    const tile_tone = try g.textOr("tile_tone", "own");
    if (std.mem.eql(u8, tile_tone, "join")) {
        Add.word(&fa, &fl, "--tile-tone");
        Add.word(&fa, &fl, "join");
    } else if (!std.mem.eql(u8, tile_tone, "own")) return cx.fail("\"tile_tone\" is \"own\" (each tile's procedure draws its whole tone) or \"join\" (the join lays the tone at a tile's size and above)", .{});
    const join_tone = try g.textOr("join_tone", "photograph");
    if (std.mem.eql(u8, join_tone, "tiles")) {
        Add.word(&fa, &fl, "--join-tone");
        Add.word(&fa, &fl, "tiles");
    } else if (!std.mem.eql(u8, join_tone, "photograph")) return cx.fail("\"join_tone\" is \"tiles\" (the join lays the means the tiles' procedures draw) or \"photograph\" (the photograph's own tile means)", .{});
    if ((g.get("tile_tone") != null or g.get("join_tone") != null) and std.mem.eql(u8, procedures, "1") and std.mem.eql(u8, under, "none"))
        return cx.fail("\"tile_tone\" and \"join_tone\" choose the tone between tiles: one procedure for the whole picture has no tiles (\"procedures\" 4 or more)", .{});
    const bands = try g.textOr("bands", "all");
    if (std.mem.eql(u8, bands, "7")) {
        Add.word(&fa, &fl, "--option");
        Add.word(&fa, &fl, "bands=7");
    } else if (!std.mem.eql(u8, bands, "all")) return cx.fail("\"bands\" is \"all\" (the noise's sizes read on every band) or \"7\" (on the seven finest)", .{});
    const joints = try g.textOr("thin_joints", "bounded");
    if (std.mem.eql(u8, joints, "as_read")) {
        Add.word(&fa, &fl, "--option");
        Add.word(&fa, &fl, "jointwarp=keep");
    } else if (!std.mem.eql(u8, joints, "bounded")) return cx.fail("\"thin_joints\" is \"bounded\" (a thin joint's wobble no wider than a quarter of it) or \"as_read\"", .{});
    const glyph_seeds = try g.textOr("glyph_seeds", "none");
    if (std.mem.eql(u8, glyph_seeds, "fitter")) {
        Add.word(&fa, &fl, "--glyphs");
        Add.word(&fa, &fl, "fitter");
    } else if (!std.mem.eql(u8, glyph_seeds, "none")) return cx.fail("\"glyph_seeds\" is \"none\" (no glyph is looked for) or \"fitter\" (the fitter places glyph seeds by itself, where a glyph of the machine's fonts lies over the picture's ink)", .{});
    if (g.get("ask_for")) |val| {
        const asks = [_][]const u8{ "bevel", "shadow", "hue", "darkjoint", "finegrain", "second", "hollow", "framed" };
        if (val != .array or val.array.items.len == 0 or val.array.items.len > asks.len) return cx.fail("\"ask_for\" is a list of what the eye asks of the fit: \"bevel\", \"shadow\", \"hue\", \"darkjoint\", \"finegrain\", \"second\", \"hollow\", \"framed\"", .{});
        var ob: [80]u8 = undefined;
        var ol: usize = 0;
        for (val.array.items) |it| {
            known = false;
            if (it == .string) {
                for (asks) |k| known = known or std.mem.eql(u8, k, it.string);
            }
            if (!known) return cx.fail("\"ask_for\" is a list of what the eye asks of the fit: \"bevel\", \"shadow\", \"hue\", \"darkjoint\", \"finegrain\", \"second\", \"hollow\", \"framed\"", .{});
            ol += (std.fmt.bufPrint(ob[ol..], "{s}{s}", .{ if (ol == 0) "on=" else ",", it.string }) catch unreachable).len;
        }
        Add.word(&fa, &fl, "--option");
        Add.word(&fa, &fl, ob[0..ol]);
    }
    const what = try g.textOr("picture", if (has_photo) "photograph" else "chosen");
    var which: u32 = fit_chosen;
    if (std.mem.eql(u8, what, "photograph")) {
        if (!has_photo) return cx.fail("the project has no stereo photograph as its source; only the person names one (the Stereo panel of the editor). \"picture\":\"chosen\" fits the picture the person chose in the editor's Fit panel", .{});
        which = fit_photograph;
    } else if (!std.mem.eql(u8, what, "chosen")) return cx.fail("\"picture\" is \"chosen\" (the picture the person chose in the editor's Fit panel) or \"photograph\" (the project's stereo photograph, one fit for each eye)", .{});
    const name = try toLatin1(cx, "\"name\"", try g.textOr("name", ""));
    if (name.len > 16) return cx.fail("\"name\" is the procedure's name on its page: at most 16 letters, so that the names of its parts fit werkkzeug3's limit", .{});
    for (name) |ch| {
        if (!(std.ascii.isAlphanumeric(ch) or ch == '_' or ch == '-')) return cx.fail("\"name\" holds letters, digits, - and _ only", .{});
    }
    const sp = st.split orelse
        return cx.fail("fit_picture works in the person's editor, where the person chooses the picture and sees the fit: this server holds the project without a window. Ask the person to open the project in Stereo Werkkzeug and start the server with --attach", .{});
    switch (sp.phase) {
        .prepare => {
            _ = try applyMode(cx); // refused at once when the person has not chosen how partners work
            sp.which = which;
            sp.name_len = name.len;
            @memcpy(sp.name[0..name.len], name);
            sp.fit_args_len = fl;
            @memcpy(sp.fit_args[0..fl], fa[0..fl]);
            return;
        },
        .finish => {},
    }
    if (sp.script_count == 0 or sp.name_len == 0) return cx.fail("the fitter gave no procedure", .{});
    const base = sp.name[0..sp.name_len];
    const mode = try begin(cx, g, "fit {s} from {s}", .{ base, if (which == fit_photograph) "the stereo photograph, one fit for each eye" else "the picture the person chose" });
    var roots: [2]u32 = .{ 0, 0 };
    var pages: [2]u32 = .{ 0, 0 };
    for (0..sp.script_count) |k| {
        var nb: [40]u8 = undefined;
        const nm = if (sp.script_count == 1) base else (std.fmt.bufPrint(&nb, "{s}.{s}", .{ base, if (k == 0) "L" else "R" }) catch base);
        if (c.swz_add_page(st.doc, nm.ptr, @intCast(nm.len), &pages[k]) != 0 or
            c.swz_place_procedure(st.doc, pages[k], nm.ptr, @intCast(nm.len), sp.scripts[k].ptr, sp.scripts[k].len, 0, &roots[k]) != 0)
        {
            const e = cx.core();
            cancelStep();
            return e;
        }
    }
    if (sp.script_count == 2) {
        // the two results are the photograph's left and right procedures
        c.swz_stereo(st.doc, &v);
        v.first = roots[0];
        v.second = roots[1];
        if (c.swz_set_stereo(st.doc, &v) != 0) {
            const e = cx.core();
            cancelStep();
            return e;
        }
    }
    var extra: [160]u8 = undefined;
    try finish(cx, mode, if (sp.script_count == 2)
        (std.fmt.bufPrint(&extra, ",\"left\":{d},\"right\":{d},\"left_page\":{d},\"right_page\":{d}", .{ roots[0], roots[1], pages[0], pages[1] }) catch "")
    else
        (std.fmt.bufPrint(&extra, ",\"procedure\":{d},\"page\":{d}", .{ roots[0], pages[0] }) catch ""));
}

fn textureId(cx: *Ctx, g: Args) Refusal!u32 {
    const v = g.get("texture") orelse return cx.fail("{s} needs the argument \"texture\": a texture's name, or its id", .{g.tool});
    var ids: [*c]u32 = null;
    var count: u32 = 0;
    if (c.swz_textures(st.doc, &ids, &count) != 0) return cx.core();
    defer c.swz_free(ids);
    switch (v) {
        .string => |s| {
            const name = try toLatin1(cx, "\"texture\"", s);
            for (ids[0..count]) |id| {
                const op = try opById(cx, id);
                if (std.mem.eql(u8, op.name[0..op.name_len], name)) return id;
            }
            return cx.fail("no named texture is called \"{s}\"; list_textures gives the names", .{s});
        },
        else => {
            const id = try g.intOf("texture", v, 0, 0xffffffff);
            for (ids[0..count]) |t| if (t == id) return t;
            return cx.fail("the operator {d} is not a named texture the editor's rules draw; list_textures gives them", .{id});
        },
    }
}

fn toolDrawTexture(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{ "texture", "picture", "text_hands_on" });
    const id = try textureId(cx, g);
    const want = try g.textOr("picture", "png");
    const as_png = std.mem.eql(u8, want, "png");
    if (!as_png and !std.mem.eql(u8, want, "none")) return cx.fail("\"picture\" is \"png\" (the picture is sent) or \"none\" (only its size and checksum)", .{});
    var lim = st.limits;
    lim.text_rule = if (try g.flagOr("text_hands_on", false)) 1 else 0;
    lim.bits = c.swz_bits(st.doc); // the picture at the document's own depth
    var pic: c.swz_picture_t = undefined;
    var own = true;
    if (st.split) |sp| switch (sp.phase) {
        .prepare => {
            sp.id = id;
            sp.text_rule = lim.text_rule;
            return;
        },
        .finish => {
            // the picture was drawn from the texture as it stood at the first half
            if (sp.id != id) return cx.fail("the project changed while the picture was being drawn, and the texture asked for is now another operator; call draw_texture again", .{});
            pic = sp.pic.?.*;
            own = false;
        },
    } else if (c.swz_draw(st.doc, id, &lim, &pic) != 0) return cx.core();
    defer if (own) c.swz_free(pic.rgba);
    const n = @as(usize, pic.width) * pic.height * (if (pic.bits == 16) @as(usize, 8) else 4);
    var h = std.crypto.hash.sha2.Sha256.init(.{});
    var hd: [8]u8 = undefined;
    std.mem.writeInt(i32, hd[0..4], @intCast(pic.width), .little);
    std.mem.writeInt(i32, hd[4..8], @intCast(pic.height), .little);
    h.update(&hd);
    h.update(pic.rgba[0..n]);
    var dig: [32]u8 = undefined;
    h.final(&dig);
    const op = try opById(cx, id);
    const o = &cx.out;
    o.print("{{\"id\":{d},\"name\":", .{id});
    o.latin1(op.name[0..op.name_len]);
    o.print(",\"width\":{d},\"height\":{d},\"bits_per_channel\":{d},\"operators\":{d},\"text_operators_handed_on\":{d},\"sha256\":\"{s}\",\"sha256_covers\":\"{s}\",\"seconds\":{d:.3},\"peak_megabytes\":{d}", .{ pic.width, pic.height, pic.bits, pic.ops, pic.text_handed_on, &std.fmt.bytesToHex(dig, .lower), if (pic.bits == 16) "width and height as two 32-bit little-endian numbers, then red, green, blue and alpha of every pixel, two bytes each, the low byte first" else "width and height as two 32-bit little-endian numbers, then red, green, blue and alpha of every pixel (what `wz manifest` prints)", pic.seconds, pic.peak_bytes >> 20 });
    // what the drawing said beside its picture: the fonts that drew its texts
    var notes_len: u32 = 0;
    const notes = c.swz_draw_notes(&notes_len);
    if (notes_len != 0 and st.split == null) {
        // The same notes without a language, for a client that has the catalogue (wz messages).
        var recs_len: u32 = 0;
        const recs = c.swz_draw_note_records(&recs_len);
        const said = if (st.note_language != 0)
            st.format_notes.?(cx.a, st.note_language, recs[0..recs_len]) orelse
                return cx.fail("The drawing's note records could not be read in the requested language. Install a matching build of the server and its catalogue, then draw the texture again.", .{})
        else
            std.mem.trimEnd(u8, notes[0..notes_len], "\n");
        o.raw(",\"notes\":");
        o.str(said);
        o.raw(",\"notes_catalogue\":[");
        var lines = std.mem.tokenizeScalar(u8, recs[0..recs_len], '\n');
        var first = true;
        while (lines.next()) |line| {
            var f = std.mem.splitScalar(u8, line, '\t');
            const num = f.next() orelse continue;
            if (!first) o.raw(",");
            first = false;
            o.raw("{\"number\":");
            o.raw(num);
            o.raw(",\"values\":[");
            var fv = true;
            while (f.next()) |v| {
                if (!fv) o.raw(",");
                fv = false;
                o.str(v);
            }
            o.raw("]}");
        }
        o.raw("]");
    } else if (st.split != null and front_notes_len != 0) {
        // a front end drew the picture itself and hands on what the drawing said, as it says it to the person
        o.raw(",\"notes\":");
        o.str(front_notes[0..front_notes_len]);
    }
    o.raw("}");
    if (as_png) {
        if (pic.bits == 16) {
            cx.image = try deepPng(cx, pic.rgba, pic.width, pic.height, 0);
        } else cx.image = png(cx.a, pic.width, pic.height, pic.rgba[0..n]) orelse return cx.fail("out of memory for the picture", .{});
    }
}

fn toolExportTexture(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{ "texture", "form" });
    const id = try textureId(cx, g);
    const form = try g.textOr("form", "typed-text");
    const o = &cx.out;
    if (std.mem.eql(u8, form, "typed-text")) {
        var text: [*c]u8 = null;
        var len: usize = 0;
        if (c.swz_graph_text(st.doc, id, &text, &len) != 0) return cx.core();
        defer c.swz_free(text);
        o.print("{{\"id\":{d},\"form\":\"typed-text\",\"graph\":", .{id});
        o.latin1(text[0..len]);
        o.raw("}");
    } else if (std.mem.eql(u8, form, "packed")) {
        var bytes: [*c]u8 = null;
        var len: usize = 0;
        if (c.swz_graph_pack(st.doc, id, &bytes, &len) != 0) return cx.core();
        defer c.swz_free(bytes);
        const enc = std.base64.standard.Encoder;
        const b64 = cx.a.alloc(u8, enc.calcSize(len)) catch return cx.fail("out of memory", .{});
        _ = enc.encode(b64, bytes[0..len]);
        o.print("{{\"id\":{d},\"form\":\"packed\",\"bytes\":{d},\"sha256\":\"{s}\",\"base64\":\"{s}\"}}", .{ id, len, &sha256Hex(bytes[0..len]), b64 });
    } else return cx.fail("\"form\" is \"typed-text\" (one operator per line) or \"packed\" (the packed graph STG2, as base64)", .{});
}

fn toolExportProjectText(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{ "labels", "max_bytes" });
    const labels = try g.flagOr("labels", true);
    const max = try g.intOr("max_bytes", 1, 64 << 20, 1 << 20);
    var text: [*c]u8 = null;
    var len: usize = 0;
    if (c.swz_write_text(st.doc, @intFromBool(labels), &text, &len) != 0) return cx.core();
    defer c.swz_free(text);
    if (len > max) return cx.fail("the project as text is {d} bytes, more than max_bytes ({d}); raise max_bytes (up to 67108864), or read it in parts with list_operators and read_operator", .{ len, max });
    const o = &cx.out;
    o.print("{{\"bytes\":{d},\"labels\":{s},\"text\":", .{ len, if (labels) "true" else "false" });
    o.latin1(text[0..len]);
    o.raw("}");
}

fn toolJournal(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{});
    var ji: c.swz_journal_info_t = undefined;
    c.swz_journal_info(st.doc, &ji);
    const o = &cx.out;
    o.raw("{\"steps\":[");
    var i: u32 = 0;
    while (i < ji.steps) : (i += 1) {
        var si: c.swz_step_info_t = undefined;
        if (c.swz_step_at(st.doc, i, &si) != 0) return cx.core();
        if (i != 0) o.raw(",");
        o.print("{{\"step\":{d},\"by\":\"{s}\",\"author\":", .{ i, if (si.author_kind == c.SWZ_PARTNER) "partner" else "person" });
        o.str(si.author[0..si.author_len]);
        o.raw(",\"label\":");
        o.str(si.label[0..si.label_len]);
        const state: []const u8 = if (si.applied != 0) "applied" else if (ji.held != 0 and i == ji.applied) "a suggestion waiting for the person" else "undone";
        o.print(",\"changes\":{d},\"state\":\"{s}\"}}", .{ si.changes, state });
    }
    o.raw("],");
    writeJournalState(o);
    o.raw("}");
}

// ---- changes -------------------------------------------------------------------------------------------------------------------

fn zt(cx: *Ctx, s: []const u8) Refusal![:0]u8 {
    return cx.a.dupeZ(u8, s) catch cx.fail("out of memory", .{});
}

/// Open a step under the partner's name. The label says what the step does; the partner may add why.
fn begin(cx: *Ctx, g: Args, comptime what: []const u8, args: anytype) Refusal!u32 {
    const mode = try applyMode(cx);
    const why = try g.textOr("why", "");
    var lb: [400]u8 = undefined;
    const base = std.fmt.bufPrint(&lb, what, args) catch return cx.fail("the step's label is too long", .{});
    const label = if (why.len != 0) (std.fmt.allocPrint(cx.a, "{s}: {s}", .{ base, why }) catch return cx.fail("out of memory", .{})) else base;
    if (label.len > 300) return cx.fail("\"why\" is too long: a step's label holds 300 bytes at most", .{});
    if (std.mem.indexOfAny(u8, label, "\n\r") != null) return cx.fail("\"why\" must be one line", .{});
    if (c.swz_begin(st.doc, c.SWZ_PARTNER, (try zt(cx, cx.partner)).ptr, (try zt(cx, label)).ptr) != 0) return cx.core();
    return mode;
}

fn cancelStep() void {
    _ = c.swz_cancel(st.doc);
}

/// Close the step and say what became of it under the person's way of working.
fn finish(cx: *Ctx, mode: u32, extra: []const u8) Refusal!void {
    var result: u32 = 0;
    if (c.swz_commit(st.doc, &result) != 0) return cx.core();
    const o = &cx.out;
    o.raw("{\"partner_mode\":");
    o.str(mode_names[mode]);
    o.raw(",\"author\":");
    o.str(cx.partner);
    switch (result) {
        c.SWZ_COMMIT_NOTHING => o.raw(",\"outcome\":\"nothing changed\",\"said\":\"The values were already these; no step was recorded.\""),
        c.SWZ_COMMIT_APPLIED => o.raw(",\"outcome\":\"applied\",\"said\":\"The step is applied and shown under your name; the person can undo it like any other step.\""),
        else => {
            if (mode == c.SWZ_MODE_ASK_EACH_TIME) {
                switch (st.ask()) {
                    .took => o.raw(",\"outcome\":\"taken\",\"said\":\"The person was asked and took the step; it is applied under your name.\""),
                    .dropped => o.raw(",\"outcome\":\"dropped\",\"said\":\"The person was asked and dropped the step; the project is unchanged.\""),
                    .nobody => o.raw(",\"outcome\":\"waiting\",\"said\":\"The person is asked about each step, and no editor of the person's is connected to ask: the step is kept as a suggestion and the project is unchanged. No further change is taken until the person has answered.\""),
                    .no_answer => o.raw(",\"outcome\":\"waiting\",\"said\":\"The person was asked and has not answered yet: the step is kept as a suggestion and the project is unchanged. No further change is taken until the person has answered.\""),
                }
            } else {
                st.suggestion_waits();
                o.raw(",\"outcome\":\"held\",\"said\":\"The step is kept as a suggestion: the project is unchanged until the person takes it. No further change is taken until the person has taken or dropped it.\"");
            }
        },
    }
    o.raw(",");
    writeJournalState(o);
    o.raw(extra);
    o.raw("}");
}

fn toolSetParameters(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{ "id", "values", "why" });
    const op = try opById(cx, try g.int("id", 0, 0xffffffff));
    const values = switch (g.get("values") orelse return cx.fail("set_parameters needs the argument \"values\": an object of parameter names and their new values", .{})) {
        .object => |o| o,
        else => return cx.fail("\"values\" must be an object of parameter names and their new values", .{}),
    };
    if (values.count() == 0) return cx.fail("\"values\" is empty: name at least one parameter", .{});
    const ci_index = classIndex(op.op_class) orelse return cx.fail("operator {d} is of a class (id {d}) the table does not have, so its parameters have no names", .{ op.id, op.op_class });
    var ci: c.swz_class_info_t = undefined;
    _ = c.swz_class_at(ci_index, &ci);
    const lines = linesOf(cx.a, ci_index) orelse return cx.fail("out of memory", .{});
    const words = cx.a.dupe(u32, if (op.word_count != 0) op.words[0..op.word_count] else &[_]u32{}) catch return cx.fail("out of memory", .{});
    // every value is checked before anything is changed
    var names: Out = .{ .a = cx.a };
    var it = values.iterator();
    var n_set: usize = 0;
    while (it.next()) |e| {
        const key = e.key_ptr.*;
        const line = for (lines) |l| {
            if (std.mem.eql(u8, l.key, key)) break l;
        } else return cx.fail("{s} has no parameter named \"{s}\"; describe_class gives the names", .{ std.mem.sliceTo(ci.name, 0), key });
        const off: usize = @intCast(line.p.offset);
        if (off + line.zones > words.len) return cx.fail("this operator holds {d} parameter words (it was saved by an older werkkzeug3); \"{s}\" stands for words {d} to {d}, which it does not have", .{ words.len, key, off, off + line.zones - 1 });
        if (line.zones == 1) {
            const kind = wordKind(&ci, off, words.len, line.p.kind);
            words[off] = try parseWord(cx, key, kind, e.value_ptr.*);
            try inRange(cx, key, kind, &line, words[off]);
        } else {
            const arr = switch (e.value_ptr.*) {
                .array => |x| x,
                else => return cx.fail("\"{s}\" stands for {d} words: give a list of {d} values", .{ key, line.zones, line.zones }),
            };
            if (arr.items.len != line.zones) return cx.fail("\"{s}\" stands for {d} words; the list has {d} values", .{ key, line.zones, arr.items.len });
            for (arr.items, 0..) |v, z| {
                const kind = wordKind(&ci, off + z, words.len, line.p.kind);
                words[off + z] = try parseWord(cx, key, kind, v);
                try inRange(cx, key, kind, &line, words[off + z]);
            }
        }
        if (n_set != 0) names.raw(", ");
        if (names.b.items.len < 160) names.raw(key) else if (!std.mem.endsWith(u8, names.b.items, "...")) names.raw("...");
        n_set += 1;
    }
    const mode = try begin(cx, g, "set {s} of {s} {d}", .{ names.b.items, std.mem.sliceTo(ci.name, 0), op.id });
    if (c.swz_set_words(st.doc, op.id, 0, words.ptr, @intCast(words.len)) != 0) {
        const e = cx.core();
        cancelStep();
        return e;
    }
    try finish(cx, mode, "");
}

fn simpleChange(cx: *Ctx, g: Args, mode: u32, rc: c_int) Refusal!void {
    _ = g;
    if (rc != 0) {
        const e = cx.core();
        cancelStep();
        return e;
    }
    try finish(cx, mode, "");
}

fn toolRenameOperator(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{ "id", "name", "why" });
    const op = try opById(cx, try g.int("id", 0, 0xffffffff));
    const name = try toLatin1(cx, "\"name\"", try g.text("name"));
    const mode = try begin(cx, g, "name operator {d}", .{op.id});
    try simpleChange(cx, g, mode, c.swz_set_name(st.doc, op.id, name.ptr, @intCast(name.len)));
}

fn toolSetLink(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{ "id", "index", "name", "why" });
    const op = try opById(cx, try g.int("id", 0, 0xffffffff));
    const k = try g.int("index", 0, 255);
    const name = try toLatin1(cx, "\"name\"", try g.text("name"));
    const mode = try begin(cx, g, "set link {d} of operator {d}", .{ k, op.id });
    try simpleChange(cx, g, mode, c.swz_set_link(st.doc, op.id, @intCast(k), name.ptr, @intCast(name.len)));
}

fn toolSetString(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{ "id", "index", "text", "why" });
    const op = try opById(cx, try g.int("id", 0, 0xffffffff));
    const k = try g.int("index", 0, 255);
    const text = try toLatin1(cx, "\"text\"", try g.text("text"));
    const mode = try begin(cx, g, "set string {d} of operator {d}", .{ k, op.id });
    try simpleChange(cx, g, mode, c.swz_set_string(st.doc, op.id, @intCast(k), text.ptr, @intCast(text.len)));
}

fn toolPlaceOperator(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{ "id", "x", "y", "width", "why" });
    const op = try opById(cx, try g.int("id", 0, 0xffffffff));
    const x = try g.intOr("x", -32768, 32767, op.x);
    const y = try g.intOr("y", -32768, 32767, op.y);
    const w = try g.intOr("width", 1, 32767, op.width);
    const mode = try begin(cx, g, "place operator {d} at {d}, {d}, width {d}", .{ op.id, x, y, w });
    try simpleChange(cx, g, mode, c.swz_place(st.doc, op.id, @intCast(x), @intCast(y), @intCast(w)));
}

fn toolSetBypass(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{ "id", "on", "why" });
    const op = try opById(cx, try g.int("id", 0, 0xffffffff));
    const on = try g.flag("on");
    const mode = try begin(cx, g, "{s} operator {d}", .{ if (on) "bypass" else "stop bypassing", op.id });
    try simpleChange(cx, g, mode, c.swz_set_bypass(st.doc, op.id, @intFromBool(on)));
}

fn toolSetHidden(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{ "id", "on", "why" });
    const op = try opById(cx, try g.int("id", 0, 0xffffffff));
    const on = try g.flag("on");
    const mode = try begin(cx, g, "{s} operator {d}", .{ if (on) "hide" else "show", op.id });
    try simpleChange(cx, g, mode, c.swz_set_hide(st.doc, op.id, @intFromBool(on)));
}

fn toolAddOperator(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{ "class", "page", "x", "y", "width", "name", "why" });
    const class_name = try g.text("class");
    const ci_index = classByName(class_name) orelse return cx.fail("the table has no class named \"{s}\"; list_classes gives the names", .{class_name});
    var ci: c.swz_class_info_t = undefined;
    _ = c.swz_class_at(ci_index, &ci);
    var di: c.swz_doc_info_t = undefined;
    c.swz_doc_info(st.doc, &di);
    if (di.pages == 0) return cx.fail("the project has no pages; add_page first", .{});
    const page = try g.int("page", 0, @as(i64, di.pages) - 1);
    const x = try g.int("x", -32768, 32767);
    const y = try g.int("y", -32768, 32767);
    const w = try g.intOr("width", 1, 32767, 3);
    const name = try toLatin1(cx, "\"name\"", try g.textOr("name", ""));
    const mode = try begin(cx, g, "add {s} on page {d} at {d}, {d}", .{ class_name, page, x, y });
    var id: u32 = 0;
    if (c.swz_add_op(st.doc, ci.id, @intCast(page), @intCast(x), @intCast(y), @intCast(w), name.ptr, @intCast(name.len), &id) != 0) {
        const e = cx.core();
        cancelStep();
        return e;
    }
    var extra: [64]u8 = undefined;
    try finish(cx, mode, std.fmt.bufPrint(&extra, ",\"new_operator_id\":{d}", .{id}) catch "");
}

fn toolRemoveOperator(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{ "id", "why" });
    const op = try opById(cx, try g.int("id", 0, 0xffffffff));
    const mode = try begin(cx, g, "remove operator {d}", .{op.id});
    try simpleChange(cx, g, mode, c.swz_remove_op(st.doc, op.id));
}

// ---- fonts and glyphs ------------------------------------------------------------------------------------------

fn textOf(t: c.swz_text_t) []const u8 {
    return if (t.len == 0) "" else t.text[0..t.len];
}

fn fontByKey(cx: *Ctx, key: []const u8) Refusal!u32 {
    const at = c.swz_font_find(key.ptr, @intCast(key.len));
    if (at < 0) {
        var el: u32 = 0;
        const e = c.swz_fonts_error(&el);
        if (el != 0) return cx.fail("{s}", .{e[0..el]});
        return cx.fail("the font \"{s}\" is not on this machine; list_fonts names the fonts that are", .{key[0..@min(key.len, 120)]});
    }
    return @intCast(at);
}

fn toolListFonts(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{ "drawings_only", "contains", "offset", "limit" });
    const drawings_only = try g.flagOr("drawings_only", false);
    const contains = try g.textOr("contains", "");
    const offset = try g.intOr("offset", 0, 1 << 30, 0);
    const limit = try g.intOr("limit", 1, 500, 100);
    const n = c.swz_font_count();
    if (n == 0) {
        var el: u32 = 0;
        const e = c.swz_fonts_error(&el);
        return cx.fail("{s}; the person's editor makes the font index, or \"wz fontindex\" does", .{e[0..el]});
    }
    const o = &cx.out;
    o.raw("{\"fonts\":[");
    var seen: i64 = 0;
    var written: i64 = 0;
    // the fonts of drawings first, then the others, each in the index's order
    for ([_]u32{ 1, 0 }) |want| {
        if (want == 0 and drawings_only) break;
        var i: u32 = 0;
        while (i < n) : (i += 1) {
            var f: c.swz_font_t = undefined;
            if (c.swz_font(i, &f) != 0) return cx.core();
            if (f.is_drawing != want or f.same_as != 0xffffffff) continue;
            const key = textOf(f.key);
            if (contains.len != 0 and std.ascii.indexOfIgnoreCase(key, contains) == null) continue;
            if (seen >= offset and written < limit) {
                if (written != 0) o.raw(",");
                o.raw("{\"font\":");
                o.str(key);
                o.raw(",\"version\":");
                o.str(textOf(f.version));
                o.raw(",\"licence_class\":");
                o.str(textOf(f.licence_class));
                o.raw(",\"designer\":");
                o.str(textOf(f.designer));
                o.raw(",\"copyright\":");
                o.str(textOf(f.copyright)[0..@min(textOf(f.copyright).len, 200)]);
                o.print(",\"characters\":{d},\"drawings\":{d},\"font_of_drawings\":{s},\"colour\":", .{ f.chars, f.drawings, if (f.is_drawing != 0) "true" else "false" });
                o.str(textOf(f.colour));
                o.raw("}");
                written += 1;
            }
            seen += 1;
        }
    }
    o.print("],\"matching\":{d},\"offset\":{d},\"returned\":{d}", .{ seen, offset, written });
    if (offset + written < seen) o.print(",\"next_offset\":{d}", .{offset + written});
    o.raw(",\"note\":\"The fonts of this machine, fonts of drawings (ornaments, dingbats, icons, patterns) first. The licence class is what the font itself states (OpenType name IDs 13 and 14); nothing is fetched.\"}");
}

fn toolListGlyphs(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{ "font", "drawings_only", "contains", "offset", "limit" });
    const fi = try fontByKey(cx, try g.text("font"));
    const drawings_only = try g.flagOr("drawings_only", false);
    const contains = try g.textOr("contains", "");
    const offset = try g.intOr("offset", 0, 1 << 30, 0);
    const limit = try g.intOr("limit", 1, 1000, 200);
    const buf = cx.a.alloc(u32, 70000) catch return cx.fail("out of memory", .{});
    const total = c.swz_font_chars(fi, 0, buf.ptr, @intCast(buf.len));
    if (total < 0) return cx.core();
    const o = &cx.out;
    o.raw("{\"glyphs\":[");
    var seen: i64 = 0;
    var written: i64 = 0;
    for (buf[0..@intCast(@min(total, @as(i64, @intCast(buf.len))))]) |cp| {
        const drawing = c.swz_char_is_drawing(cp) != 0;
        if (drawings_only and !drawing) continue;
        var nb: [128]u8 = undefined;
        const name = nb[0..c.swz_glyph_name(fi, cp, &nb, nb.len)];
        if (contains.len != 0 and std.ascii.indexOfIgnoreCase(name, contains) == null) continue;
        if (seen >= offset and written < limit) {
            if (written != 0) o.raw(",");
            o.print("{{\"character\":\"U+{X:0>4}\",\"name\":", .{cp});
            o.str(name);
            o.print(",\"drawing\":{s}}}", .{if (drawing) "true" else "false"});
            written += 1;
        }
        seen += 1;
    }
    o.print("],\"characters_in_font\":{d},\"matching\":{d},\"offset\":{d},\"returned\":{d}", .{ total, seen, offset, written });
    if (offset + written < seen) o.print(",\"next_offset\":{d}", .{offset + written});
    o.raw("}");
}

/// "U+2744", a number, or the character itself.
fn characterOf(cx: *Ctx, t: []const u8) Refusal!u32 {
    if (t.len > 2 and (t[0] == 'U' or t[0] == 'u') and t[1] == '+') {
        if (std.fmt.parseInt(u32, t[2..], 16)) |v| return v else |_| {}
    } else if (t.len != 0) {
        if (std.unicode.utf8ByteSequenceLength(t[0])) |len| {
            if (len == t.len) {
                if (std.unicode.utf8Decode(t)) |v| return v else |_| {}
            }
        } else |_| {}
    }
    return cx.fail("\"character\" is U+ and the character's number in hexadecimal (U+2744), or the one character itself", .{});
}

fn toolPlaceGlyph(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{ "font", "character", "name", "fill", "form", "why" });
    const key = try g.text("font");
    const fi = try fontByKey(cx, key);
    const cp = try characterOf(cx, try g.text("character"));
    const name_utf8 = try g.text("name");
    const name = try toLatin1(cx, "\"name\"", name_utf8);
    const fill = try numberOr(g, "fill", 0.75);
    const form_name = try g.textOr("form", "outline");
    const form: u32 = if (std.mem.eql(u8, form_name, "outline")) 1 else if (std.mem.eql(u8, form_name, "richest")) 0 else return cx.fail("\"form\" is \"outline\" (a shape, white on black: a seed) or \"richest\" (the richest form the font holds, its colours)", .{});
    var script: [*c]u8 = null;
    var len: usize = 0;
    var bytes: u32 = 0;
    if (c.swz_seed_script(fi, cp, fill, form, 512, &script, &len, &bytes) != 0) return cx.core();
    defer c.swz_free(script);
    var nb: [128]u8 = undefined;
    const glyph_name = nb[0..c.swz_glyph_name(fi, cp, &nb, nb.len)];
    const mode = try begin(cx, g, "place the glyph U+{X:0>4} of {s} as the seed \"{s}\"", .{ cp, key[0..@min(key.len, 100)], name_utf8[0..@min(name_utf8.len, 100)] });
    var page: u32 = 0;
    var root: u32 = 0;
    if (c.swz_add_page(st.doc, name.ptr, @intCast(name.len), &page) != 0 or
        c.swz_place_procedure(st.doc, page, name.ptr, @intCast(name.len), script, len, 0, &root) != 0)
    {
        const e = cx.core();
        cancelStep();
        return e;
    }
    var f: c.swz_font_t = undefined;
    _ = c.swz_font(fi, &f);
    const extra = std.fmt.allocPrint(cx.a, ",\"procedure\":{d},\"page\":{d},\"character\":\"U+{X:0>4}\",\"glyph_name\":\"{s}\",\"text_bytes\":{d},\"licence_class\":\"{s}\",\"note\":\"The seed is a named procedure: a black Flat and under it a Text (version 2) of the one glyph, centred. Any procedure takes it through a Load of its name. text_bytes is what the Text costs: its twelve words and its strings.\"", .{ root, page, cp, glyph_name, bytes, textOf(f.licence_class) }) catch return cx.fail("out of memory", .{});
    try finish(cx, mode, extra);
}

fn toolAddPage(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{ "name", "why" });
    const name_utf8 = try g.text("name");
    const name = try toLatin1(cx, "\"name\"", name_utf8);
    const mode = try begin(cx, g, "add the page \"{s}\"", .{name_utf8[0..@min(name_utf8.len, 100)]});
    var index: u32 = 0;
    if (c.swz_add_page(st.doc, name.ptr, @intCast(name.len), &index) != 0) {
        const e = cx.core();
        cancelStep();
        return e;
    }
    var extra: [64]u8 = undefined;
    try finish(cx, mode, std.fmt.bufPrint(&extra, ",\"new_page\":{d}", .{index}) catch "");
}

fn toolRenamePage(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{ "page", "name", "why" });
    const page = try g.int("page", 0, 0x7fffffff);
    const name = try toLatin1(cx, "\"name\"", try g.text("name"));
    const mode = try begin(cx, g, "name page {d}", .{page});
    try simpleChange(cx, g, mode, c.swz_rename_page(st.doc, @intCast(page), name.ptr, @intCast(name.len)));
}

fn toolRemovePage(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{ "page", "why" });
    const page = try g.int("page", 0, 0x7fffffff);
    const mode = try begin(cx, g, "remove page {d}", .{page});
    try simpleChange(cx, g, mode, c.swz_remove_page(st.doc, @intCast(page)));
}

/// A partner takes back its own last step, and only where its steps are applied directly. Everything else in
/// the journal is the person's to undo.
fn toolUndo(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{});
    const mode = try applyMode(cx);
    var ji: c.swz_journal_info_t = undefined;
    c.swz_journal_info(st.doc, &ji);
    if (ji.held != 0) return cx.fail("a suggestion of a partner waits for the person's answer; only the person takes or drops it", .{});
    if (mode != c.SWZ_MODE_APPLY_AND_SHOW) return cx.fail("the person chose \"{s}\": every step in the journal is one the person took, so only the person undoes", .{mode_names[mode]});
    if (ji.applied == 0) return cx.fail("there is nothing to undo", .{});
    var si: c.swz_step_info_t = undefined;
    if (c.swz_step_at(st.doc, ji.applied - 1, &si) != 0) return cx.core();
    if (si.author_kind != c.SWZ_PARTNER) return cx.fail("the last step (\"{s}\") is {s}'s, a person's; a partner undoes only a partner's step", .{ si.label[0..@min(si.label_len, 200)], si.author[0..@min(si.author_len, 100)] });
    var label: Out = .{ .a = cx.a };
    label.str(si.label[0..si.label_len]);
    var author: Out = .{ .a = cx.a };
    author.str(si.author[0..si.author_len]);
    if (c.swz_undo(st.doc) != 0) return cx.core();
    const o = &cx.out;
    o.raw("{\"outcome\":\"undone\",\"step_label\":");
    o.raw(label.b.items);
    o.raw(",\"step_author\":");
    o.raw(author.b.items);
    o.raw(",\"said\":\"The step was taken back; the person can do it again.\",");
    writeJournalState(o);
    o.raw("}");
}

// ---- the tools' table ------------------------------------------------------------------------------------------------------------

pub const Tool = struct {
    name: []const u8,
    title: []const u8,
    description: []const u8,
    /// The properties of the input schema as JSON text, and which are required. "@classes" stands for the list
    /// of class names, written from the operator table when the list is asked for.
    properties: []const u8,
    required: []const u8 = "",
    changes: bool = false,
    call: *const fn (*Ctx, Args) Refusal!void,
};

const why_prop = ",\"why\":{\"type\":\"string\",\"description\":\"One line for the journal: why this change.\"}";
const id_prop = "\"id\":{\"type\":\"integer\",\"minimum\":0,\"description\":\"The operator's id, from list_operators or list_textures.\"}";
const texture_prop = "\"texture\":{\"type\":[\"string\",\"integer\"],\"description\":\"A named texture: its name, or its id.\"}";
const paging_props = "\"offset\":{\"type\":\"integer\",\"minimum\":0},\"limit\":{\"type\":\"integer\",\"minimum\":1,\"maximum\":1000}";

pub const tools = [_]Tool{
    .{ .name = "project_info", .title = "The open project", .description = "What the open werkkzeug3 project holds, the SHA-256 of the file as it would be written now, the journal's state, and how the person chose that partners work.", .properties = "", .call = toolProjectInfo },
    .{ .name = "list_pages", .title = "Pages", .description = "The project's pages with their names and how many operators each holds.", .properties = "", .call = toolListPages },
    .{ .name = "list_operators", .title = "Operators of a page", .description = "The operators on one page: id, class, name and place on the page's grid. An operator takes as inputs the operators in the row right above it that overlap it sideways.", .properties = "\"page\":{\"type\":\"integer\",\"minimum\":0}," ++ paging_props, .required = "\"page\"", .call = toolListOperators },
    .{ .name = "read_operator", .title = "One operator", .description = "One operator in full: its class, its inputs, and every parameter under the name werkkzeug3's own panel gives it.", .properties = id_prop, .required = "\"id\"", .call = toolReadOperator },
    .{ .name = "list_textures", .title = "Named textures", .description = "The named textures the editor's rules draw, with the number of operators behind each.", .properties = "\"contains\":{\"type\":\"string\",\"description\":\"Only names that hold this text.\"}," ++ paging_props, .call = toolListTextures },
    .{ .name = "list_classes", .title = "Operator classes", .description = "Every operator class of Farbrausch's table: its name, what it makes, how many inputs it takes and whether this build draws it.", .properties = "\"only_textures\":{\"type\":\"boolean\"}", .call = toolListClasses },
    .{ .name = "describe_class", .title = "One operator class", .description = "The parameters of one operator class as the table has them (name, kind, words, default, range, choices), and the JSON Schema of what set_parameters takes for an operator of this class.", .properties = "\"class\":{\"type\":\"string\",\"enum\":@classes}", .required = "\"class\"", .call = toolDescribeClass },
    .{ .name = "draw_texture", .title = "Draw a texture", .description = "Draw one named texture with Farbrausch's operators, inside the server's memory and time limits. Returns the picture as a PNG and its SHA-256, or with picture \"none\" only the checksum, to compare before and after a change.", .properties = texture_prop ++ ",\"picture\":{\"type\":\"string\",\"enum\":[\"png\",\"none\"]},\"text_hands_on\":{\"type\":\"boolean\",\"description\":\"A Text operator is not drawn yet. false (the default): a texture that has one is refused by name. true: Text hands its input on unchanged, and the answer says how many did.\"}", .required = "\"texture\"", .call = toolDrawTexture },
    .{ .name = "export_texture", .title = "Export a texture's operators", .description = "One texture's operators in the edition's portable forms: typed text, one operator per line, or the packed graph (STG2) as base64. Nothing is written to disk.", .properties = texture_prop ++ ",\"form\":{\"type\":\"string\",\"enum\":[\"typed-text\",\"packed\"]}", .required = "\"texture\"", .call = toolExportTexture },
    .{ .name = "export_project_text", .title = "Export the project as text", .description = "The whole project in the core's text form, which reads back to the same bytes. Nothing is written to disk; only the person saves.", .properties = "\"labels\":{\"type\":\"boolean\",\"description\":\"Each parameter as Label=value (the default) or as bare values.\"},\"max_bytes\":{\"type\":\"integer\",\"minimum\":1,\"maximum\":67108864,\"description\":\"Refuse when the text is longer (default 1048576).\"}", .call = toolExportProjectText },
    .{ .name = "journal", .title = "The journal", .description = "Every step of the journal: who made it (a person or a partner, by name), its label, and whether it is applied, undone or a suggestion waiting for the person.", .properties = "", .call = toolJournal },
    .{ .name = "set_parameters", .title = "Change parameters", .description = "Change parameters of one operator, by the names describe_class and read_operator give. One step in the journal under your name, taken the way the person chose.", .properties = id_prop ++ ",\"values\":{\"type\":\"object\",\"minProperties\":1,\"description\":\"Parameter names and their new values; describe_class gives the schema for the operator's class.\"}" ++ why_prop, .required = "\"id\",\"values\"", .changes = true, .call = toolSetParameters },
    .{ .name = "rename_operator", .title = "Name an operator", .description = "Give an operator a name, or with an empty name take it away. One journalled step.", .properties = id_prop ++ ",\"name\":{\"type\":\"string\"}" ++ why_prop, .required = "\"id\",\"name\"", .changes = true, .call = toolRenameOperator },
    .{ .name = "set_link", .title = "Set a link", .description = "Set one of an operator's links (the name of another operator) by its index. One journalled step.", .properties = id_prop ++ ",\"index\":{\"type\":\"integer\",\"minimum\":0},\"name\":{\"type\":\"string\"}" ++ why_prop, .required = "\"id\",\"index\",\"name\"", .changes = true, .call = toolSetLink },
    .{ .name = "set_string", .title = "Set a string", .description = "Set one of an operator's strings by its index. One journalled step.", .properties = id_prop ++ ",\"index\":{\"type\":\"integer\",\"minimum\":0},\"text\":{\"type\":\"string\"}" ++ why_prop, .required = "\"id\",\"index\",\"text\"", .changes = true, .call = toolSetString },
    .{ .name = "place_operator", .title = "Move an operator", .description = "Move or widen an operator on its page's grid; which operators feed which follows from the places. One journalled step.", .properties = id_prop ++ ",\"x\":{\"type\":\"integer\"},\"y\":{\"type\":\"integer\"},\"width\":{\"type\":\"integer\",\"minimum\":1}" ++ why_prop, .required = "\"id\"", .changes = true, .call = toolPlaceOperator },
    .{ .name = "set_bypass", .title = "Bypass an operator", .description = "Switch an operator's bypass on or off: a bypassed operator stands for its first input. One journalled step.", .properties = id_prop ++ ",\"on\":{\"type\":\"boolean\"}" ++ why_prop, .required = "\"id\",\"on\"", .changes = true, .call = toolSetBypass },
    .{ .name = "set_hidden", .title = "Hide an operator", .description = "Switch an operator's hide mark on or off. One journalled step.", .properties = id_prop ++ ",\"on\":{\"type\":\"boolean\"}" ++ why_prop, .required = "\"id\",\"on\"", .changes = true, .call = toolSetHidden },
    .{ .name = "add_operator", .title = "Add an operator", .description = "Put a new operator of a class of the table on a page, with the parameters werkkzeug3's own panel gives a new operator of that class. One journalled step.", .properties = "\"class\":{\"type\":\"string\",\"enum\":@classes},\"page\":{\"type\":\"integer\",\"minimum\":0},\"x\":{\"type\":\"integer\"},\"y\":{\"type\":\"integer\"},\"width\":{\"type\":\"integer\",\"minimum\":1},\"name\":{\"type\":\"string\"}" ++ why_prop, .required = "\"class\",\"page\",\"x\",\"y\"", .changes = true, .call = toolAddOperator },
    .{ .name = "remove_operator", .title = "Remove an operator", .description = "Take an operator out of the project. One journalled step; undo brings it back.", .properties = id_prop ++ why_prop, .required = "\"id\"", .changes = true, .call = toolRemoveOperator },
    .{ .name = "add_page", .title = "Add a page", .description = "Add an empty page. One journalled step.", .properties = "\"name\":{\"type\":\"string\"}" ++ why_prop, .required = "\"name\"", .changes = true, .call = toolAddPage },
    .{ .name = "rename_page", .title = "Name a page", .description = "Give a page another name. One journalled step.", .properties = "\"page\":{\"type\":\"integer\",\"minimum\":0},\"name\":{\"type\":\"string\"}" ++ why_prop, .required = "\"page\",\"name\"", .changes = true, .call = toolRenamePage },
    .{ .name = "remove_page", .title = "Remove a page", .description = "Take a page out of the project. One journalled step; undo brings it back.", .properties = "\"page\":{\"type\":\"integer\",\"minimum\":0}" ++ why_prop, .required = "\"page\"", .changes = true, .call = toolRemovePage },
    .{ .name = "read_stereo", .title = "What makes the project stereo", .description = "The project's stereo values: not stereo, one picture with its relief, two procedures (one for each eye), or a stereo photograph as the source of two procedures.", .properties = "", .call = toolReadStereo },
    .{ .name = "draw_stereo", .title = "Draw the two eyes", .description = "Draw the project's stereo picture: both eyes side by side, the left eye first, each at the picture's own size. Returns a PNG with the stereo mark sTER and the checksum of the two eyes, or with picture \"none\" only the checksum.", .properties = "\"eye_width\":{\"type\":\"integer\",\"minimum\":0,\"maximum\":16384,\"description\":\"The width, in the picture's own pixels, of the eye the picture is shown in; a relief's pixels are for an eye 1920 wide and scale with it. 0, the default: the picture's own width.\"},\"picture\":{\"type\":\"string\",\"enum\":[\"png\",\"none\"]},\"text_hands_on\":{\"type\":\"boolean\"}", .call = toolDrawStereo },
    .{ .name = "fit_picture", .title = "Fit a procedure to a picture", .description = "Start the fitter on a picture the person chose: it reads the picture's pixels and lays the procedure it found on a new page, as operators the person and you can then change. You name no file and write no procedure. \"chosen\" is the picture the person chose in the editor's Fit panel; \"photograph\" is the project's stereo photograph, fitted once for each eye, the two results named as the project's left and right procedures. \"procedures\" gives the picture four, eight, sixteen or thirty-two procedures, each fitted to its own tile and laid together; \"under\" lays the result over another one of the same picture. It runs in the person's editor and takes a minute or more; the person sees it and can stop it. One journalled step, taken the way the person chose.", .properties = "\"picture\":{\"type\":\"string\",\"enum\":[\"chosen\",\"photograph\"]},\"name\":{\"type\":\"string\",\"maxLength\":16,\"description\":\"The procedure's name on its page; left out, the editor names it after the picture.\"},\"procedures\":{\"type\":\"string\",\"enum\":[\"1\",\"4\",\"4x2\",\"2x4\",\"16\",\"8x4\",\"4x8\",\"32\"],\"description\":\"How many procedures the picture gets: one for the whole picture (the default), or one for each of 4, 8 (four across and two down, or two across and four down) or 16 tiles.\"},\"under\":{\"type\":\"string\",\"enum\":[\"none\",\"1\",\"4\",\"4x2\",\"2x4\",\"16\",\"8x4\",\"4x8\",\"32\"],\"description\":\"Another result of the same picture laid underneath (a Stack); none by default.\"},\"laid_by\":{\"type\":\"string\",\"enum\":[\"alpha\",\"height\",\"dark\",\"light\"]},\"amount\":{\"type\":\"number\",\"minimum\":0,\"maximum\":1},\"seam\":{\"type\":\"string\",\"enum\":[\"cut\",\"mix\",\"keep\",\"smooth\"],\"description\":\"How the tiles meet; smooth by default.\"},\"tile_tone\":{\"type\":\"string\",\"enum\":[\"own\",\"join\"],\"description\":\"The tone between tiles: own (each tile's procedure draws its whole tone; by default) or join (each tile's procedure leaves the tone at the tile's size and above to the join, which lays it as one field across the borders: even plaster or rusted metal, not bark's furrows).\"},\"join_tone\":{\"type\":\"string\",\"enum\":[\"tiles\",\"photograph\"],\"description\":\"The tone the join lays: photograph (the photograph's own tile means; by default) or tiles (the means the tiles' procedures draw, the fit as it was).\"},\"bands\":{\"type\":\"string\",\"enum\":[\"all\",\"7\"]},\"thin_joints\":{\"type\":\"string\",\"enum\":[\"bounded\",\"as_read\"]},\"ask_for\":{\"type\":\"array\",\"items\":{\"type\":\"string\",\"enum\":[\"bevel\",\"shadow\",\"hue\",\"darkjoint\",\"finegrain\",\"second\",\"hollow\",\"framed\"]},\"description\":\"Layers the eye asks the fitter for where its readings alone would leave them out.\"},\"glyph_seeds\":{\"type\":\"string\",\"enum\":[\"none\",\"fitter\"],\"description\":\"none (the default): no glyph is looked for. fitter: the fitter places glyph seeds by itself; for the picture or each of its tiles it lays the ink over the glyphs of the machine's fonts and keeps a procedure with a glyph as its seed only where that draws closer to the tile's own pixels. The glyph is chosen from the pixels, never from a name or a description. The first such fit on a machine reads every font's glyphs once, which takes minutes.\"}" ++ why_prop, .changes = true, .call = toolFitPicture },
    .{ .name = "draw_material", .title = "Draw the texture on an object", .description = "The material view: one named texture on a lit sphere, plane or cube with its relief, a real 3D scene drawn with two cameras side by side with parallel axes, both looking through one window that stands at the object's centre. Returns the two eyes side by side, the left eye first, as a PNG with the stereo mark sTER, with the parallax of the object's nearest point and of the wall behind it and the scene's own numbers; with one_camera the two halves are the same picture.", .properties = "\"texture\":{\"description\":\"A texture's name, or its id.\"},\"shape\":{\"type\":\"string\",\"enum\":[\"sphere\",\"plane\",\"cube\"]},\"eye_width\":{\"type\":\"integer\",\"minimum\":16,\"maximum\":4096},\"eye_height\":{\"type\":\"integer\",\"minimum\":16,\"maximum\":4096},\"yaw\":{\"type\":\"number\",\"description\":\"How the object is turned about its upright axis, in turns.\"},\"pitch\":{\"type\":\"number\"},\"relief\":{\"type\":\"number\",\"minimum\":0,\"maximum\":0.5,\"description\":\"The deepest point of the relief below the surface, in parts of the object's radius.\"},\"relief_from\":{\"type\":\"string\",\"enum\":[\"rule\",\"brightness\",\"alpha\"],\"description\":\"Where the relief is read when the project names none for this texture: by the rule (a modern operator holds its height in its alpha, any other picture's height is its brightness), or one of the two.\"},\"repeats\":{\"type\":\"integer\",\"minimum\":1,\"maximum\":16},\"one_camera\":{\"type\":\"boolean\"},\"quality\":{\"type\":\"integer\",\"minimum\":1,\"maximum\":2},\"picture\":{\"type\":\"string\",\"enum\":[\"png\",\"none\"]},\"text_hands_on\":{\"type\":\"boolean\"}", .required = "\"texture\"", .call = toolDrawMaterial },
    .{ .name = "set_picture_depth", .title = "Bits of the project's pictures", .description = "Set how many bits each channel of the project's pictures has: 8, as werkkzeug3's textures, or 16. The operators hold fifteen bits a channel while a texture is made; at 16 the drawings and stereo pictures you get keep them (PNG files of 16 bits whose sBIT chunk says 15 are significant). One journalled step.", .properties = "\"bits\":{\"type\":\"integer\",\"enum\":[8,16]}" ++ why_prop, .required = "\"bits\"", .changes = true, .call = toolSetPictureDepth },
    .{ .name = "set_stereo", .title = "Say what makes the project stereo", .description = "Set the project's stereo values; values you leave out stay as they are. kind \"relief\": picture and relief are operator ids, or relief_is_brightness for the picture's own brightness; behind and front are pixels of parallax for an eye 1920 wide; deepest, surface and highest are heights 0 to 255. kinds \"pair\" and \"photograph\": left and right are the operator ids of the two eyes' procedures. kind \"none\": not stereo. One journalled step.", .properties = "\"kind\":{\"type\":\"string\",\"enum\":[\"none\",\"relief\",\"pair\",\"photograph\"]},\"picture\":{\"type\":\"integer\",\"minimum\":1},\"relief\":{\"type\":\"integer\",\"minimum\":1},\"relief_is_brightness\":{\"type\":\"boolean\"},\"left\":{\"type\":\"integer\",\"minimum\":1},\"right\":{\"type\":\"integer\",\"minimum\":1},\"edge\":{\"type\":\"string\",\"enum\":[\"wrap\",\"cut\"]},\"behind\":{\"type\":\"number\",\"minimum\":0},\"front\":{\"type\":\"number\",\"minimum\":0},\"deepest\":{\"type\":\"integer\",\"minimum\":0,\"maximum\":255},\"surface\":{\"type\":\"integer\",\"minimum\":0,\"maximum\":255},\"highest\":{\"type\":\"integer\",\"minimum\":0,\"maximum\":255}" ++ why_prop, .required = "\"kind\"", .changes = true, .call = toolSetStereo },
    .{ .name = "list_fonts", .title = "This machine's fonts", .description = "The fonts the Text operator can draw with on this machine, fonts of drawings (ornaments, dingbats, icons, patterns) first: each font's name as a Text holds it (family/style), its version, the licence class the font itself states, its designer, and how many of its characters are drawings. A glyph is a small exact drawing a procedure calls in a few bytes.", .properties = "\"drawings_only\":{\"type\":\"boolean\",\"description\":\"Only fonts of drawings.\"},\"contains\":{\"type\":\"string\",\"description\":\"Only fonts whose name holds this text.\"}," ++ paging_props, .call = toolListFonts },
    .{ .name = "list_glyphs", .title = "A font's characters", .description = "The characters a font maps, with the name the font gives each glyph (an icon font's \"snowflake\") and whether Unicode counts the character as a drawing.", .properties = "\"font\":{\"type\":\"string\",\"description\":\"The font's name as list_fonts gives it.\"},\"drawings_only\":{\"type\":\"boolean\"},\"contains\":{\"type\":\"string\",\"description\":\"Only glyphs whose name holds this text.\"}," ++ paging_props, .required = "\"font\"", .call = toolListGlyphs },
    .{ .name = "place_glyph", .title = "Place a glyph as a seed", .description = "One step: a new page with a named procedure that draws one glyph centred, white on black (a black Flat and a Text of version 2 under it). A procedure takes the seed through a Load of its name. The answer says what the Text costs in bytes and the font's licence class. The font must be on this machine; nothing is fetched.", .properties = "\"font\":{\"type\":\"string\"},\"character\":{\"type\":\"string\",\"description\":\"U+2744, or the character itself.\"},\"name\":{\"type\":\"string\",\"description\":\"The seed's name, also its page's.\"},\"fill\":{\"type\":\"number\",\"minimum\":0.02,\"maximum\":4,\"description\":\"The ink's longer side in parts of the picture's side (0.75).\"},\"form\":{\"type\":\"string\",\"enum\":[\"outline\",\"richest\"]}" ++ why_prop, .required = "\"font\",\"character\",\"name\"", .changes = true, .call = toolPlaceGlyph },
    .{ .name = "undo", .title = "Take back your last step", .description = "Take back the journal's last step when it is a partner's and the person chose \"apply and show\". In the other ways of working, and for a person's step, only the person undoes.", .properties = "", .changes = true, .call = toolUndo },
};

fn writeClassEnum(o: *Out) void {
    o.raw("[");
    var i: u32 = 0;
    const n = c.swz_class_count();
    while (i < n) : (i += 1) {
        var ci: c.swz_class_info_t = undefined;
        if (c.swz_class_at(i, &ci) != 0) continue;
        if (i != 0) o.raw(",");
        o.str(std.mem.sliceTo(ci.name, 0));
    }
    o.raw("]");
}

pub fn writeToolList(o: *Out) void {
    o.raw("\"tools\":[");
    for (tools, 0..) |t, i| {
        if (i != 0) o.raw(",");
        o.raw("{\"name\":");
        o.str(t.name);
        o.raw(",\"title\":");
        o.str(t.title);
        o.raw(",\"description\":");
        o.str(t.description);
        o.raw(",\"inputSchema\":{\"type\":\"object\",\"additionalProperties\":false");
        if (t.properties.len != 0) {
            o.raw(",\"properties\":{");
            var rest = t.properties;
            while (std.mem.indexOf(u8, rest, "@classes")) |at| {
                o.raw(rest[0..at]);
                writeClassEnum(o);
                rest = rest[at + "@classes".len ..];
            }
            o.raw(rest);
            o.raw("}");
        }
        if (t.required.len != 0) {
            o.raw(",\"required\":[");
            o.raw(t.required);
            o.raw("]");
        }
        // a change is never destructive (the journal undoes it), never reaches outside the project
        o.print("}},\"annotations\":{{\"readOnlyHint\":{s},\"destructiveHint\":false,\"idempotentHint\":{s},\"openWorldHint\":false}}}}", .{ if (t.changes) "false" else "true", if (t.changes) "false" else "true" });
    }
    o.raw("]");
}


// ---- one call ---------------------------------------------------------------------------------------------------------------

/// What a tool call came to. `text` is the answer as JSON text, or with `refused` the reason as a sentence.
pub const Answer = struct {
    refused: bool,
    text: []const u8,
    /// A PNG as base64, when the tool made a picture.
    image_base64: ?[]const u8 = null,
    /// A numbered fitter refusal from the attached editor.
    refusal_catalogue: ?std.json.ObjectMap = null,
    /// Memory ran out while the answer was written.
    failed: bool = false,
};

pub fn toolByName(name: []const u8) ?*const Tool {
    for (&tools) |*t| {
        if (std.mem.eql(u8, t.name, name)) return t;
    }
    return null;
}

/// Run one tool for a partner on the session's document.
pub fn call(a: Alloc, partner: []const u8, tool: *const Tool, args_obj: ?std.json.ObjectMap) Answer {
    var cx: Ctx = .{ .a = a, .out = .{ .a = a } };
    cx.partner = partner;
    tool.call(&cx, .{ .cx = &cx, .obj = args_obj, .tool = tool.name }) catch {
        return .{ .refused = true, .text = a.dupe(u8, cx.said[0..cx.said_len]) catch "out of memory" };
    };
    if (cx.out.failed) return .{ .refused = false, .text = "", .failed = true };
    var answer: Answer = .{ .refused = false, .text = cx.out.b.items };
    if (cx.image) |img| {
        const enc = std.base64.standard.Encoder;
        const b64 = a.alloc(u8, enc.calcSize(img.len)) catch return .{ .refused = false, .text = "", .failed = true };
        _ = enc.encode(b64, img);
        answer.image_base64 = b64;
    }
    return answer;
}
