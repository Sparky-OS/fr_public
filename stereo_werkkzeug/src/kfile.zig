//! kfile: werkkzeug3's project file (.k) read into a document and written back byte for byte.
//!
//! The layout follows WerkDoc::Write and WerkDoc::Read in werkkzeug3/werkkzeug.cpp and the outer form of
//! WerkkzeugApp::Write (the word "nova", a version, the document, then the second document of the nova
//! player). Every field of every version (1 to 14) is kept, the reserved words and the padding too, so that
//! a file that was only read is written back as the same bytes. Nothing here knows an operator class: the
//! file says how many links, words, strings and splines each operator has (its convention word).
const std = @import("std");
const msg = @import("msg.zig");

pub const Alloc = std.mem.Allocator;
pub const Refused = msg.Refused;

pub const magic_begin: u32 = 0x3c3c3c3c; // "<<<<"
pub const magic_end: u32 = 0x3e3e3e3e; // ">>>>"
pub const cid_werkkzeug: u32 = 0x01000100;
pub const word_nova: u32 = 0x61766f6e; // "nova"
pub const blob_mark: u32 = 0xdeadbeef;
pub const name_max = 31; // KK_NAME is 32 with the closing zero
pub const string_max = 0x4000 - 1; // the reader's bigstringbuffer
pub const version_min = 1;
pub const version_max = 14;

/// A string as the file holds it: its length, then the bytes padded to whole words.
pub const Str = struct {
    len: u32 = 0,
    raw: []u8 = &.{},

    pub fn text(s: Str) []const u8 {
        return s.raw[0..s.len];
    }
    pub fn pad(s: Str) []const u8 {
        return s.raw[s.len..];
    }
    pub fn make(a: Alloc, t: []const u8) Refused!Str {
        const n = (t.len + 3) / 4 * 4;
        const raw = a.alloc(u8, n) catch return msg.oom("a string");
        @memset(raw, 0);
        @memcpy(raw[0..t.len], t);
        return .{ .len = @intCast(t.len), .raw = raw };
    }
    pub fn makeRaw(a: Alloc, len: u32, raw_in: []const u8) Refused!Str {
        const raw = a.dupe(u8, raw_in) catch return msg.oom("a string");
        return .{ .len = len, .raw = raw };
    }
    pub fn clone(s: Str, a: Alloc) Refused!Str {
        return makeRaw(a, s.len, s.raw);
    }
    pub fn free(s: *Str, a: Alloc) void {
        if (s.raw.len != 0) a.free(s.raw);
        s.* = .{};
    }
    pub fn eql(x: Str, y: Str) bool {
        return x.len == y.len and std.mem.eql(u8, x.raw, y.raw);
    }
};

fn cloneStrs(a: Alloc, src: []const Str) Refused![]Str {
    const out = a.alloc(Str, src.len) catch return msg.oom("strings");
    for (out) |*o| o.* = .{};
    errdefer freeStrs(a, out);
    for (src, 0..) |s, i| out[i] = try s.clone(a);
    return out;
}

fn freeStrs(a: Alloc, s: []Str) void {
    for (s) |*x| x.free(a);
    if (s.len != 0) a.free(s);
}

fn eqlStrs(x: []const Str, y: []const Str) bool {
    if (x.len != y.len) return false;
    for (x, y) |p, q| if (!p.eql(q)) return false;
    return true;
}

/// The kinds of an animation operator's constant (werkkzeug.hpp, AOU_*).
pub const aou_vector = 1;
pub const aou_color = 2;
pub const aou_scalar = 3;
pub const aou_name = 4;
pub const aou_ease = 6;
pub const aou_timeshift = 7;

pub const Anim = struct {
    head: [8]u32 = [_]u32{0} ** 8, // x, y, width, bytecode, parameter, kind, auto, 0
    extra: [4]u32 = [_]u32{0} ** 4,
    extra_n: u8 = 0,
    name: ?Str = null,

    pub fn clone(s: Anim, a: Alloc) Refused!Anim {
        var o = s;
        if (s.name) |n| o.name = try n.clone(a);
        return o;
    }
    pub fn free(s: *Anim, a: Alloc) void {
        if (s.name) |*n| n.free(a);
    }
    pub fn eql(x: Anim, y: Anim) bool {
        if (!std.mem.eql(u32, &x.head, &y.head) or x.extra_n != y.extra_n or !std.mem.eql(u32, &x.extra, &y.extra)) return false;
        if ((x.name == null) != (y.name == null)) return false;
        if (x.name) |n| return n.eql(y.name.?);
        return true;
    }
};

pub const Op = struct {
    /// Stable for as long as the document is open; never written to the file.
    id: u32 = 0,
    class: u32 = 0,
    word1: u32 = 0, // always 0 since the old animations left
    x: u32 = 0,
    y: u32 = 0,
    width: u32 = 0,
    page: u32 = 0,
    conv: u32 = 0,
    scratch: u32 = 0, // 1 when the operator is on its page's scratch list
    bypass: u32 = 0,
    hide: u32 = 0,
    anim_count_old: u32 = 0, // versions 5 and 6 store a count and no records
    string_count_old: u32 = 0, // version 5 stores a count and reads no strings
    blob_size: u32 = 0,
    name: Str = .{},
    links: []Str = &.{},
    words: []u32 = &.{},
    strings: []Str = &.{},
    old_string: []u32 = &.{}, // versions below 6: 32 words when the convention has a string
    splines: []Str = &.{},
    anims: []Anim = &.{},
    blob: []u8 = &.{}, // padded to whole words, as stored

    pub fn clone(s: Op, a: Alloc) Refused!Op {
        var o = s;
        o.name = .{};
        o.links = &.{};
        o.words = &.{};
        o.strings = &.{};
        o.old_string = &.{};
        o.splines = &.{};
        o.anims = &.{};
        o.blob = &.{};
        errdefer o.free(a);
        o.name = try s.name.clone(a);
        o.links = try cloneStrs(a, s.links);
        o.words = a.dupe(u32, s.words) catch return msg.oom("an operator");
        o.strings = try cloneStrs(a, s.strings);
        o.old_string = a.dupe(u32, s.old_string) catch return msg.oom("an operator");
        o.splines = try cloneStrs(a, s.splines);
        const an = a.alloc(Anim, s.anims.len) catch return msg.oom("an operator");
        for (an) |*x| x.* = .{};
        o.anims = an;
        for (s.anims, 0..) |x, i| o.anims[i] = try x.clone(a);
        o.blob = a.dupe(u8, s.blob) catch return msg.oom("an operator");
        return o;
    }

    pub fn free(s: *Op, a: Alloc) void {
        s.name.free(a);
        freeStrs(a, s.links);
        if (s.words.len != 0) a.free(s.words);
        freeStrs(a, s.strings);
        if (s.old_string.len != 0) a.free(s.old_string);
        freeStrs(a, s.splines);
        for (s.anims) |*x| x.free(a);
        if (s.anims.len != 0) a.free(s.anims);
        if (s.blob.len != 0) a.free(s.blob);
        s.* = .{};
    }

    pub fn eql(x: Op, y: Op) bool {
        if (x.class != y.class or x.word1 != y.word1 or x.x != y.x or x.y != y.y or x.width != y.width or x.page != y.page or
            x.conv != y.conv or x.scratch != y.scratch or x.bypass != y.bypass or x.hide != y.hide or
            x.anim_count_old != y.anim_count_old or x.string_count_old != y.string_count_old or x.blob_size != y.blob_size) return false;
        if (!x.name.eql(y.name) or !eqlStrs(x.links, y.links) or !eqlStrs(x.strings, y.strings) or !eqlStrs(x.splines, y.splines)) return false;
        if (!std.mem.eql(u32, x.words, y.words) or !std.mem.eql(u32, x.old_string, y.old_string) or !std.mem.eql(u8, x.blob, y.blob)) return false;
        if (x.anims.len != y.anims.len) return false;
        for (x.anims, y.anims) |p, q| if (!p.eql(q)) return false;
        return true;
    }
};

pub fn convData(conv: u32) u32 {
    return conv & 0xff;
}
pub fn convInputs(conv: u32) u32 {
    return (conv >> 8) & 15;
}
pub fn convLinks(conv: u32) u32 {
    return (conv >> 12) & 15;
}
pub fn convStrings(conv: u32) u32 {
    return (conv >> 16) & 7;
}
/// The reader's own workaround: files older than version 12 used four bits for the splines.
pub fn convSplines(conv: u32, version: u32) u32 {
    return if (version < 12) (conv >> 20) & 15 else (conv >> 20) & 7;
}

pub const Channel = struct {
    head: [2]u32 = .{ 0, 0 }, // keys, 0
    keys: []u32 = &.{}, // time and value of every key
};

pub const Spline = struct {
    head: [4]u32 = [_]u32{0} ** 4, // kind, channels, interpolation, 0
    name: Str = .{},
    channels: []Channel = &.{},

    pub fn clone(s: Spline, a: Alloc) Refused!Spline {
        var o = s;
        o.name = .{};
        o.channels = &.{};
        errdefer o.free(a);
        o.name = try s.name.clone(a);
        const ch = a.alloc(Channel, s.channels.len) catch return msg.oom("a spline");
        for (ch) |*c| c.* = .{};
        o.channels = ch;
        for (s.channels, 0..) |c, i| {
            o.channels[i].head = c.head;
            o.channels[i].keys = a.dupe(u32, c.keys) catch return msg.oom("a spline");
        }
        return o;
    }
    pub fn free(s: *Spline, a: Alloc) void {
        s.name.free(a);
        for (s.channels) |c| if (c.keys.len != 0) a.free(c.keys);
        if (s.channels.len != 0) a.free(s.channels);
        s.* = .{};
    }
    pub fn eql(x: Spline, y: Spline) bool {
        if (!std.mem.eql(u32, &x.head, &y.head) or !x.name.eql(y.name) or x.channels.len != y.channels.len) return false;
        for (x.channels, y.channels) |p, q| if (!std.mem.eql(u32, &p.head, &q.head) or !std.mem.eql(u32, p.keys, q.keys)) return false;
        return true;
    }
};

pub const Page = struct {
    /// Versions 3 and later: the count of the page's shown operators, scroll x, scroll y, fake owner, owner count,
    /// has a scratch list, shows the scratch list, tree level and button. Older versions use the first four.
    head: [8]u32 = [_]u32{0} ** 8,
    /// The first word is the count of the operators on the list the page shows. It is written from the
    /// operators unless the file itself held another number, which is then kept as read.
    count_as_read: ?u32 = null,
    name: Str = .{},
    owner: Str = .{},
    next_owner: Str = .{},
    splines: []Spline = &.{},

    pub fn showsScratch(p: Page) bool {
        return p.head[5] != 0 and p.head[6] != 0;
    }

    pub fn clone(s: Page, a: Alloc) Refused!Page {
        var o = s;
        o.name = .{};
        o.owner = .{};
        o.next_owner = .{};
        o.splines = &.{};
        errdefer o.free(a);
        o.name = try s.name.clone(a);
        o.owner = try s.owner.clone(a);
        o.next_owner = try s.next_owner.clone(a);
        const sp = a.alloc(Spline, s.splines.len) catch return msg.oom("a page");
        for (sp) |*x| x.* = .{};
        o.splines = sp;
        for (s.splines, 0..) |x, i| o.splines[i] = try x.clone(a);
        return o;
    }
    pub fn free(s: *Page, a: Alloc) void {
        s.name.free(a);
        s.owner.free(a);
        s.next_owner.free(a);
        for (s.splines) |*x| x.free(a);
        if (s.splines.len != 0) a.free(s.splines);
        s.* = .{};
    }
    pub fn eql(x: Page, y: Page) bool {
        if (!std.mem.eql(u32, &x.head, &y.head) or x.count_as_read != y.count_as_read) return false;
        if (!x.name.eql(y.name) or !x.owner.eql(y.owner) or !x.next_owner.eql(y.next_owner) or x.splines.len != y.splines.len) return false;
        for (x.splines, y.splines) |p, q| if (!p.eql(q)) return false;
        return true;
    }
};

pub const Target = union(enum) {
    none, // -1 in the file
    id: u32, // an operator of this document
    index_as_read: u32, // an index the file held that names no operator: kept
};

pub const Event = struct {
    target: Target = .none,
    a: [11]u32 = [_]u32{0} ** 11, // start, end, select, velocity, modulation, line, select; from version 2: mark, colour, disabled, 0
    name: Str = .{},
    b: [9]u32 = [_]u32{0} ** 9, // version 8: scale, rotate, translate
    spline: Str = .{}, // version 10
    c: [3]u32 = [_]u32{0} ** 3, // version 13: start and end interval; version 14: flags

    pub fn free(s: *Event, a: Alloc) void {
        s.name.free(a);
        s.spline.free(a);
    }
};


/// What makes a document stereo. There are three ways and nothing else (Daniel Campos Ramos, 10 and 11 November
/// 2026): a picture whose relief gives each eye its picture; two procedures, one for each eye; a stereo
/// photograph as the source, whose two eyes are the targets of two procedures.
pub const StereoKind = enum(u32) { none = 0, relief = 1, pair = 2, photograph = 3 };

/// The document's stereo values. A document that is not stereo has none, and its file is as werkkzeug3 writes it.
/// In the file they are a part of their own after everything werkkzeug3 reads (see `stereo_mark`).
pub const Stereo = struct {
    kind: StereoKind = .none,
    /// relief: the operator that is the picture. pair and photograph: the left eye's procedure. 0: not named.
    first: u32 = 0,
    /// relief: the operator whose picture is the relief (unless `luma`). pair and photograph: the right eye's.
    second: u32 = 0,
    /// relief: the relief is the picture's own brightness.
    luma: bool = false,
    /// relief: a picture that does not tile has the same columns cut from both sides of both eyes.
    edge_cut: bool = false,
    /// relief: pixels behind and in front of the surface for an eye 1920 wide, then the heights (0 to 255) that
    /// are the deepest point, the surface and the highest point. The start is the stereo texture module's own
    /// (ORDER 503b): 10 behind, nothing in front, black the deepest, white the surface.
    depth: [5]f32 = .{ 10, 0, 0, 255, 255 },
    /// photograph: the stereo photograph's file, as the person named it.
    source: []u8 = &.{},

    pub fn free(s: *Stereo, a: Alloc) void {
        if (s.source.len != 0) a.free(s.source);
        s.* = .{};
    }
    pub fn clone(s: Stereo, a: Alloc) Refused!Stereo {
        var c = s;
        c.source = if (s.source.len != 0) (a.dupe(u8, s.source) catch return msg.oom("the file")) else &.{};
        return c;
    }
    pub fn eql(x: Stereo, y: Stereo) bool {
        return x.kind == y.kind and x.first == y.first and x.second == y.second and x.luma == y.luma and x.edge_cut == y.edge_cut and
            std.mem.eql(u8, std.mem.asBytes(&x.depth), std.mem.asBytes(&y.depth)) and std.mem.eql(u8, x.source, y.source);
    }
};

/// The stereo part of a file: "SWZS", its version, the length of what follows in bytes, the values, the
/// checksum of the values (FNV-1a), the length of the whole part, "SZWS". It stands after the last byte
/// werkkzeug3 reads; werkkzeug3 never looks there, and a file it saves has no such part.
pub const stereo_mark: u32 = 0x535a5753; // "SWZS"
pub const stereo_mark_end: u32 = 0x53575a53; // "SZWS"
pub const stereo_version: u32 = 1;
pub const source_max = 4096;

fn fnv1a(b: []const u8) u32 {
    var h: u32 = 0x811c9dc5;
    for (b) |c| h = (h ^ c) *% 0x01000193;
    return h;
}

/// The document's own values that werkkzeug3 does not have: "SWZD", the form's version, the bits of a channel,
/// the length of the whole part, "DZWS": five 32-bit words, least significant byte first. It stands after
/// everything werkkzeug3 reads and before the stereo part; a document of 8 bits has none, so its file is the old one.
pub const depth_mark: u32 = 0x445a5753; // "SWZD"
pub const depth_mark_end: u32 = 0x53575a44; // "DZWS"
pub const depth_version: u32 = 1;

fn takeDepth(d: *Doc, a: Alloc) Refused!void {
    const t = d.tail;
    if (t.len < 20 or std.mem.readInt(u32, t[t.len - 4 ..][0..4], .little) != depth_mark_end) return;
    if (std.mem.readInt(u32, t[t.len - 8 ..][0..4], .little) != 20) return;
    const c = t[t.len - 20 ..];
    if (std.mem.readInt(u32, c[0..4], .little) != depth_mark) return;
    const v = std.mem.readInt(u32, c[4..8], .little);
    if (v != depth_version) return msg.refuse("the file's picture depth is written in form {d}; this program reads form {d}", .{ v, depth_version });
    const bits = std.mem.readInt(u32, c[8..12], .little);
    if (bits != 8 and bits != 16) return msg.refuse("the file says its pictures have {d} bits a channel; this program gives 8 or 16", .{bits});
    const rest = a.dupe(u8, t[0 .. t.len - 20]) catch return msg.oom("the rest of the file");
    a.free(d.tail);
    d.tail = if (rest.len == 0) blk: {
        a.free(rest);
        break :blk &.{};
    } else rest;
    d.bits = @intCast(bits);
}

fn putDepth(d: *const Doc, out: *std.ArrayList(u8), a: Alloc) Refused!void {
    if (d.bits == 8) return;
    var c: [20]u8 = undefined;
    std.mem.writeInt(u32, c[0..4], depth_mark, .little);
    std.mem.writeInt(u32, c[4..8], depth_version, .little);
    std.mem.writeInt(u32, c[8..12], d.bits, .little);
    std.mem.writeInt(u32, c[12..16], 20, .little);
    std.mem.writeInt(u32, c[16..20], depth_mark_end, .little);
    out.appendSlice(a, &c) catch return msg.oom("the file");
}

/// Take the stereo part off the end of what follows the document, when there is one.
fn takeStereo(d: *Doc, a: Alloc) Refused!void {
    const t = d.tail;
    if (t.len < 24 or std.mem.readInt(u32, t[t.len - 4 ..][0..4], .little) != stereo_mark_end) return;
    const total: usize = std.mem.readInt(u32, t[t.len - 8 ..][0..4], .little);
    if (total < 24 or total > t.len or total % 4 != 0) return;
    const c = t[t.len - total ..];
    if (std.mem.readInt(u32, c[0..4], .little) != stereo_mark) return;
    const v = std.mem.readInt(u32, c[4..8], .little);
    if (v != stereo_version) return msg.refuse("the file's stereo values are written in form {d}; this program reads form {d}", .{ v, stereo_version });
    const n: usize = std.mem.readInt(u32, c[8..12], .little);
    if (n != total - 24 or n < 40) return msg.refuse("the file's stereo values are damaged", .{});
    const p = c[12 .. 12 + n];
    if (std.mem.readInt(u32, c[12 + n ..][0..4], .little) != fnv1a(p)) return msg.refuse("the file's stereo values are damaged", .{});
    const W = struct {
        fn at(b: []const u8, k: usize) u32 {
            return std.mem.readInt(u32, b[4 * k ..][0..4], .little);
        }
    };
    const kind = W.at(p, 0);
    const src_len: usize = W.at(p, 9);
    if (kind < 1 or kind > 3 or src_len > source_max or 40 + (src_len + 3) / 4 * 4 != n)
        return msg.refuse("the file's stereo values are damaged", .{});
    var st: Stereo = .{ .kind = @enumFromInt(kind) };
    inline for (.{ 1, 2 }, .{ "first", "second" }) |k, f| {
        const i = W.at(p, k);
        @field(st, f) = if (i < d.ops.items.len) d.ops.items[i].id else 0;
    }
    st.luma = W.at(p, 3) & 1 != 0;
    st.edge_cut = W.at(p, 3) & 2 != 0;
    st.depth = .{ @bitCast(W.at(p, 4)), @bitCast(W.at(p, 5)), @floatFromInt(W.at(p, 6) & 0xff), @floatFromInt(W.at(p, 7) & 0xff), @floatFromInt(W.at(p, 8) & 0xff) };
    if (!std.math.isFinite(st.depth[0]) or !std.math.isFinite(st.depth[1])) return msg.refuse("the file's stereo values are damaged", .{});
    if (src_len != 0) st.source = a.dupe(u8, p[40 .. 40 + src_len]) catch return msg.oom("the file");
    errdefer st.free(a);
    const rest = a.dupe(u8, t[0 .. t.len - total]) catch return msg.oom("the rest of the file");
    a.free(d.tail);
    d.tail = if (rest.len == 0) blk: {
        a.free(rest);
        break :blk &.{};
    } else rest;
    d.stereo = st;
}

/// The stereo part as bytes; nothing for a document that is not stereo.
fn putStereo(d: *const Doc, out: *std.ArrayList(u8), a: Alloc) Refused!void {
    const st = d.stereo;
    if (st.kind == .none) return;
    const n = 40 + (st.source.len + 3) / 4 * 4;
    const start = out.items.len;
    out.resize(a, start + 24 + n) catch return msg.oom("the file");
    const c = out.items[start..];
    @memset(c, 0);
    const P = struct {
        fn put(b: []u8, k: usize, v: u32) void {
            std.mem.writeInt(u32, b[4 * k ..][0..4], v, .little);
        }
    };
    P.put(c, 0, stereo_mark);
    P.put(c, 1, stereo_version);
    P.put(c, 2, @intCast(n));
    const p = c[12 .. 12 + n];
    P.put(p, 0, @intFromEnum(st.kind));
    P.put(p, 1, if (d.indexOfId(st.first)) |i| @intCast(i) else 0xffffffff);
    P.put(p, 2, if (d.indexOfId(st.second)) |i| @intCast(i) else 0xffffffff);
    P.put(p, 3, @as(u32, @intFromBool(st.luma)) | (@as(u32, @intFromBool(st.edge_cut)) << 1));
    P.put(p, 4, @bitCast(st.depth[0]));
    P.put(p, 5, @bitCast(st.depth[1]));
    P.put(p, 6, @intFromFloat(st.depth[2]));
    P.put(p, 7, @intFromFloat(st.depth[3]));
    P.put(p, 8, @intFromFloat(st.depth[4]));
    P.put(p, 9, @intCast(st.source.len));
    @memcpy(p[40 .. 40 + st.source.len], st.source);
    P.put(c, 3 + n / 4, fnv1a(p));
    P.put(c, 4 + n / 4, @intCast(24 + n));
    P.put(c, 5 + n / 4, stereo_mark_end);
}

/// What a document keeps about a font one of its Text operators names: enough to find the same font on another
/// machine, to tell another version of it apart, and to say whose work it is when it is missing. The values are
/// the font's own (its name tables, its file); nothing is fetched.
pub const FontRec = struct {
    pub const field_count = 11;
    pub const names = [field_count][]const u8{ "key", "family", "style", "version", "postscript", "sha256", "licence", "file", "designer", "copyright", "licence_url" };
    /// key: the name the Text operator holds (family/style). postscript: the font's PostScript name (OpenType
    /// name ID 6). sha256: of the font file, in hexadecimal. licence: the licence class read from the font's own
    /// licence text (name ID 13). file: the font file's own name, without its folder. designer, copyright and
    /// licence_url: name IDs 9, 0 and 14.
    f: [field_count][]u8 = [_][]u8{&.{}} ** field_count,

    pub fn get(r: *const FontRec, comptime name: []const u8) []const u8 {
        inline for (names, 0..) |n, i| if (comptime std.mem.eql(u8, n, name)) return r.f[i];
        @compileError("no font record field " ++ name);
    }
    pub fn set(r: *FontRec, a: Alloc, comptime name: []const u8, v: []const u8) Refused!void {
        inline for (names, 0..) |n, i| {
            if (comptime std.mem.eql(u8, n, name)) {
                const c = a.dupe(u8, v) catch return msg.oom("the file");
                if (r.f[i].len != 0) a.free(r.f[i]);
                r.f[i] = c;
                return;
            }
        }
        @compileError("no font record field " ++ name);
    }
    pub fn free(r: *FontRec, a: Alloc) void {
        for (&r.f) |*x| {
            if (x.len != 0) a.free(x.*);
            x.* = &.{};
        }
    }
    pub fn clone(r: FontRec, a: Alloc) Refused!FontRec {
        var c: FontRec = .{};
        errdefer c.free(a);
        for (r.f, 0..) |x, i| c.f[i] = if (x.len != 0) (a.dupe(u8, x) catch return msg.oom("the file")) else &.{};
        return c;
    }
};

/// The fonts part of a file: "SWZF", the form's version, the number of fonts, then for each font its eleven
/// values (each a length and its bytes, padded to whole words), the length of the whole part, "FZWS". Like the
/// depth and the stereo parts it stands after everything werkkzeug3 reads, before them; a document whose Text
/// operators name no font of the font index has none, so its file is the old one.
pub const fonts_mark: u32 = 0x465a5753; // "SWZF"
pub const fonts_mark_end: u32 = 0x53575a46; // "FZWS"
pub const fonts_version: u32 = 1;
pub const fonts_max = 256;
pub const font_value_max = 2048;

fn takeFonts(d: *Doc, a: Alloc) Refused!void {
    const t = d.tail;
    if (t.len < 20 or std.mem.readInt(u32, t[t.len - 4 ..][0..4], .little) != fonts_mark_end) return;
    const total: usize = std.mem.readInt(u32, t[t.len - 8 ..][0..4], .little);
    if (total < 20 or total > t.len or total % 4 != 0) return;
    const c = t[t.len - total ..];
    if (std.mem.readInt(u32, c[0..4], .little) != fonts_mark) return;
    const v = std.mem.readInt(u32, c[4..8], .little);
    if (v != fonts_version) return msg.refuse("the file's fonts are written in form {d}; this program reads form {d}", .{ v, fonts_version });
    const count = std.mem.readInt(u32, c[8..12], .little);
    if (count > fonts_max) return msg.refuse("{d} fonts are named; a document holds at most {d}", .{ count, fonts_max });
    var p: usize = 12;
    const end = total - 8;
    for (0..count) |_| {
        var r: FontRec = .{};
        errdefer r.free(a);
        for (0..FontRec.field_count) |k| {
            if (p + 4 > end) return msg.refuse("the file's fonts part is damaged: its values do not fill it as its length says", .{});
            const n: usize = std.mem.readInt(u32, c[p..][0..4], .little);
            p += 4;
            const padded = (n + 3) / 4 * 4;
            if (n > font_value_max or p + padded > end) return msg.refuse("the file's fonts part is damaged: its values do not fill it as its length says", .{});
            if (n != 0) r.f[k] = a.dupe(u8, c[p .. p + n]) catch return msg.oom("the file");
            p += padded;
        }
        d.fonts.append(a, r) catch return msg.oom("the file");
    }
    if (p != end) return msg.refuse("the file's fonts part is damaged: its values do not fill it as its length says", .{});
    const rest = a.dupe(u8, t[0 .. t.len - total]) catch return msg.oom("the rest of the file");
    a.free(d.tail);
    d.tail = if (rest.len == 0) blk: {
        a.free(rest);
        break :blk &.{};
    } else rest;
}

fn putFonts(d: *const Doc, out: *std.ArrayList(u8), a: Alloc) Refused!void {
    if (d.fonts.items.len == 0) return;
    const start = out.items.len;
    var w: [4]u8 = undefined;
    const P = struct {
        fn word(o: *std.ArrayList(u8), al: Alloc, b: *[4]u8, v: u32) Refused!void {
            std.mem.writeInt(u32, b, v, .little);
            o.appendSlice(al, b) catch return msg.oom("the file");
        }
    };
    try P.word(out, a, &w, fonts_mark);
    try P.word(out, a, &w, fonts_version);
    try P.word(out, a, &w, @intCast(d.fonts.items.len));
    for (d.fonts.items) |r| {
        for (r.f) |x| {
            try P.word(out, a, &w, @intCast(x.len));
            out.appendSlice(a, x) catch return msg.oom("the file");
            const pad = (4 - x.len % 4) % 4;
            out.appendNTimes(a, 0, pad) catch return msg.oom("the file");
        }
    }
    try P.word(out, a, &w, @intCast(out.items.len - start + 8));
    try P.word(out, a, &w, fonts_mark_end);
}

pub const Doc = struct {
    a: Alloc,
    outer_nova: bool = false,
    nova_version: u32 = 1,
    version: u32 = 14,
    old_anim_count: u32 = 0, // the header's fourth word
    reserved: [4]u32 = [_]u32{0} ** 4,
    pages: std.ArrayList(Page) = .empty,
    ops: std.ArrayList(Op) = .empty,
    events: std.ArrayList(Event) = .empty,
    old_anims: []u32 = &.{}, // versions below 7
    demo: [16]u32 = [_]u32{0} ** 16, // version 9
    demo_name: Str = .{},
    song_name: Str = .{},
    sample_name: Str = .{}, // version 11
    /// What follows the document in the file: the nova player's document, or nothing. Kept as read.
    tail: []u8 = &.{},
    /// What makes the document stereo; `.none` for a document as werkkzeug3 knows it.
    stereo: Stereo = .{},
    /// The bits of each channel of the picture the document gives: 8, as werkkzeug3's textures, or 16. In the file
    /// it is a part of its own (see `depth_mark`); a document of 8 bits writes none.
    bits: u8 = 8,
    /// What the document keeps about the fonts its Text operators name (see `FontRec`); in the file a part of its
    /// own (see `fonts_mark`).
    fonts: std.ArrayList(FontRec) = .empty,
    /// The id the next new operator gets. Ids start at 1, so that 0 can stand for "no operator" in every front end.
    next_id: u32 = 1,

    pub fn deinit(d: *Doc) void {
        const a = d.a;
        for (d.pages.items) |*p| p.free(a);
        d.pages.deinit(a);
        for (d.ops.items) |*o| o.free(a);
        d.ops.deinit(a);
        for (d.events.items) |*e| e.free(a);
        d.events.deinit(a);
        if (d.old_anims.len != 0) a.free(d.old_anims);
        d.demo_name.free(a);
        d.song_name.free(a);
        d.sample_name.free(a);
        if (d.tail.len != 0) a.free(d.tail);
        d.stereo.free(a);
        for (d.fonts.items) |*r| r.free(a);
        d.fonts.deinit(a);
        d.* = .{ .a = a };
    }

    pub fn indexOfId(d: *const Doc, id: u32) ?usize {
        for (d.ops.items, 0..) |o, i| if (o.id == id) return i;
        return null;
    }

    /// The number the file's page header holds for this page: its operators on the list it shows.
    pub fn shownCount(d: *const Doc, page: usize) u32 {
        const want: u32 = if (d.version >= 3 and d.pages.items[page].showsScratch()) 1 else 0;
        var n: u32 = 0;
        for (d.ops.items) |o| {
            if (o.page == page and o.scratch == want) n += 1;
        }
        return n;
    }

    /// An empty document of the version werkkzeug3 writes, in the outer form its editor saves.
    pub fn initEmpty(a: Alloc) Doc {
        return .{ .a = a, .outer_nova = true, .version = 14 };
    }
};

// ---- reading ----------------------------------------------------------------------------------------------

const Reader = struct {
    b: []const u8,
    p: usize = 0,
    a: Alloc,

    fn left(r: *const Reader) usize {
        return r.b.len - r.p;
    }
    fn word(r: *Reader, comptime what: []const u8) Refused!u32 {
        if (r.left() < 4) return msg.refuse("the file ends inside " ++ what ++ " (at byte {d})", .{r.p});
        const v = std.mem.readInt(u32, r.b[r.p..][0..4], .little);
        r.p += 4;
        return v;
    }
    fn words(r: *Reader, out: []u32, comptime what: []const u8) Refused!void {
        if (r.left() / 4 < out.len) return msg.refuse("the file ends inside " ++ what ++ " (at byte {d})", .{r.p});
        for (out) |*o| {
            o.* = std.mem.readInt(u32, r.b[r.p..][0..4], .little);
            r.p += 4;
        }
    }
    fn wordsAlloc(r: *Reader, n: usize, comptime what: []const u8) Refused![]u32 {
        if (r.left() / 4 < n) return msg.refuse("the file ends inside " ++ what ++ " (at byte {d}, {d} words wanted)", .{ r.p, n });
        const out = r.a.alloc(u32, n) catch return msg.oom(what);
        errdefer if (n != 0) r.a.free(out);
        try r.words(out, what);
        return out;
    }
    fn str(r: *Reader, comptime what: []const u8) Refused!Str {
        const at = r.p;
        const n = try r.word(what);
        const padded = (@as(usize, n) + 3) / 4 * 4;
        if (padded > r.left()) return msg.refuse("the file ends inside " ++ what ++ ": a string of {d} bytes starts at byte {d}", .{ n, at });
        const s = try Str.makeRaw(r.a, n, r.b[r.p .. r.p + padded]);
        r.p += padded;
        return s;
    }
};

pub fn read(a: Alloc, bytes: []const u8) Refused!Doc {
    var d: Doc = .{ .a = a };
    errdefer d.deinit();
    var r: Reader = .{ .b = bytes, .a = a };

    var first = try r.word("the file's first word");
    if (first == word_nova) {
        d.outer_nova = true;
        d.nova_version = try r.word("the outer header");
        if (d.nova_version != 1) return msg.refuse("the outer form says version {d}; werkkzeug3 reads only 1", .{d.nova_version});
        first = try r.word("the outer header");
    }
    if (first != magic_begin) return msg.refuse("this is not a werkkzeug3 project: it starts with neither \"nova\" nor \"<<<<\"", .{});
    const cid = try r.word("the document header");
    if (cid != cid_werkkzeug) return msg.refuse("the chunk is of kind 0x{x:0>8}, a werkkzeug3 document is 0x{x:0>8}", .{ cid, cid_werkkzeug });
    d.version = try r.word("the document header");
    const size = try r.word("the document header");
    const body = r.p;
    if (d.version < version_min or d.version > version_max)
        return msg.refuse("the document is version {d}; werkkzeug3 reads {d} to {d}", .{ d.version, version_min, version_max });
    const end_at = body + @as(usize, size) * 4;
    if (@as(usize, size) > (bytes.len - body) / 4 or end_at + 4 > bytes.len or std.mem.readInt(u32, bytes[end_at..][0..4], .little) != magic_end)
        return msg.refuse("the document says it is {d} words long, and no \">>>>\" stands there", .{size});
    const v = d.version;

    const ec = try r.word("the header");
    const pc = try r.word("the header");
    const oc = try r.word("the header");
    d.old_anim_count = try r.word("the header");
    try r.words(&d.reserved, "the header");
    // every page, operator and event takes at least four words: a count beyond the file is refused before memory is asked for
    if (@as(usize, pc) > bytes.len / 16 or @as(usize, oc) > bytes.len / 16 or @as(usize, ec) > bytes.len / 16)
        return msg.refuse("the header counts {d} pages, {d} operators and {d} events, more than the file can hold", .{ pc, oc, ec });

    d.pages.ensureTotalCapacity(a, pc) catch return msg.oom("the pages");
    for (0..pc) |i| {
        var p: Page = .{};
        errdefer p.free(a);
        if (v >= 3) {
            try r.words(&p.head, "a page");
            p.name = try r.str("a page");
            p.owner = try r.str("a page");
            p.next_owner = try r.str("a page");
        } else {
            try r.words(p.head[0..4], "a page");
            p.name = try r.str("a page");
        }
        _ = i;
        d.pages.appendAssumeCapacity(p);
    }

    d.ops.ensureTotalCapacity(a, oc) catch return msg.oom("the operators");
    for (0..oc) |i| {
        var o: Op = .{ .id = @intCast(i + 1) }; // ids start at 1: 0 never names an operator
        errdefer o.free(a);
        var h: [8]u32 = undefined;
        try r.words(&h, "an operator");
        o.class = h[0];
        o.word1 = h[1];
        o.x = h[2];
        o.y = h[3];
        o.width = h[4];
        o.page = h[5];
        o.conv = h[6];
        o.scratch = h[7];
        if (o.page >= pc) return msg.refuse("operator {d} says it is on page {d}; the file has {d} pages", .{ i, o.page, pc });
        if (o.scratch > 1) return msg.refuse("operator {d} has list number {d}; a page has its own list (0) and a scratch list (1)", .{ i, o.scratch });
        if (o.scratch == 1 and (v < 3 or d.pages.items[o.page].head[5] == 0))
            return msg.refuse("operator {d} is on the scratch list of page {d}, which has none", .{ i, o.page });
        var string_count: u32 = 0;
        var anim_count: u32 = 0;
        if (v >= 5) {
            o.bypass = try r.word("an operator");
            string_count = try r.word("an operator");
            anim_count = try r.word("an operator");
            o.hide = try r.word("an operator");
        }
        if (v >= 12) o.blob_size = try r.word("an operator");
        o.name = try r.str("an operator's name");
        {
            const n = convLinks(o.conv);
            const l = a.alloc(Str, n) catch return msg.oom("an operator");
            for (l) |*x| x.* = .{};
            o.links = l;
            for (0..n) |k| o.links[k] = try r.str("an operator's links");
        }
        o.words = try r.wordsAlloc(convData(o.conv), "an operator's parameters");
        if (v >= 6) {
            if (string_count > r.left() / 4) return msg.refuse("operator {d} counts {d} strings, more than the file can hold", .{ i, string_count });
            const s = a.alloc(Str, string_count) catch return msg.oom("an operator");
            for (s) |*x| x.* = .{};
            o.strings = s;
            for (0..string_count) |k| o.strings[k] = try r.str("an operator's strings");
        } else {
            o.string_count_old = string_count;
            if (o.conv & 0x000f0000 != 0) o.old_string = try r.wordsAlloc(32, "an operator's string");
        }
        {
            const n = convSplines(o.conv, v);
            const s = a.alloc(Str, n) catch return msg.oom("an operator");
            for (s) |*x| x.* = .{};
            o.splines = s;
            for (0..n) |k| o.splines[k] = try r.str("an operator's splines");
        }
        if (v >= 7) {
            if (anim_count > r.left() / 32) return msg.refuse("operator {d} counts {d} animation operators, more than the file can hold", .{ i, anim_count });
            const an = a.alloc(Anim, anim_count) catch return msg.oom("an operator");
            for (an) |*x| x.* = .{};
            o.anims = an;
            for (0..anim_count) |k| {
                const x = &o.anims[k];
                try r.words(&x.head, "an animation operator");
                switch (x.head[5]) {
                    aou_vector => x.extra_n = 4,
                    aou_scalar, aou_color => x.extra_n = 1,
                    aou_ease, aou_timeshift => x.extra_n = 2,
                    aou_name => x.name = try r.str("an animation operator"),
                    else => {},
                }
                try r.words(x.extra[0..x.extra_n], "an animation operator");
            }
        } else o.anim_count_old = anim_count;
        d.ops.appendAssumeCapacity(o);
    }
    d.next_id = oc + 1;

    d.events.ensureTotalCapacity(a, ec) catch return msg.oom("the events");
    for (0..ec) |_| {
        var e: Event = .{};
        errdefer e.free(a);
        const t = try r.word("an event");
        e.target = if (t == 0xffffffff) .none else if (t < oc) .{ .id = t + 1 } else .{ .index_as_read = t };
        try r.words(e.a[0..7], "an event");
        if (v >= 2) try r.words(e.a[7..11], "an event");
        e.name = try r.str("an event");
        if (v >= 8) try r.words(&e.b, "an event");
        if (v >= 10) e.spline = try r.str("an event");
        if (v >= 13) try r.words(e.c[0..2], "an event");
        if (v >= 14) try r.words(e.c[2..3], "an event");
        d.events.appendAssumeCapacity(e);
    }

    if (v < 7) {
        const from = r.p;
        for (0..d.old_anim_count) |_| {
            if (r.left() < 48) return msg.refuse("the file ends inside the old animations", .{});
            r.p += 24;
            const keys = try r.word("the old animations");
            r.p += 20;
            if (@as(usize, keys) > r.left() / 12) return msg.refuse("the file ends inside the old animations", .{});
            r.p += @as(usize, keys) * 12;
        }
        const to = r.p;
        r.p = from;
        d.old_anims = try r.wordsAlloc((to - from) / 4, "the old animations");
    } else {
        for (d.pages.items) |*p| {
            const n = try r.word("a page's splines");
            if (n > r.left() / 16) return msg.refuse("a page counts {d} splines, more than the file can hold", .{n});
            const sp = a.alloc(Spline, n) catch return msg.oom("the splines");
            for (sp) |*x| x.* = .{};
            p.splines = sp;
            for (0..n) |k| {
                const s = &p.splines[k];
                try r.words(&s.head, "a spline");
                s.name = try r.str("a spline");
                const cc = s.head[1];
                if (cc > r.left() / 8) return msg.refuse("a spline counts {d} channels, more than the file can hold", .{cc});
                const ch = a.alloc(Channel, cc) catch return msg.oom("the splines");
                for (ch) |*x| x.* = .{};
                s.channels = ch;
                for (0..cc) |c| {
                    try r.words(&s.channels[c].head, "a spline");
                    const keys = s.channels[c].head[0];
                    if (keys > r.left() / 8) return msg.refuse("a spline counts {d} keys, more than the file can hold", .{keys});
                    s.channels[c].keys = try r.wordsAlloc(@as(usize, keys) * 2, "a spline's keys");
                }
            }
        }
    }

    if (v >= 12) {
        if (try r.word("the binary objects") != blob_mark) return msg.refuse("the mark before the operators' binary objects is missing (at byte {d})", .{r.p - 4});
        for (d.ops.items, 0..) |*o, i| {
            if (o.blob_size == 0) continue;
            const padded = (@as(usize, o.blob_size) + 3) / 4 * 4;
            if (padded > r.left()) return msg.refuse("the file ends inside the binary object of operator {d} ({d} bytes)", .{ i, o.blob_size });
            o.blob = a.dupe(u8, r.b[r.p .. r.p + padded]) catch return msg.oom("a binary object");
            r.p += padded;
        }
        if (try r.word("the binary objects") != blob_mark) return msg.refuse("the mark after the operators' binary objects is missing (at byte {d})", .{r.p - 4});
    }

    if (v >= 9) {
        try r.words(&d.demo, "the demo's settings");
        d.demo_name = try r.str("the demo's settings");
        d.song_name = try r.str("the demo's settings");
        if (v >= 11) d.sample_name = try r.str("the demo's settings");
    }

    if (r.p != end_at) return msg.refuse("the document's parts end at byte {d} and its header says byte {d}", .{ r.p, end_at });
    r.p += 4;
    if (r.p < bytes.len) d.tail = a.dupe(u8, bytes[r.p..]) catch return msg.oom("the rest of the file");
    try takeStereo(&d, a);
    try takeDepth(&d, a);
    try takeFonts(&d, a);

    // the page's count word is written from the operators, unless the file held something else
    for (d.pages.items, 0..) |*p, i| {
        if (p.head[0] != d.shownCount(i)) p.count_as_read = p.head[0];
    }
    return d;
}

// ---- writing ----------------------------------------------------------------------------------------------

const Writer = struct {
    out: std.ArrayList(u8) = .empty,
    a: Alloc,

    fn word(w: *Writer, v: u32) Refused!void {
        var b: [4]u8 = undefined;
        std.mem.writeInt(u32, &b, v, .little);
        w.out.appendSlice(w.a, &b) catch return msg.oom("the file");
    }
    fn words(w: *Writer, v: []const u32) Refused!void {
        w.out.ensureUnusedCapacity(w.a, v.len * 4) catch return msg.oom("the file");
        for (v) |x| {
            var b: [4]u8 = undefined;
            std.mem.writeInt(u32, &b, x, .little);
            w.out.appendSliceAssumeCapacity(&b);
        }
    }
    fn str(w: *Writer, s: Str) Refused!void {
        try w.word(s.len);
        w.out.appendSlice(w.a, s.raw) catch return msg.oom("the file");
    }
};

/// The document as the bytes of a .k file. The caller frees the result with the document's allocator.
pub fn write(d: *const Doc) Refused![]u8 {
    const a = d.a;
    var w: Writer = .{ .a = a };
    errdefer w.out.deinit(a);
    const v = d.version;

    if (d.outer_nova) {
        try w.word(word_nova);
        try w.word(d.nova_version);
    }
    try w.word(magic_begin);
    try w.word(cid_werkkzeug);
    try w.word(v);
    const size_at = w.out.items.len;
    try w.word(0);
    const body = w.out.items.len;

    try w.word(@intCast(d.events.items.len));
    try w.word(@intCast(d.pages.items.len));
    try w.word(@intCast(d.ops.items.len));
    try w.word(d.old_anim_count);
    try w.words(&d.reserved);

    for (d.pages.items, 0..) |p, i| {
        var h = p.head;
        h[0] = p.count_as_read orelse d.shownCount(i);
        if (v >= 3) {
            try w.words(&h);
            try w.str(p.name);
            try w.str(p.owner);
            try w.str(p.next_owner);
        } else {
            try w.words(h[0..4]);
            try w.str(p.name);
        }
    }

    for (d.ops.items) |o| {
        try w.words(&[_]u32{ o.class, o.word1, o.x, o.y, o.width, o.page, o.conv, o.scratch });
        if (v >= 5) {
            try w.word(o.bypass);
            try w.word(if (v >= 6) @intCast(o.strings.len) else o.string_count_old);
            try w.word(if (v >= 7) @intCast(o.anims.len) else o.anim_count_old);
            try w.word(o.hide);
        }
        if (v >= 12) try w.word(o.blob_size);
        try w.str(o.name);
        for (o.links) |s| try w.str(s);
        try w.words(o.words);
        if (v >= 6) {
            for (o.strings) |s| try w.str(s);
        } else try w.words(o.old_string);
        for (o.splines) |s| try w.str(s);
        if (v >= 7) for (o.anims) |x| {
            try w.words(&x.head);
            if (x.name) |n| try w.str(n);
            try w.words(x.extra[0..x.extra_n]);
        };
    }

    // an event names its operator by the operator's place in the file
    for (d.events.items) |e| {
        const t: u32 = switch (e.target) {
            .none => 0xffffffff,
            .id => |id| if (d.indexOfId(id)) |i| @intCast(i) else 0xffffffff,
            .index_as_read => |x| x,
        };
        try w.word(t);
        try w.words(e.a[0..7]);
        if (v >= 2) try w.words(e.a[7..11]);
        try w.str(e.name);
        if (v >= 8) try w.words(&e.b);
        if (v >= 10) try w.str(e.spline);
        if (v >= 13) try w.words(e.c[0..2]);
        if (v >= 14) try w.words(e.c[2..3]);
    }

    if (v < 7) {
        try w.words(d.old_anims);
    } else for (d.pages.items) |p| {
        try w.word(@intCast(p.splines.len));
        for (p.splines) |s| {
            try w.words(&s.head);
            try w.str(s.name);
            for (s.channels) |c| {
                try w.words(&c.head);
                try w.words(c.keys);
            }
        }
    }

    if (v >= 12) {
        try w.word(blob_mark);
        for (d.ops.items) |o| w.out.appendSlice(a, o.blob) catch return msg.oom("the file");
        try w.word(blob_mark);
    }

    if (v >= 9) {
        try w.words(&d.demo);
        try w.str(d.demo_name);
        try w.str(d.song_name);
        if (v >= 11) try w.str(d.sample_name);
    }

    const size_words = (w.out.items.len - body) / 4;
    std.mem.writeInt(u32, w.out.items[size_at..][0..4], @intCast(size_words), .little);
    try w.word(magic_end);
    w.out.appendSlice(a, d.tail) catch return msg.oom("the file");
    try putFonts(d, &w.out, a);
    try putDepth(d, &w.out, a);
    try putStereo(d, &w.out, a);
    return w.out.toOwnedSlice(a) catch return msg.oom("the file");
}

/// What a reader should know about a file that was read and is not as werkkzeug3 would write it today.
/// Returns the number of remarks and writes them, one per line, into `out` (cut when it is full).
pub fn remarks(d: *const Doc, out: []u8) struct { count: usize, len: usize } {
    var n: usize = 0;
    var len: usize = 0;
    const add = struct {
        fn f(o: []u8, l: *usize, comptime fmt: []const u8, args: anytype) void {
            const s = std.fmt.bufPrint(o[l.*..], fmt ++ "\n", args) catch return;
            l.* += s.len;
        }
    }.f;
    for (d.pages.items, 0..) |p, i| {
        if (p.count_as_read) |c| {
            n += 1;
            add(out, &len, "page {d} ({s}): the file counts {d} shown operators and holds {d}; the file's number is kept", .{ i, p.name.text(), c, d.shownCount(i) });
        }
    }
    if (d.stereo.kind != .none) {
        n += 1;
        add(out, &len, "the file is stereo: its stereo values stand after the part werkkzeug3 reads; werkkzeug3 does not look there, and a file it saves has none", .{});
    }
    var dangling: usize = 0;
    for (d.events.items) |e| switch (e.target) {
        .index_as_read => dangling += 1,
        else => {},
    };
    if (dangling != 0) {
        n += 1;
        add(out, &len, "{d} events name an operator number the file does not have; the numbers are kept", .{dangling});
    }
    var padded: usize = 0;
    for (d.ops.items) |o| {
        for (o.name.pad()) |c| if (c != 0) {
            padded += 1;
            break;
        };
    }
    if (padded != 0) {
        n += 1;
        add(out, &len, "{d} operator names are followed by bytes that are not zero; they are kept", .{padded});
    }
    var order_ok = true;
    var last_page: u32 = 0;
    var last_list: u32 = 0;
    for (d.ops.items) |o| {
        if (o.page < last_page or (o.page == last_page and o.scratch < last_list)) order_ok = false;
        last_page = o.page;
        last_list = o.scratch;
    }
    if (!order_ok) {
        n += 1;
        add(out, &len, "the operators are not stored page by page; their order is kept", .{});
    }
    return .{ .count = n, .len = len };
}
