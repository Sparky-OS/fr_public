//! The one place a refusal is said: every function that cannot do what it is for returns error.Refused
//! and leaves a plain sentence here. Nothing in the core prints, and nothing fails without a sentence.
//!
//! A sentence also travels as a number with its values, so that a front end can say it in the person's
//! language: the number names the sentence's template (the format text as written at the call), the values
//! are what stood in its places. The number is the FNV-1a checksum of the template, the same in every build.
//! Every template the program can say is kept in one section of the program ("swz_msgs"), so the catalogue a
//! translator works from is read out of the built program itself (`wz messages`), never collected by hand.
const std = @import("std");
const builtin = @import("builtin");

pub const Refused = error{Refused};

pub const max_values = 8;

/// One sentence as a front end needs it: which template, and the values in its places.
pub const Rec = struct {
    number: u32 = 0,
    count: u8 = 0,
    /// Where each value ends in `text`.
    ends: [max_values]u16 = [_]u16{0} ** max_values,
    text: [640]u8 = undefined,

    pub fn value(r: *const Rec, i: usize) []const u8 {
        if (i >= r.count) return "";
        const from: usize = if (i == 0) 0 else r.ends[i - 1];
        return r.text[from..r.ends[i]];
    }

    pub fn add(r: *Rec, v: []const u8) void {
        if (r.count >= max_values) return;
        const from: usize = if (r.count == 0) 0 else r.ends[r.count - 1];
        const n = @min(v.len, r.text.len - from);
        @memcpy(r.text[from .. from + n], v[0..n]);
        r.ends[r.count] = @intCast(from + n);
        r.count += 1;
    }
};

threadlocal var buf: [1024]u8 = undefined;
threadlocal var len: usize = 0;
threadlocal var rec: Rec = .{};
/// When the last value of `rec` is itself a sentence (an operator's own refusal inside "operator 3 of 7: ..."),
/// this is that sentence; its number is 0 otherwise.
threadlocal var inner: Rec = .{};

pub fn number(comptime fmt: []const u8) u32 {
    return comptime std.hash.Fnv1a_32.hash(fmt);
}

/// The number of a template that is only known when the program runs (the bridge's sentences).
pub fn numberOf(template: []const u8) u32 {
    return std.hash.Fnv1a_32.hash(template);
}

/// The format specifications between the braces of a template, in order.
fn specs(comptime fmt: []const u8) []const []const u8 {
    comptime {
        var list: []const []const u8 = &.{};
        var i: usize = 0;
        while (i < fmt.len) : (i += 1) {
            if (fmt[i] == '{') {
                if (i + 1 < fmt.len and fmt[i + 1] == '{') {
                    i += 1;
                    continue;
                }
                const end = std.mem.indexOfScalarPos(u8, fmt, i, '}') orelse @compileError("a template with an open brace: " ++ fmt);
                list = list ++ [_][]const u8{fmt[i + 1 .. end]};
                i = end;
            } else if (fmt[i] == '}') i += 1;
        }
        return list;
    }
}

/// Keeps the template in the program's catalogue section and returns it.
fn keep(comptime fmt: []const u8) [*:0]const u8 {
    const K = struct {
        const kept: [fmt.len:0]u8 = (fmt ++ "")[0..fmt.len :0].*;
    };
    // an exported name is what makes the compiler lay the bytes down in the section as they are
    comptime {
        @export(&K.kept, .{ .name = std.fmt.comptimePrint("swz_template_{x:0>8}", .{std.hash.Fnv1a_32.hash(fmt)}), .section = "swz_msgs", .linkage = .weak });
    }
    return &K.kept;
}

threadlocal var last_template: [*:0]const u8 = "";

pub fn set(comptime fmt: []const u8, args: anytype) void {
    const s = std.fmt.bufPrint(&buf, fmt, args) catch blk: {
        const cut = "(the message was cut) ";
        @memcpy(buf[0..cut.len], cut);
        break :blk buf[0..buf.len];
    };
    len = s.len;
    last_template = keep(fmt);
    rec = .{ .number = number(fmt) };
    inner.number = 0;
    const sp = comptime specs(fmt);
    const fields = @typeInfo(@TypeOf(args)).@"struct".fields;
    if (sp.len != fields.len) @compileError("a template whose places and values differ in number: " ++ fmt);
    inline for (fields, 0..) |f, i| {
        var one: [256]u8 = undefined;
        const v = std.fmt.bufPrint(&one, "{" ++ sp[i] ++ "}", .{@field(args, f.name)}) catch one[0..one.len];
        rec.add(v);
    }
}

threadlocal var note_template: [*:0]const u8 = "";

/// A value that is itself catalogue text. Its formatter keeps the fitter's plain output readable.
pub const Word = struct {
    english: []const u8,
    record: ?[]const u8 = null,

    pub fn format(word: Word, writer: *std.Io.Writer) std.Io.Writer.Error!void {
        try writer.writeAll(word.english);
    }
};

fn cleanField(field: []u8) void {
    for (field) |*byte| {
        if (byte.* == '\t' or byte.* == '\r' or byte.* == '\n' or (byte.* >= 0x1b and byte.* <= 0x1e)) byte.* = ' ';
    }
}

/// Serialize values already formatted by the renderer.
pub fn recordFields(a: std.mem.Allocator, template: []const u8, values: []const []const u8) error{OutOfMemory}![]u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(a);
    try out.print(a, "{d}", .{numberOf(template)});
    for (values) |value| {
        try out.append(a, '\t');
        const start = out.items.len;
        try out.appendSlice(a, value);
        cleanField(out.items[start..]);
    }
    return out.toOwnedSlice(a);
}

/// Serialize a sentence as the catalogue number followed by tab-delimited values.
pub fn recordText(a: std.mem.Allocator, comptime fmt: []const u8, args: anytype) error{OutOfMemory}![]u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(a);
    try out.print(a, "{d}", .{number(fmt)});
    const sp = comptime specs(fmt);
    const fields = @typeInfo(@TypeOf(args)).@"struct".fields;
    if (sp.len != fields.len) @compileError("a template whose places and values differ in number: " ++ fmt);
    inline for (fields, 0..) |field, i| {
        try out.append(a, '\t');
        const value = @field(args, field.name);
        if (field.type == Word) {
            if (value.record) |nested| {
                try out.append(a, 0x1c);
                for (nested) |byte| try out.append(a, if (byte == '\t') 0x1b else byte);
            } else if (value.english.len != 0) {
                try out.print(a, "\x1c{d}", .{numberOf(value.english)});
            }
        } else {
            const start = out.items.len;
            try out.print(a, "{" ++ sp[i] ++ "}", .{value});
            cleanField(out.items[start..]);
        }
    }
    return out.toOwnedSlice(a);
}

/// A note: a sentence said beside a result, not a refusal. Its English text is written into `out`, its number
/// and values into `r`; the template joins the catalogue like every other. The last refusal is left as it is.
pub fn note(comptime fmt: []const u8, args: anytype, out: []u8, r: *Rec) []const u8 {
    const s = std.fmt.bufPrint(out, fmt, args) catch out[0..0];
    note_template = keep(fmt);
    r.* = .{ .number = number(fmt) };
    const sp = comptime specs(fmt);
    const fields = @typeInfo(@TypeOf(args)).@"struct".fields;
    if (sp.len != fields.len) @compileError("a template whose places and values differ in number: " ++ fmt);
    inline for (fields, 0..) |f, i| {
        var one: [256]u8 = undefined;
        const v = std.fmt.bufPrint(&one, "{" ++ sp[i] ++ "}", .{@field(args, f.name)}) catch one[0..one.len];
        r.add(v);
    }
    return s;
}

/// The last note's template as the source writes it (asking for it keeps the notes' templates in the program).
pub fn noteTemplateAsWritten() [*:0]const u8 {
    return note_template;
}

/// Keeps in the catalogue a template that a part which is not Zig says (the font renderer's notes).
pub fn keepTemplate(comptime fmt: []const u8) [*:0]const u8 {
    return keep(fmt);
}

/// A note said from such a template: it becomes the last note's template (which is what keeps it in the program).
pub fn noteSaidFrom(template: [*:0]const u8) void {
    note_template = template;
}

pub fn refuse(comptime fmt: []const u8, args: anytype) Refused {
    set(fmt, args);
    return error.Refused;
}

/// As refuse, where the last value is itself a sentence: its template and its values, as the part that
/// refused gave them. The English text is made as always; a front end translates both.
pub fn refuseAround(comptime fmt: []const u8, args: anytype, inner_template: []const u8, inner_values: []const []const u8) Refused {
    set(fmt, args);
    inner = .{ .number = numberOf(inner_template) };
    for (inner_values) |v| inner.add(v);
    return error.Refused;
}

pub fn oom(comptime what: []const u8) Refused {
    return refuse("out of memory for " ++ what, .{});
}

pub fn text() []const u8 {
    return buf[0..len];
}

pub fn clear() void {
    len = 0;
    rec.number = 0;
    inner.number = 0;
}

/// The last refusal's template as the source writes it. Asking for it is also what keeps every template in
/// the program: a section nothing reads is dropped when the program is linked.
pub fn templateAsWritten() [*:0]const u8 {
    return last_template;
}

pub fn record() *const Rec {
    return &rec;
}

pub fn innerRecord() *const Rec {
    return &inner;
}

/// The whole of the last refusal as bytes, for a process that draws apart to hand to the one that waits.
pub const packed_max = 4 + 1024 + 2 * @sizeOf(Rec);

pub fn pack(out: *[packed_max]u8) []const u8 {
    std.mem.writeInt(u32, out[0..4], @intCast(len), .little);
    @memcpy(out[4 .. 4 + len], buf[0..len]);
    var at = 4 + len;
    @memcpy(out[at .. at + @sizeOf(Rec)], std.mem.asBytes(&rec));
    at += @sizeOf(Rec);
    @memcpy(out[at .. at + @sizeOf(Rec)], std.mem.asBytes(&inner));
    at += @sizeOf(Rec);
    return out[0..at];
}

/// The refusal another process packed. False when the bytes are not such a record.
pub fn unpack(bytes: []const u8) bool {
    if (bytes.len < 4) return false;
    const n = std.mem.readInt(u32, bytes[0..4], .little);
    if (n > buf.len or bytes.len != 4 + n + 2 * @sizeOf(Rec)) return false;
    @memcpy(buf[0..n], bytes[4 .. 4 + n]);
    len = n;
    @memcpy(std.mem.asBytes(&rec), bytes[4 + n .. 4 + n + @sizeOf(Rec)]);
    @memcpy(std.mem.asBytes(&inner), bytes[4 + n + @sizeOf(Rec) ..]);
    if (rec.count > max_values or inner.count > max_values) {
        clear();
        return false;
    }
    return true;
}

// ---- the catalogue: every template this program can say ----------------------------------------------------------

const has_catalogue = builtin.object_format == .elf;
const Edges = if (has_catalogue) struct {
    extern const __start_swz_msgs: u8;
    extern const __stop_swz_msgs: u8;
} else struct {};

/// Calls `each` with every template kept in the program, in the order the linker laid them down (one template
/// can come more than once). Returns false where the program's form keeps no such section (WebAssembly).
pub fn catalogue(ctx: anytype, comptime each: fn (@TypeOf(ctx), []const u8) void) bool {
    if (!has_catalogue) return false;
    const from: [*]const u8 = @ptrCast(&Edges.__start_swz_msgs);
    const to: [*]const u8 = @ptrCast(&Edges.__stop_swz_msgs);
    const all = from[0 .. @intFromPtr(to) - @intFromPtr(from)];
    var it = std.mem.splitScalar(u8, all, 0);
    while (it.next()) |t| {
        if (t.len != 0) each(ctx, t);
    }
    return true;
}

/// A template in the form KDE's and Qt's translations use: %1, %2 ... for the places, in order. Templates come
/// in two spellings: this core's ("{d}", "{s}", "{d:.1}"; "{{" for a brace) and the bridge's ("%d", "%s",
/// "%.120s"). Returns the bytes written.
pub fn portable(template: []const u8, out: []u8) []const u8 {
    var n: usize = 0;
    var place: u32 = 0;
    var i: usize = 0;
    const put = struct {
        fn f(o: []u8, at: *usize, b: []const u8) void {
            const m = @min(b.len, o.len - at.*);
            @memcpy(o[at.* .. at.* + m], b[0..m]);
            at.* += m;
        }
    }.f;
    while (i < template.len) : (i += 1) {
        const ch = template[i];
        if (ch == '{') {
            if (i + 1 < template.len and template[i + 1] == '{') {
                put(out, &n, "{");
                i += 1;
                continue;
            }
            const end = std.mem.indexOfScalarPos(u8, template, i, '}') orelse template.len - 1;
            place += 1;
            var nb: [12]u8 = undefined;
            put(out, &n, std.fmt.bufPrint(&nb, "%{d}", .{place}) catch "%?");
            i = end;
        } else if (ch == '}') {
            put(out, &n, "}");
            if (i + 1 < template.len and template[i + 1] == '}') i += 1;
        } else if (ch == '%') {
            var j = i + 1;
            while (j < template.len and (template[j] == '.' or template[j] == 'l' or (template[j] >= '0' and template[j] <= '9'))) j += 1;
            if (j < template.len and std.mem.indexOfScalar(u8, "dsuxXg", template[j]) != null) {
                place += 1;
                var nb: [12]u8 = undefined;
                put(out, &n, std.fmt.bufPrint(&nb, "%{d}", .{place}) catch "%?");
                i = j;
            } else put(out, &n, "%");
        } else put(out, &n, template[i .. i + 1]);
    }
    return out[0..n];
}
