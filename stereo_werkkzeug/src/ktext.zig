//! ktext: a werkkzeug3 project as text a person can read, compare and review, and back.
//!
//! The text holds everything the file holds, so text made from a file packs to the same bytes. One line per
//! thing; a line's first word says what it is:
//!
//!   stereo-werkkzeug text 1
//!   file nova=1 version=13 oldanims=0 reserved=0,0,0,0
//!   page "name" owner="" next="" scroll=0,0 fake=0 owners=0 scratch=0 show=0 tree=0x0
//!   spline page=0 head=0,3,0,0 name="cam"            then one `chan` line per channel
//!   op Perlin id=0x22 page=0 at=3,4,3 conv=0x0600000b name="noise"
//!     = 8 8 2 5 1.0 0 0 1.0 1.0 #ff000000 #ffffffff
//!     link "other"        string "text"        splinename "cam"       anim ...       blob 00ff...
//!   event op=12 a=... name="" b=... spline="" c=...
//!   demo words=... name="" song="" sample=""
//!   tail 6e6f...
//!   font "key" "family" "style" "version" "postscript" "sha256" "licence" "file" "designer" "copyright" "url"
//!
//! The operator's name after `op` is for the reader; `id=` is what counts. A parameter word says its own kind:
//! `12` a whole number, `0.5` a decimal (always with a point), `#aarrggbb` a colour, `0x3f000000` the word as
//! it is. `Label=value` is read as `value`, so the labelled form (for review) packs the same.
const std = @import("std");
const msg = @import("msg.zig");
const kfile = @import("kfile.zig");
const table = @import("table.zig");

const Alloc = kfile.Alloc;
const Refused = msg.Refused;
const Str = kfile.Str;

pub const first_line = "stereo-werkkzeug text 1";

// ---- printing ---------------------------------------------------------------------------------------------

const Out = struct {
    list: std.ArrayList(u8) = .empty,
    a: Alloc,
    failed: bool = false,

    fn raw(o: *Out, s: []const u8) void {
        o.list.appendSlice(o.a, s) catch {
            o.failed = true;
        };
    }
    fn f(o: *Out, comptime fmt: []const u8, args: anytype) void {
        var b: [256]u8 = undefined;
        const s = std.fmt.bufPrint(&b, fmt, args) catch {
            o.failed = true;
            return;
        };
        o.raw(s);
    }
    fn str(o: *Out, s: Str) void {
        o.raw("\"");
        for (s.text()) |c| {
            if (c == '"' or c == '\\') {
                o.f("\\{c}", .{c});
            } else if (c >= 0x20 and c < 0x7f) {
                o.raw(&[_]u8{c});
            } else o.f("\\x{x:0>2}", .{c});
        }
        o.raw("\"");
        var zero = true;
        for (s.pad()) |c| if (c != 0) {
            zero = false;
        };
        if (!zero) {
            o.raw("~");
            for (s.pad()) |c| o.f("{x:0>2}", .{c});
        }
    }
    fn hexWords(o: *Out, w: []const u32) void {
        for (w, 0..) |x, i| {
            if (i != 0) o.raw(",");
            o.f("{x}", .{x});
        }
        if (w.len == 0) o.raw("-");
    }
    fn hexBytes(o: *Out, key: []const u8, b: []const u8) void {
        var i: usize = 0;
        while (i < b.len) : (i += 64) {
            o.raw(key);
            for (b[i..@min(i + 64, b.len)]) |c| o.f("{x:0>2}", .{c});
            o.raw("\n");
        }
    }
};

/// A decimal that reads back as exactly this word, or null when there is none (not a number, infinite).
fn floatToken(word: u32, buf: []u8) ?[]const u8 {
    const v: f32 = @bitCast(word);
    if (!std.math.isFinite(v)) return null;
    var s = std.fmt.bufPrint(buf[0 .. buf.len - 2], "{d}", .{v}) catch return null;
    if (std.mem.indexOfScalar(u8, s, '.') == null) {
        if (std.mem.indexOfAny(u8, s, "eEnN") != null) return null;
        buf[s.len] = '.';
        buf[s.len + 1] = '0';
        s = buf[0 .. s.len + 2];
    }
    const back = std.fmt.parseFloat(f32, s) catch return null;
    if (@as(u32, @bitCast(back)) != word) return null;
    return s;
}

fn labelToken(o: *Out, label: []const u8, zone: usize, zones: usize) void {
    var any = false;
    for (label) |c| {
        if (std.ascii.isAlphanumeric(c)) {
            o.raw(&[_]u8{c});
            any = true;
        } else if (any) o.raw("_");
    }
    if (!any) o.raw("p");
    if (zones > 1) o.f(".{d}", .{zone});
    o.raw("=");
}

pub const Options = struct { labels: bool = false };

/// The document as text. The caller frees the result with the document's allocator.
pub fn print(d: *const kfile.Doc, opt: Options) Refused![]u8 {
    var o: Out = .{ .a = d.a };
    errdefer o.list.deinit(d.a);
    o.raw(first_line ++ "\n");
    o.f("file nova={d} version={d} oldanims={d} reserved=", .{ if (d.outer_nova) d.nova_version else 0, d.version, d.old_anim_count });
    o.hexWords(&d.reserved);
    o.raw("\n");
    for (d.pages.items) |p| {
        o.raw("page ");
        o.str(p.name);
        o.raw(" owner=");
        o.str(p.owner);
        o.raw(" next=");
        o.str(p.next_owner);
        o.f(" scroll={d},{d} fake={d} owners={d} scratch={d} show={d} tree=0x{x}", .{ p.head[1], p.head[2], p.head[3], p.head[4], p.head[5], p.head[6], p.head[7] });
        if (p.count_as_read) |c| o.f(" count={d}", .{c});
        o.raw("\n");
    }
    for (d.pages.items, 0..) |p, pi| for (p.splines) |s| {
        o.f("spline page={d} head=", .{pi});
        o.hexWords(&s.head);
        o.raw(" name=");
        o.str(s.name);
        o.raw("\n");
        for (s.channels) |c| {
            o.raw("  chan head=");
            o.hexWords(&c.head);
            o.raw(" keys=");
            o.hexWords(c.keys);
            o.raw("\n");
        }
    };
    for (d.ops.items) |op| {
        const cls = table.byId(op.class);
        o.raw("op ");
        if (cls) |c| {
            for (c.name) |ch| o.raw(&[_]u8{if (ch == ' ') '_' else ch});
        } else o.raw("?");
        o.f(" id=0x{x} page={d} at={d},{d},{d} conv=0x{x:0>8}", .{ op.class, op.page, @as(i32, @bitCast(op.x)), @as(i32, @bitCast(op.y)), @as(i32, @bitCast(op.width)), op.conv });
        if (op.scratch != 0) o.f(" list={d}", .{op.scratch});
        if (op.bypass != 0) o.f(" bypass={d}", .{op.bypass});
        if (op.hide != 0) o.f(" hide={d}", .{op.hide});
        if (op.word1 != 0) o.f(" w1={d}", .{op.word1});
        if (op.blob_size != 0) o.f(" blobsize={d}", .{op.blob_size});
        if (op.string_count_old != 0) o.f(" oldstrings={d}", .{op.string_count_old});
        if (op.anim_count_old != 0) o.f(" oldanims={d}", .{op.anim_count_old});
        o.raw(" name=");
        o.str(op.name);
        o.raw("\n");
        if (op.words.len != 0) {
            o.raw("  =");
            for (op.words, 0..) |w, i| {
                o.raw(" ");
                var kind: table.WordKind = .int;
                var known = false;
                if (cls) |c| {
                    kind = table.wordKind(c, i, op.words.len);
                    known = true;
                    if (opt.labels) {
                        const l = table.wordLabel(c, i);
                        if (l.zones != 0) labelToken(&o, l.label, l.zone, l.zones);
                    }
                }
                var fb: [80]u8 = undefined;
                if (!known) {
                    o.f("0x{x:0>8}", .{w});
                } else switch (kind) {
                    .colour => o.f("#{x:0>8}", .{w}),
                    .float => if (floatToken(w, &fb)) |t| o.raw(t) else o.f("0x{x:0>8}", .{w}),
                    .int => o.f("{d}", .{@as(i32, @bitCast(w))}),
                }
            }
            o.raw("\n");
        }
        for (op.links) |s| {
            o.raw("  link ");
            o.str(s);
            o.raw("\n");
        }
        for (op.strings) |s| {
            o.raw("  string ");
            o.str(s);
            o.raw("\n");
        }
        if (op.old_string.len != 0) {
            o.raw("  oldstring ");
            o.hexWords(op.old_string);
            o.raw("\n");
        }
        for (op.splines) |s| {
            o.raw("  splinename ");
            o.str(s);
            o.raw("\n");
        }
        for (op.anims) |x| {
            o.raw("  anim head=");
            o.hexWords(&x.head);
            o.raw(" extra=");
            o.hexWords(x.extra[0..x.extra_n]);
            if (x.name) |n| {
                o.raw(" name=");
                o.str(n);
            }
            o.raw("\n");
        }
        o.hexBytes("  blob ", op.blob);
    }
    for (d.events.items) |e| {
        o.raw("event op=");
        switch (e.target) {
            .none => o.raw("-"),
            .id => |id| if (d.indexOfId(id)) |i| o.f("{d}", .{i}) else o.raw("-"),
            .index_as_read => |x| o.f("raw:{d}", .{x}),
        }
        o.raw(" a=");
        o.hexWords(&e.a);
        o.raw(" name=");
        o.str(e.name);
        o.raw(" b=");
        o.hexWords(&e.b);
        o.raw(" spline=");
        o.str(e.spline);
        o.raw(" c=");
        o.hexWords(&e.c);
        o.raw("\n");
    }
    if (d.old_anims.len != 0) {
        o.raw("oldanimwords ");
        o.hexWords(d.old_anims);
        o.raw("\n");
    }
    o.raw("demo words=");
    o.hexWords(&d.demo);
    o.raw(" name=");
    o.str(d.demo_name);
    o.raw(" song=");
    o.str(d.song_name);
    o.raw(" sample=");
    o.str(d.sample_name);
    o.raw("\n");
    o.hexBytes("tail ", d.tail);
    if (d.stereo.kind != .none) {
        const st = d.stereo;
        o.f("stereo kind={s} first=", .{@tagName(st.kind)});
        if (d.indexOfId(st.first)) |i| o.f("{d}", .{i}) else o.raw("-");
        o.raw(" second=");
        if (d.indexOfId(st.second)) |i| o.f("{d}", .{i}) else o.raw("-");
        o.f(" luma={d} edge={s} depth={d},{d},{d},{d},{d} source=\"", .{ @intFromBool(st.luma), if (st.edge_cut) "cut" else "wrap", st.depth[0], st.depth[1], st.depth[2], st.depth[3], st.depth[4] });
        for (st.source) |c| {
            if (c == '"' or c == '\\') {
                o.f("\\{c}", .{c});
            } else if (c >= 0x20 and c < 0x7f) {
                o.raw(&[_]u8{c});
            } else o.f("\\x{x:0>2}", .{c});
        }
        o.raw("\"\n");
    }
    // what the document keeps about the fonts its Text operators name: one line each, the eleven values in quotes
    for (d.fonts.items) |r| {
        o.raw("font");
        for (r.f) |v| {
            o.raw(" \"");
            for (v) |c| {
                if (c == '"' or c == '\\') {
                    o.f("\\{c}", .{c});
                } else if (c >= 0x20 and c != 0x7f) {
                    o.raw(&[_]u8{c});
                } else o.f("\\x{x:0>2}", .{c});
            }
            o.raw("\"");
        }
        o.raw("\n");
    }
    o.raw("end\n");
    if (o.failed) return msg.oom("the text");
    return o.list.toOwnedSlice(d.a) catch return msg.oom("the text");
}

// ---- reading ----------------------------------------------------------------------------------------------

const max_tokens = 300;

const Line = struct {
    no: usize,
    tok: [max_tokens][]const u8 = undefined,
    n: usize = 0,

    /// Split at blanks outside quotes.
    fn split(l: *Line, text: []const u8) Refused!void {
        l.n = 0;
        var i: usize = 0;
        while (i < text.len) {
            while (i < text.len and (text[i] == ' ' or text[i] == '\t' or text[i] == '\r')) i += 1;
            if (i >= text.len) break;
            const from = i;
            var quoted = false;
            while (i < text.len and (quoted or (text[i] != ' ' and text[i] != '\t' and text[i] != '\r'))) : (i += 1) {
                if (text[i] == '"') quoted = !quoted else if (text[i] == '\\' and quoted) i += 1;
            }
            if (quoted) return msg.refuse("line {d}: a quote is never closed", .{l.no});
            if (l.n == max_tokens) return msg.refuse("line {d}: more than {d} words", .{ l.no, max_tokens });
            l.tok[l.n] = text[from..@min(i, text.len)];
            l.n += 1;
        }
    }
    /// The value of `key=...` among the line's words from `from` on.
    fn get(l: *const Line, from: usize, key: []const u8) ?[]const u8 {
        for (l.tok[from..l.n]) |t| {
            if (t.len > key.len and t[key.len] == '=' and std.mem.startsWith(u8, t, key)) return t[key.len + 1 ..];
        }
        return null;
    }
    fn need(l: *const Line, from: usize, comptime key: []const u8) Refused![]const u8 {
        return l.get(from, key) orelse msg.refuse("line {d}: {s} line without " ++ key ++ "=", .{ l.no, l.tok[0] });
    }
};

fn num(l: *const Line, t: []const u8) Refused!u32 {
    if (t.len > 2 and t[0] == '0' and (t[1] == 'x' or t[1] == 'X'))
        return std.fmt.parseInt(u32, t[2..], 16) catch msg.refuse("line {d}: \"{s}\" is not a number", .{ l.no, t });
    const v = std.fmt.parseInt(i64, t, 10) catch return msg.refuse("line {d}: \"{s}\" is not a number", .{ l.no, t });
    if (v < -2147483648 or v > 4294967295) return msg.refuse("line {d}: {s} does not fit 32 bits", .{ l.no, t });
    return @truncate(@as(u64, @bitCast(v)));
}

fn hexList(l: *const Line, t: []const u8, out: []u32) Refused!void {
    if (std.mem.eql(u8, t, "-")) {
        if (out.len != 0) return msg.refuse("line {d}: {d} words wanted, none given", .{ l.no, out.len });
        return;
    }
    var it = std.mem.splitScalar(u8, t, ',');
    var i: usize = 0;
    while (it.next()) |x| : (i += 1) {
        if (i >= out.len) return msg.refuse("line {d}: more than {d} words in \"{s}\"", .{ l.no, out.len, t });
        out[i] = std.fmt.parseInt(u32, x, 16) catch return msg.refuse("line {d}: \"{s}\" is not a word in hexadecimal", .{ l.no, x });
    }
    if (i != out.len) return msg.refuse("line {d}: {d} words wanted, {d} given", .{ l.no, out.len, i });
}

fn hexListAlloc(a: Alloc, l: *const Line, t: []const u8) Refused![]u32 {
    if (std.mem.eql(u8, t, "-")) return &.{};
    const n = std.mem.count(u8, t, ",") + 1;
    const out = a.alloc(u32, n) catch return msg.oom("the text's words");
    errdefer a.free(out);
    try hexList(l, t, out);
    return out;
}

fn hexDigit(c: u8) ?u8 {
    return switch (c) {
        '0'...'9' => c - '0',
        'a'...'f' => c - 'a' + 10,
        'A'...'F' => c - 'A' + 10,
        else => null,
    };
}

fn hexBytes(a: Alloc, l: *const Line, t: []const u8, into: *std.ArrayList(u8)) Refused!void {
    if (t.len % 2 != 0) return msg.refuse("line {d}: an odd number of hexadecimal digits", .{l.no});
    into.ensureUnusedCapacity(a, t.len / 2) catch return msg.oom("the text's bytes");
    var i: usize = 0;
    while (i < t.len) : (i += 2) {
        const h = hexDigit(t[i]) orelse return msg.refuse("line {d}: \"{c}\" is not a hexadecimal digit", .{ l.no, t[i] });
        const lo = hexDigit(t[i + 1]) orelse return msg.refuse("line {d}: \"{c}\" is not a hexadecimal digit", .{ l.no, t[i + 1] });
        into.appendAssumeCapacity(h * 16 + lo);
    }
}

/// "text" or "text"~padding
fn strToken(a: Alloc, l: *const Line, t: []const u8) Refused!Str {
    if (t.len < 2 or t[0] != '"') return msg.refuse("line {d}: a string in quotes is wanted, not {s}", .{ l.no, t });
    var buf: std.ArrayList(u8) = .empty;
    defer buf.deinit(a);
    var i: usize = 1;
    while (i < t.len and t[i] != '"') : (i += 1) {
        var c = t[i];
        if (c == '\\') {
            if (i + 1 >= t.len) return msg.refuse("line {d}: a string ends in a backslash", .{l.no});
            i += 1;
            c = t[i];
            if (c == 'x') {
                if (i + 2 >= t.len) return msg.refuse("line {d}: \\x wants two hexadecimal digits", .{l.no});
                const h = hexDigit(t[i + 1]) orelse return msg.refuse("line {d}: \\x wants two hexadecimal digits", .{l.no});
                const lo = hexDigit(t[i + 2]) orelse return msg.refuse("line {d}: \\x wants two hexadecimal digits", .{l.no});
                c = h * 16 + lo;
                i += 2;
            } else if (c != '"' and c != '\\') return msg.refuse("line {d}: \\{c} is not an escape this text has", .{ l.no, c });
        }
        buf.append(a, c) catch return msg.oom("a string");
    }
    if (i >= t.len) return msg.refuse("line {d}: a quote is never closed", .{l.no});
    var s = try Str.make(a, buf.items);
    errdefer s.free(a);
    const rest = t[i + 1 ..];
    if (rest.len != 0) {
        if (rest[0] != '~' or rest.len - 1 != s.pad().len * 2) return msg.refuse("line {d}: after the string, ~ and its {d} padding bytes are wanted, not \"{s}\"", .{ l.no, s.pad().len, rest });
        for (s.raw[s.len..], 0..) |*p, k| {
            const h = hexDigit(rest[1 + 2 * k]) orelse return msg.refuse("line {d}: bad padding", .{l.no});
            const lo = hexDigit(rest[2 + 2 * k]) orelse return msg.refuse("line {d}: bad padding", .{l.no});
            p.* = h * 16 + lo;
        }
    }
    return s;
}

/// One parameter word: a whole number, a decimal, #colour, 0xword; a label before `=` is ignored.
fn wordToken(l: *const Line, tok: []const u8) Refused!u32 {
    var t = tok;
    if (std.mem.lastIndexOfScalar(u8, t, '=')) |i| t = t[i + 1 ..];
    if (t.len == 0) return msg.refuse("line {d}: an empty value in \"{s}\"", .{ l.no, tok });
    if (t[0] == '#') return std.fmt.parseInt(u32, t[1..], 16) catch msg.refuse("line {d}: \"{s}\" is not a colour (#aarrggbb)", .{ l.no, t });
    if (t.len > 2 and t[0] == '0' and (t[1] == 'x' or t[1] == 'X')) return std.fmt.parseInt(u32, t[2..], 16) catch msg.refuse("line {d}: \"{s}\" is not a word", .{ l.no, t });
    if (std.mem.indexOfAny(u8, t, ".eE") != null) {
        const v = std.fmt.parseFloat(f32, t) catch return msg.refuse("line {d}: \"{s}\" is not a decimal number", .{ l.no, t });
        if (!std.math.isFinite(v)) return msg.refuse("line {d}: \"{s}\" is not a finite number (write the word as 0x...)", .{ l.no, t });
        return @bitCast(v);
    }
    return num(l, t);
}

fn pair(l: *const Line, t: []const u8, out: []u32) Refused!void {
    var it = std.mem.splitScalar(u8, t, ',');
    var i: usize = 0;
    while (it.next()) |x| : (i += 1) {
        if (i >= out.len) return msg.refuse("line {d}: more than {d} numbers in \"{s}\"", .{ l.no, out.len, t });
        out[i] = try num(l, x);
    }
    if (i != out.len) return msg.refuse("line {d}: {d} numbers wanted in \"{s}\"", .{ l.no, out.len, t });
}

fn appendOne(comptime T: type, a: Alloc, list: *[]T, item: T) Refused!void {
    const n = a.alloc(T, list.len + 1) catch return msg.oom("the document");
    @memcpy(n[0..list.len], list.*);
    n[list.len] = item;
    if (list.len != 0) a.free(list.*);
    list.* = n;
}

/// Text to a document. Every line that is not understood is refused with its number.
fn stereoKey(l: *const Line, key: []const u8) Refused![]const u8 {
    return l.get(1, key) orelse msg.refuse("line {d}: the stereo line lacks {s}=", .{ l.no, key });
}

pub fn parse(a: Alloc, text: []const u8) Refused!kfile.Doc {
    var d: kfile.Doc = .{ .a = a };
    errdefer d.deinit();
    var tail: std.ArrayList(u8) = .empty;
    defer tail.deinit(a);
    var blob: std.ArrayList(u8) = .empty;
    defer blob.deinit(a);
    var lines = std.mem.splitScalar(u8, text, '\n');
    var l: Line = .{ .no = 0 };
    var seen_first = false;
    var seen_file = false;
    var seen_end = false;
    var cur_op: ?usize = null;
    var cur_spline: ?*kfile.Spline = null;

    const flushBlob = struct {
        fn f(doc: *kfile.Doc, b: *std.ArrayList(u8), op: ?usize, no: usize) Refused!void {
            if (op) |i| {
                const o = &doc.ops.items[i];
                const want = (@as(usize, o.blob_size) + 3) / 4 * 4;
                if (b.items.len != want) return msg.refuse("line {d}: the operator before this line says blobsize={d} and has {d} blob bytes ({d} wanted, padded to whole words)", .{ no, o.blob_size, b.items.len, want });
                if (want != 0) o.blob = doc.a.dupe(u8, b.items) catch return msg.oom("a binary object");
            }
            b.clearRetainingCapacity();
        }
    }.f;

    while (lines.next()) |raw| {
        l.no += 1;
        const t = std.mem.trim(u8, raw, " \t\r");
        if (t.len == 0 or t[0] == ';') continue;
        if (!seen_first) {
            if (!std.mem.eql(u8, t, first_line)) return msg.refuse("line {d}: the text does not start with \"{s}\"", .{ l.no, first_line });
            seen_first = true;
            continue;
        }
        if (seen_end) return msg.refuse("line {d}: text after the end line", .{l.no});
        try l.split(t);
        const k = l.tok[0];
        const is = struct {
            fn f(x: []const u8, y: []const u8) bool {
                return std.mem.eql(u8, x, y);
            }
        }.f;
        if (!seen_file and !is(k, "file")) return msg.refuse("line {d}: the file line must come first", .{l.no});

        if (is(k, "file")) {
            if (seen_file) return msg.refuse("line {d}: a second file line", .{l.no});
            seen_file = true;
            const nova = try num(&l, try l.need(1, "nova"));
            d.outer_nova = nova != 0;
            d.nova_version = if (nova != 0) nova else 1;
            if (nova > 1) return msg.refuse("line {d}: the outer form has version 1 only, not {d}", .{ l.no, nova });
            d.version = try num(&l, try l.need(1, "version"));
            if (d.version < kfile.version_min or d.version > kfile.version_max) return msg.refuse("line {d}: version {d}; werkkzeug3 has {d} to {d}", .{ l.no, d.version, kfile.version_min, kfile.version_max });
            d.old_anim_count = try num(&l, try l.need(1, "oldanims"));
            try hexList(&l, try l.need(1, "reserved"), &d.reserved);
        } else if (is(k, "page")) {
            if (d.ops.items.len != 0) return msg.refuse("line {d}: pages come before the operators", .{l.no});
            if (l.n < 2) return msg.refuse("line {d}: a page line wants the page's name in quotes", .{l.no});
            var p: kfile.Page = .{};
            errdefer p.free(a);
            p.name = try strToken(a, &l, l.tok[1]);
            p.owner = try strToken(a, &l, try l.need(2, "owner"));
            p.next_owner = try strToken(a, &l, try l.need(2, "next"));
            try pair(&l, try l.need(2, "scroll"), p.head[1..3]);
            p.head[3] = try num(&l, try l.need(2, "fake"));
            p.head[4] = try num(&l, try l.need(2, "owners"));
            p.head[5] = try num(&l, try l.need(2, "scratch"));
            p.head[6] = try num(&l, try l.need(2, "show"));
            p.head[7] = try num(&l, try l.need(2, "tree"));
            if (l.get(2, "count")) |c| p.count_as_read = try num(&l, c);
            d.pages.append(a, p) catch return msg.oom("the pages");
        } else if (is(k, "spline")) {
            try flushBlob(&d, &blob, cur_op, l.no);
            cur_op = null;
            const pi = try num(&l, try l.need(1, "page"));
            if (pi >= d.pages.items.len) return msg.refuse("line {d}: spline on page {d}; the text has {d} pages", .{ l.no, pi, d.pages.items.len });
            var s: kfile.Spline = .{};
            try hexList(&l, try l.need(1, "head"), &s.head);
            s.name = try strToken(a, &l, try l.need(1, "name"));
            const pg = &d.pages.items[pi];
            appendOne(kfile.Spline, a, &pg.splines, s) catch |e| {
                s.name.free(a);
                return e;
            };
            cur_spline = &pg.splines[pg.splines.len - 1];
        } else if (is(k, "chan")) {
            const s = cur_spline orelse return msg.refuse("line {d}: a chan line outside a spline", .{l.no});
            var c: kfile.Channel = .{};
            try hexList(&l, try l.need(1, "head"), &c.head);
            c.keys = try hexListAlloc(a, &l, try l.need(1, "keys"));
            appendOne(kfile.Channel, a, &s.channels, c) catch |e| {
                if (c.keys.len != 0) a.free(c.keys);
                return e;
            };
        } else if (is(k, "op")) {
            try flushBlob(&d, &blob, cur_op, l.no);
            cur_spline = null;
            var o: kfile.Op = .{ .id = d.next_id };
            errdefer o.free(a);
            o.class = try num(&l, try l.need(1, "id"));
            o.page = try num(&l, try l.need(1, "page"));
            if (o.page >= d.pages.items.len) return msg.refuse("line {d}: operator on page {d}; the text has {d} pages", .{ l.no, o.page, d.pages.items.len });
            var at: [3]u32 = undefined;
            try pair(&l, try l.need(1, "at"), &at);
            o.x = at[0];
            o.y = at[1];
            o.width = at[2];
            o.conv = try num(&l, try l.need(1, "conv"));
            if (l.get(1, "list")) |x| o.scratch = try num(&l, x);
            if (o.scratch > 1 or (o.scratch == 1 and d.pages.items[o.page].head[5] == 0)) return msg.refuse("line {d}: list={d} on a page without a scratch list", .{ l.no, o.scratch });
            if (l.get(1, "bypass")) |x| o.bypass = try num(&l, x);
            if (l.get(1, "hide")) |x| o.hide = try num(&l, x);
            if (l.get(1, "w1")) |x| o.word1 = try num(&l, x);
            if (l.get(1, "blobsize")) |x| o.blob_size = try num(&l, x);
            if (l.get(1, "oldstrings")) |x| o.string_count_old = try num(&l, x);
            if (l.get(1, "oldanims")) |x| o.anim_count_old = try num(&l, x);
            o.name = try strToken(a, &l, try l.need(1, "name"));
            d.ops.append(a, o) catch return msg.oom("the operators");
            d.next_id += 1;
            cur_op = d.ops.items.len - 1;
        } else if (is(k, "=") or is(k, "link") or is(k, "string") or is(k, "oldstring") or is(k, "splinename") or is(k, "anim") or is(k, "blob")) {
            const oi = cur_op orelse return msg.refuse("line {d}: a {s} line outside an operator", .{ l.no, k });
            const o = &d.ops.items[oi];
            if (is(k, "=")) {
                if (o.words.len != 0) return msg.refuse("line {d}: a second line of parameter words", .{l.no});
                const w = a.alloc(u32, l.n - 1) catch return msg.oom("the parameters");
                o.words = w;
                for (l.tok[1..l.n], 0..) |tk, i| o.words[i] = try wordToken(&l, tk);
            } else if (is(k, "blob")) {
                if (l.n != 2) return msg.refuse("line {d}: a blob line holds one run of hexadecimal digits", .{l.no});
                try hexBytes(a, &l, l.tok[1], &blob);
            } else if (is(k, "oldstring")) {
                if (l.n != 2) return msg.refuse("line {d}: an oldstring line holds 32 words", .{l.no});
                o.old_string = try hexListAlloc(a, &l, l.tok[1]);
            } else if (is(k, "anim")) {
                var x: kfile.Anim = .{};
                try hexList(&l, try l.need(1, "head"), &x.head);
                const ex = try l.need(1, "extra");
                x.extra_n = if (std.mem.eql(u8, ex, "-")) 0 else @intCast(@min(std.mem.count(u8, ex, ",") + 1, 5));
                if (x.extra_n > 4) return msg.refuse("line {d}: an animation operator has at most 4 extra words", .{l.no});
                try hexList(&l, ex, x.extra[0..x.extra_n]);
                if (l.get(1, "name")) |nm| x.name = try strToken(a, &l, nm);
                appendOne(kfile.Anim, a, &o.anims, x) catch |e| {
                    if (x.name) |*nm| nm.free(a);
                    return e;
                };
            } else {
                if (l.n != 2) return msg.refuse("line {d}: a {s} line holds one string in quotes", .{ l.no, k });
                var s = try strToken(a, &l, l.tok[1]);
                const list = if (is(k, "link")) &o.links else if (is(k, "string")) &o.strings else &o.splines;
                appendOne(Str, a, list, s) catch |e| {
                    s.free(a);
                    return e;
                };
            }
        } else if (is(k, "event")) {
            try flushBlob(&d, &blob, cur_op, l.no);
            cur_op = null;
            cur_spline = null;
            var e: kfile.Event = .{};
            errdefer e.free(a);
            const t_op = try l.need(1, "op");
            if (std.mem.eql(u8, t_op, "-")) {
                e.target = .none;
            } else if (std.mem.startsWith(u8, t_op, "raw:")) {
                e.target = .{ .index_as_read = try num(&l, t_op[4..]) };
            } else {
                const i = try num(&l, t_op);
                if (i >= d.ops.items.len) return msg.refuse("line {d}: event for operator {d}; the text has {d} (write raw:{d} to keep such a number)", .{ l.no, i, d.ops.items.len, i });
                e.target = .{ .id = d.ops.items[i].id };
            }
            try hexList(&l, try l.need(1, "a"), &e.a);
            e.name = try strToken(a, &l, try l.need(1, "name"));
            try hexList(&l, try l.need(1, "b"), &e.b);
            e.spline = try strToken(a, &l, try l.need(1, "spline"));
            try hexList(&l, try l.need(1, "c"), &e.c);
            d.events.append(a, e) catch return msg.oom("the events");
        } else if (is(k, "oldanimwords")) {
            if (l.n != 2 or d.old_anims.len != 0) return msg.refuse("line {d}: one oldanimwords line with one run of words", .{l.no});
            d.old_anims = try hexListAlloc(a, &l, l.tok[1]);
        } else if (is(k, "demo")) {
            try flushBlob(&d, &blob, cur_op, l.no);
            cur_op = null;
            try hexList(&l, try l.need(1, "words"), &d.demo);
            d.demo_name.free(a);
            d.song_name.free(a);
            d.sample_name.free(a);
            d.demo_name = try strToken(a, &l, try l.need(1, "name"));
            d.song_name = try strToken(a, &l, try l.need(1, "song"));
            d.sample_name = try strToken(a, &l, try l.need(1, "sample"));
        } else if (is(k, "tail")) {
            if (l.n != 2) return msg.refuse("line {d}: a tail line holds one run of hexadecimal digits", .{l.no});
            try hexBytes(a, &l, l.tok[1], &tail);
        } else if (is(k, "stereo")) {
            if (d.stereo.kind != .none) return msg.refuse("line {d}: one stereo line", .{l.no});
            var st: kfile.Stereo = .{};
            const kind = try stereoKey(&l, "kind");
            st.kind = std.meta.stringToEnum(kfile.StereoKind, kind) orelse .none;
            if (st.kind == .none) return msg.refuse("line {d}: stereo kind is relief, pair or photograph, not {s}", .{ l.no, kind });
            inline for (.{ "first", "second" }) |f| {
                const tk = try stereoKey(&l, f);
                if (!std.mem.eql(u8, tk, "-")) {
                    const i = try num(&l, tk);
                    if (i >= d.ops.items.len) return msg.refuse("line {d}: stereo names operator {d}; the text has {d}", .{ l.no, i, d.ops.items.len });
                    @field(st, f) = d.ops.items[i].id;
                }
            }
            st.luma = (try num(&l, try stereoKey(&l, "luma"))) != 0;
            const edge = try stereoKey(&l, "edge");
            st.edge_cut = std.mem.eql(u8, edge, "cut");
            if (!st.edge_cut and !std.mem.eql(u8, edge, "wrap")) return msg.refuse("line {d}: edge is wrap or cut, not {s}", .{ l.no, edge });
            var parts = std.mem.splitScalar(u8, try stereoKey(&l, "depth"), ',');
            var n: usize = 0;
            while (parts.next()) |pt| : (n += 1) {
                if (n == 5) return msg.refuse("line {d}: depth takes five numbers: sunk and pop in pixels for an eye 1920 wide, then the heights of black, surface and white", .{l.no});
                const v = std.fmt.parseFloat(f32, pt) catch return msg.refuse("line {d}: depth: \"{s}\" is not a number", .{ l.no, pt });
                st.depth[n] = v;
            }
            if (n != 5) return msg.refuse("line {d}: depth takes five numbers: sunk and pop in pixels for an eye 1920 wide, then the heights of black, surface and white", .{l.no});
            @import("journal.zig").checkDepth(st.depth) catch |e| return e;
            var src = try strToken(a, &l, try stereoKey(&l, "source"));
            defer src.free(a);
            if (src.text().len > kfile.source_max) return msg.refuse("the photograph's file name is longer than {d} bytes, or holds a zero byte", .{kfile.source_max});
            if (src.text().len != 0) st.source = a.dupe(u8, src.text()) catch return msg.oom("the file");
            d.stereo = st;
        } else if (is(k, "font")) {
            if (l.n != 1 + kfile.FontRec.field_count) return msg.refuse("line {d}: a font line holds {d} values in quotes, each of at most {d} bytes, and a text has at most {d} font lines", .{ l.no, kfile.FontRec.field_count, kfile.font_value_max, kfile.fonts_max });
            if (d.fonts.items.len >= kfile.fonts_max) return msg.refuse("line {d}: a font line holds {d} values in quotes, each of at most {d} bytes, and a text has at most {d} font lines", .{ l.no, kfile.FontRec.field_count, kfile.font_value_max, kfile.fonts_max });
            var r: kfile.FontRec = .{};
            errdefer r.free(a);
            for (0..kfile.FontRec.field_count) |fk| {
                var v = try strToken(a, &l, l.tok[1 + fk]);
                defer v.free(a);
                if (v.text().len > kfile.font_value_max) return msg.refuse("line {d}: a font line holds {d} values in quotes, each of at most {d} bytes, and a text has at most {d} font lines", .{ l.no, kfile.FontRec.field_count, kfile.font_value_max, kfile.fonts_max });
                if (v.text().len != 0) r.f[fk] = a.dupe(u8, v.text()) catch return msg.oom("the file");
            }
            d.fonts.append(a, r) catch return msg.oom("the file");
        } else if (is(k, "end")) {
            try flushBlob(&d, &blob, cur_op, l.no);
            cur_op = null;
            seen_end = true;
        } else return msg.refuse("line {d}: \"{s}\" is not a line this text has", .{ l.no, k });
    }
    if (!seen_first) return msg.refuse("the text is empty", .{});
    if (!seen_end) return msg.refuse("the text has no end line: it was cut short", .{});

    // what the file's layout fixes, checked so that the document can be written
    const v = d.version;
    for (d.ops.items, 0..) |o, i| {
        if (o.words.len != kfile.convData(o.conv)) return msg.refuse("operator {d}: {d} parameter words, its convention 0x{x:0>8} says {d}", .{ i, o.words.len, o.conv, kfile.convData(o.conv) });
        if (o.links.len != kfile.convLinks(o.conv)) return msg.refuse("operator {d}: {d} links, its convention 0x{x:0>8} says {d}", .{ i, o.links.len, o.conv, kfile.convLinks(o.conv) });
        if (o.splines.len != kfile.convSplines(o.conv, v)) return msg.refuse("operator {d}: {d} spline names, its convention 0x{x:0>8} says {d}", .{ i, o.splines.len, o.conv, kfile.convSplines(o.conv, v) });
        if (v < 6 and o.strings.len != 0) return msg.refuse("operator {d}: version {d} has no string lines", .{ i, v });
        if (v < 6 and (o.old_string.len != 0) != (o.conv & 0x000f0000 != 0)) return msg.refuse("operator {d}: version {d} wants an oldstring line exactly when the convention has a string", .{ i, v });
        if (v < 6 and o.old_string.len != 0 and o.old_string.len != 32) return msg.refuse("operator {d}: an oldstring line holds 32 words", .{i});
        if (v >= 6 and o.old_string.len != 0) return msg.refuse("operator {d}: version {d} has no oldstring line", .{ i, v });
        if (v < 7 and o.anims.len != 0) return msg.refuse("operator {d}: version {d} has no anim lines", .{ i, v });
        if (v < 12 and o.blob_size != 0) return msg.refuse("operator {d}: version {d} has no binary objects", .{ i, v });
        for (o.anims) |x| {
            const want: u8 = switch (x.head[5]) {
                kfile.aou_vector => 4,
                kfile.aou_scalar, kfile.aou_color => 1,
                kfile.aou_ease, kfile.aou_timeshift => 2,
                else => 0,
            };
            if (x.extra_n != want or (x.name != null) != (x.head[5] == kfile.aou_name)) return msg.refuse("operator {d}: an animation operator of kind {d} with the wrong extra words or name", .{ i, x.head[5] });
        }
    }
    for (d.pages.items, 0..) |p, pi| {
        if (v < 7 and p.splines.len != 0) return msg.refuse("page {d}: version {d} has no splines", .{ pi, v });
        for (p.splines) |s| {
            if (s.channels.len != s.head[1]) return msg.refuse("page {d}: a spline says {d} channels and has {d} chan lines", .{ pi, s.head[1], s.channels.len });
            for (s.channels) |c| if (c.keys.len != @as(usize, c.head[0]) * 2) return msg.refuse("page {d}: a channel says {d} keys and holds {d} words", .{ pi, c.head[0], c.keys.len });
        }
    }
    d.tail = a.dupe(u8, tail.items) catch return msg.oom("the rest of the file");
    return d;
}
