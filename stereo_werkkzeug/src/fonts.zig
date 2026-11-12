//! fonts: which font a Text operator's name stands for on this machine, what a document keeps about a font, and
//! which fonts are drawings.
//!
//! The Text operator draws through the edition's renderer on FreeType and HarfBuzz (fitter/pixels/wzfont.c and
//! wztext2.c, ORDER 508; text/ holds them for the core). That renderer knows fonts through one font index: a
//! table with one line for every face of every font file under the folders it was made from (`wz fontindex`,
//! which is the fitter's own indexer), keyed family/style. This file is the core's side of it:
//!
//!   - which index is read (`useIndex`, or SWZ_FONTINDEX in the environment);
//!   - a font's own words from the index (designer, copyright, licence, the Unicode blocks it covers), its
//!     licence class, and how much of it is drawings rather than letters;
//!   - the record a document keeps beside a font's name (kfile.FontRec): the PostScript name, the file's
//!     SHA-256, the licence class and whose work it is, so that the same document finds the same font elsewhere;
//!   - what happens when it does not: the same file under another name is drawn; another version of the font is
//!     drawn and said; a font that is not there is refused by name, with where it came from and its licence
//!     class, and never drawn with another font in its place unless the person chooses one.
//!
//! werkkzeug3's own Text names a font as Windows did ("arial", "times new roman", or nothing, which is Arial by
//! werkkzeug3's code). Those names resolve as the renderer resolves them: this machine's font of that family,
//! else the free font that fontconfig binds to the name (Liberation Sans for Arial), which the drawing's notes
//! say. That stand-in is the fitter's rule for .kkrieger's texts and is kept as it is.
//!
//! Licence: BSD 2-clause, see ../LICENSE.txt.
const std = @import("std");
const msg = @import("msg.zig");
const kfile = @import("kfile.zig");
const table = @import("table.zig");

const Alloc = std.mem.Allocator;
const Refused = msg.Refused;
const gpa = std.heap.c_allocator;

extern fn swzt_set_index(path: [*:0]const u8) void;
extern fn swzt_set_map(path: [*:0]const u8) void;
extern fn swzt_find(key: [*:0]const u8) c_int;
extern fn swzt_psname(key: [*:0]const u8, out: [*]u8, outlen: c_int, err: [*]u8, errlen: c_int) c_int;
extern fn swzt_chars(key: [*:0]const u8, first: c_int, out: [*]u32, max: c_int, err: [*]u8, errlen: c_int) c_int;
extern fn swzt_glyph_name(key: [*:0]const u8, cp: c_uint, out: [*]u8, outlen: c_int) c_int;
extern fn swzt_glyph_measures(key: [*:0]const u8, cp: c_uint, v: [*]f32, form: *c_int) c_int;
extern fn swzt_block_is_drawing(name: [*]const u8, len: c_int) c_int;
extern fn uc_drawing(cp: c_uint) c_int;
extern fn fi_index(nsrc: c_int, srcs: [*][*:0]u8) c_int;

extern "c" fn fopen(path: [*:0]const u8, mode: [*:0]const u8) ?*anyopaque;
extern "c" fn fclose(f: *anyopaque) c_int;
extern "c" fn fread(p: [*]u8, size: usize, n: usize, f: *anyopaque) usize;
extern "c" fn getenv(name: [*:0]const u8) ?[*:0]const u8;

/// One line of the font index: the columns the indexer writes, as slices of the loaded file.
pub const Row = struct {
    key: []const u8,
    file: []const u8,
    face: u32,
    source: []const u8,
    family: []const u8,
    style: []const u8,
    version: []const u8,
    format: []const u8,
    outlines: []const u8,
    colour: []const u8,
    axes: []const u8,
    glyphs: u32,
    chars: u32,
    cmap: []const u8,
    blocks: []const u8,
    designer: []const u8,
    copyright: []const u8,
    licence: []const u8,
    licence_url: []const u8,
    /// How many of the characters the font maps stand in Unicode blocks of drawings (symbols, dingbats,
    /// pictographs, private use, where icon fonts put their pictures).
    drawings: u32 = 0,

    /// The share of the font's characters that are drawings, 0 to 1.
    pub fn drawingShare(r: *const Row) f32 {
        if (r.chars == 0) return 0;
        return @as(f32, @floatFromInt(@min(r.drawings, r.chars))) / @as(f32, @floatFromInt(r.chars));
    }
    /// A font of drawings: more than half of what it maps is drawings, or its only map is Microsoft's symbol map.
    pub fn isDrawing(r: *const Row) bool {
        return std.mem.eql(u8, r.cmap, "symbol") or (r.chars > 0 and 2 * r.drawings > r.chars);
    }
};

var index_path_buf: [1024]u8 = undefined;
var index_path: []const u8 = "";
var env_done = false;
var bytes: []u8 = &.{};
var rows: []Row = &.{};
var loaded = false;
var load_error_buf: [300]u8 = undefined;
var load_error: []const u8 = "";

const ShaEntry = struct { file: []u8, hex: [64]u8 };
var sha_cache: std.ArrayList(ShaEntry) = .empty;

fn dropLoaded() void {
    if (bytes.len != 0) gpa.free(bytes);
    if (rows.len != 0) gpa.free(rows);
    bytes = &.{};
    rows = &.{};
    loaded = false;
    load_error = "";
    for (sha_cache.items) |e| gpa.free(e.file);
    sha_cache.clearRetainingCapacity();
    if (same_as.len != 0) gpa.free(same_as);
    same_as = &.{};
}

/// Read this font index from now on (a file made by `wz fontindex`); an empty name is no index. Everything
/// kept from the index before is dropped, the fonts the renderer had opened among it, so that a font installed
/// since is found.
pub fn useIndex(path: []const u8) void {
    env_done = true;
    const n = @min(path.len, index_path_buf.len - 1);
    @memcpy(index_path_buf[0..n], path[0..n]);
    index_path_buf[n] = 0;
    index_path = index_path_buf[0..n];
    swzt_set_index(@ptrCast(&index_path_buf));
    dropLoaded();
}

/// The index in use; empty when none was named.
pub fn indexPath() []const u8 {
    fromEnv();
    return index_path;
}

/// The environment's word, taken once, unless a caller named an index already: SWZ_FONTINDEX (the fitter's own
/// name WZ_FONTINDEX is taken too), and SWZ_FONTMAP for a font map of werkkzeug3's names.
pub fn fromEnv() void {
    if (env_done) return;
    env_done = true;
    const e = getenv("SWZ_FONTINDEX") orelse getenv("WZ_FONTINDEX");
    if (e) |p| {
        const s = std.mem.sliceTo(p, 0);
        if (s.len != 0) useIndex(s);
    }
    if (getenv("SWZ_FONTMAP")) |p| swzt_set_map(p);
}

fn readFile(path: []const u8) ?[]u8 {
    var pb: [1100]u8 = undefined;
    const pz = std.fmt.bufPrintZ(&pb, "{s}", .{path}) catch return null;
    const f = fopen(pz.ptr, "rb") orelse return null;
    defer _ = fclose(f);
    var out: std.ArrayList(u8) = .empty;
    var chunk: [65536]u8 = undefined;
    while (true) {
        const n = fread(&chunk, 1, chunk.len, f);
        if (n == 0) break;
        out.appendSlice(gpa, chunk[0..n]) catch {
            out.deinit(gpa);
            return null;
        };
    }
    return out.toOwnedSlice(gpa) catch null;
}

fn drawingsOf(blocks: []const u8, cmap: []const u8, mapped: u32) u32 {
    if (std.mem.eql(u8, cmap, "symbol")) return mapped;
    var n: u32 = 0;
    var it = std.mem.splitScalar(u8, blocks, ';');
    while (it.next()) |b| {
        const colon = std.mem.lastIndexOfScalar(u8, b, ':') orelse continue;
        const count = std.fmt.parseInt(u32, b[colon + 1 ..], 10) catch continue;
        if (swzt_block_is_drawing(b.ptr, @intCast(colon)) != 0) n += count;
    }
    return n;
}

fn load() void {
    if (loaded) return;
    fromEnv();
    loaded = true;
    if (index_path.len == 0) {
        load_error = "no font index is named";
        return;
    }
    bytes = readFile(index_path) orelse {
        load_error = std.fmt.bufPrint(&load_error_buf, "the font index {s} cannot be read", .{index_path}) catch "the font index cannot be read";
        return;
    };
    var count: usize = 0;
    for (bytes) |c| {
        if (c == '\n') count += 1;
    }
    const list = gpa.alloc(Row, count + 1) catch {
        load_error = "no memory for the font index";
        return;
    };
    var n: usize = 0;
    var first = true;
    var lines = std.mem.splitScalar(u8, bytes, '\n');
    while (lines.next()) |line_raw| {
        const line = std.mem.trimEnd(u8, line_raw, "\r");
        if (line.len == 0) continue;
        if (first) {
            first = false;
            if (std.mem.startsWith(u8, line, "key\t")) continue;
        }
        var col: [21][]const u8 = [_][]const u8{""} ** 21;
        var k: usize = 0;
        var it = std.mem.splitScalar(u8, line, '\t');
        while (it.next()) |c| : (k += 1) {
            if (k < col.len) col[k] = c;
        }
        if (k < 7) continue; // not a line of the index
        var r: Row = .{
            .key = col[0],
            .file = col[1],
            .face = std.fmt.parseInt(u32, col[2], 10) catch 0,
            .source = col[3],
            .family = col[4],
            .style = col[5],
            .version = col[6],
            .format = col[7],
            .outlines = col[8],
            .colour = col[9],
            .axes = col[10],
            .glyphs = std.fmt.parseInt(u32, col[12], 10) catch 0,
            .chars = std.fmt.parseInt(u32, col[13], 10) catch 0,
            .cmap = col[14],
            .blocks = col[15],
            .designer = dash(col[16]),
            .copyright = dash(col[17]),
            .licence = dash(col[18]),
            .licence_url = dash(col[19]),
        };
        r.drawings = drawingsOf(r.blocks, r.cmap, r.chars);
        list[n] = r;
        n += 1;
    }
    rows = list[0..n];
    if (n == 0) load_error = std.fmt.bufPrint(&load_error_buf, "the font index {s} holds no font", .{index_path}) catch "the font index holds no font";
}

fn dash(s: []const u8) []const u8 {
    return if (std.mem.eql(u8, s, "-")) "" else s;
}

/// Every face of the index, in the index's order.
pub fn all() []const Row {
    load();
    return rows;
}

/// Why there are no fonts, or "" when the index was read.
pub fn indexError() []const u8 {
    load();
    return load_error;
}

extern "c" fn realpath(path: [*:0]const u8, resolved: [*]u8) ?[*:0]u8;
var same_as: []u32 = &.{};

/// The place of an earlier line of the index that names the same face of the same file (font folders are often
/// reached twice, through a link), or null. A list for a person shows such a font once.
pub fn duplicateOf(i: usize) ?usize {
    load();
    if (@import("builtin").os.tag != .linux) return null;
    if (same_as.len != rows.len) {
        if (same_as.len != 0) gpa.free(same_as);
        same_as = gpa.alloc(u32, rows.len) catch return null;
        const real = gpa.alloc([]u8, rows.len) catch return null;
        defer {
            for (real) |r| if (r.len != 0) gpa.free(r);
            gpa.free(real);
        }
        for (rows, 0..) |r, k| {
            real[k] = &.{};
            same_as[k] = 0xffffffff;
            var pb: [1100]u8 = undefined;
            var rb: [4200]u8 = undefined;
            const pz = std.fmt.bufPrintZ(&pb, "{s}", .{r.file}) catch continue;
            const got = realpath(pz.ptr, &rb) orelse continue;
            real[k] = gpa.dupe(u8, std.mem.sliceTo(got, 0)) catch &.{};
            for (0..k) |j| {
                if (rows[j].face == r.face and real[j].len != 0 and std.mem.eql(u8, real[j], real[k])) {
                    same_as[k] = @intCast(j);
                    break;
                }
            }
        }
    }
    return if (same_as[i] == 0xffffffff) null else same_as[i];
}

pub fn byKey(key: []const u8) ?*const Row {
    load();
    for (rows) |*r| if (std.mem.eql(u8, r.key, key)) return r;
    return null;
}

// ---- licence classes ---------------------------------------------------------------------------------------

/// The licence class a font's own licence text (OpenType name ID 13) and licence address (ID 14) say, by the
/// words the licences themselves use; the classes are the edition's font collection's (ORDER 508,
/// src/fonts/licence.py). A text that asks for personal or non-commercial use only is its own class, and a font
/// that states nothing says so: the class is what the font says, never a guess.
pub fn licenceClass(licence: []const u8, url: []const u8) []const u8 {
    const has = struct {
        fn f(h1: []const u8, h2: []const u8, comptime needles: []const []const u8) bool {
            inline for (needles) |n| {
                if (std.ascii.indexOfIgnoreCase(h1, n) != null or std.ascii.indexOfIgnoreCase(h2, n) != null) return true;
            }
            return false;
        }
    }.f;
    if (licence.len == 0 and url.len == 0) return "not stated in the font";
    if (has(licence, "", &.{ "personal use only", "for personal use", "non-commercial use only", "noncommercial use only", "not for commercial" })) return "personal use only";
    if (has(licence, url, &.{ "SIL Open Font License", "scripts.sil.org/OFL", "openfontlicense.org", "Open Font License" })) return "OFL";
    if (has(licence, url, &.{ "Apache License, Version 2.0", "Apache License Version 2.0", "apache.org/licenses/LICENSE-2.0" })) return "Apache-2.0";
    if (has(licence, url, &.{ "Ubuntu Font Licence", "Ubuntu Font License" })) return "UFL";
    if (has(licence, "", &.{"Bitstream Vera"})) return "Bitstream-Vera";
    if (has(licence, "", &.{ "As a special exception, if you create a document which uses this font", "font exception" })) return "GPL-font-exception";
    if (has(licence, "", &.{"Permission is hereby granted, free of charge, to any person obtaining a copy"})) return "MIT";
    if (has(licence, url, &.{ "CC0", "creativecommons.org/publicdomain/zero" })) return "CC0";
    if (has(licence, "", &.{"public domain"})) return "public-domain";
    return "other (the font's own words)";
}

// ---- a font file's checksum, and the record a document keeps ---------------------------------------------------

/// The SHA-256 of a font file, in hexadecimal; kept for as long as this index is in use.
pub fn sha256Of(file: []const u8) Refused![64]u8 {
    for (sha_cache.items) |e| if (std.mem.eql(u8, e.file, file)) return e.hex;
    var pb: [1100]u8 = undefined;
    const pz = std.fmt.bufPrintZ(&pb, "{s}", .{file}) catch return msg.refuse("the font's name is too long: {s}", .{file});
    const f = fopen(pz.ptr, "rb") orelse return msg.refuse("the font file {s} cannot be read", .{file});
    defer _ = fclose(f);
    var h = std.crypto.hash.sha2.Sha256.init(.{});
    var chunk: [65536]u8 = undefined;
    while (true) {
        const n = fread(&chunk, 1, chunk.len, f);
        if (n == 0) break;
        h.update(chunk[0..n]);
    }
    var d: [32]u8 = undefined;
    h.final(&d);
    const hex = std.fmt.bytesToHex(d, .lower);
    const name = gpa.dupe(u8, file) catch return msg.oom("the drawing");
    sha_cache.append(gpa, .{ .file = name, .hex = hex }) catch {
        gpa.free(name);
        return msg.oom("the drawing");
    };
    return hex;
}

fn baseName(path: []const u8) []const u8 {
    return if (std.mem.lastIndexOfScalar(u8, path, '/')) |i| path[i + 1 ..] else path;
}

pub fn psName(key: []const u8, out: []u8) Refused![]const u8 {
    var kb: [600]u8 = undefined;
    const kz = std.fmt.bufPrintZ(&kb, "{s}", .{key}) catch return msg.refuse("the font's name is too long: {s}", .{key});
    var err: [300]u8 = undefined;
    err[0] = 0;
    if (swzt_psname(kz.ptr, out.ptr, @intCast(out.len), &err, err.len) != 0) return msg.refuse("{s}", .{std.mem.sliceTo(&err, 0)});
    return std.mem.sliceTo(out, 0);
}

/// What a document keeps about the font of this index line.
pub fn recordOf(a: Alloc, r: *const Row) Refused!kfile.FontRec {
    var rec: kfile.FontRec = .{};
    errdefer rec.free(a);
    var ps: [256]u8 = undefined;
    const sha = try sha256Of(r.file);
    try rec.set(a, "key", r.key);
    try rec.set(a, "family", r.family);
    try rec.set(a, "style", r.style);
    try rec.set(a, "version", r.version);
    try rec.set(a, "postscript", try psName(r.key, &ps));
    try rec.set(a, "sha256", &sha);
    try rec.set(a, "licence", licenceClass(r.licence, r.licence_url));
    try rec.set(a, "file", baseName(r.file));
    try rec.set(a, "designer", cut(r.designer));
    try rec.set(a, "copyright", cut(r.copyright));
    try rec.set(a, "licence_url", cut(r.licence_url));
    return rec;
}

fn cut(s: []const u8) []const u8 {
    return s[0..@min(s.len, 400)];
}

/// 1 when the operator is a Text that names a font of the index (version 2: its tenth word says 2).
pub fn isText2(class: u32, words: []const u32) bool {
    return class == table.class_text and words.len > 9 and words[9] == 2;
}

pub fn recordFor(d: *const kfile.Doc, key: []const u8) ?*const kfile.FontRec {
    for (d.fonts.items) |*r| if (std.mem.eql(u8, r.get("key"), key)) return r;
    return null;
}

/// Bring the document's font records in line with its Text operators: a font that is named and has no record
/// gets one when it is on this machine; a record no operator names any more goes. A record that exists is never
/// rewritten here: it says which font the document was made with (`adopt` replaces it on the person's word).
pub fn syncRecords(d: *kfile.Doc) Refused!void {
    const a = d.a;
    var i: usize = d.fonts.items.len;
    while (i > 0) : (i -= 1) {
        const key = d.fonts.items[i - 1].get("key");
        var used = false;
        for (d.ops.items) |o| {
            if (isText2(o.class, o.words) and o.strings.len > 1 and std.mem.eql(u8, o.strings[1].text(), key)) used = true;
        }
        if (!used) {
            var r = d.fonts.orderedRemove(i - 1);
            r.free(a);
        }
    }
    for (d.ops.items) |o| {
        if (!isText2(o.class, o.words) or o.strings.len < 2) continue;
        const key = o.strings[1].text();
        if (key.len == 0 or recordFor(d, key) != null) continue;
        const row = byKey(key) orelse continue;
        if (d.fonts.items.len >= kfile.fonts_max) return msg.refuse("{d} fonts are named; a document holds at most {d}", .{ d.fonts.items.len + 1, kfile.fonts_max });
        var rec = try recordOf(a, row);
        d.fonts.append(a, rec) catch {
            rec.free(a);
            return msg.oom("the file");
        };
    }
}

/// Take this machine's font of that name as the document's from now on (the person's word after "another
/// version is drawn").
pub fn adopt(d: *kfile.Doc, key: []const u8) Refused!void {
    const row = byKey(key) orelse return msg.refuse("the font \"{s}\" is not on this machine", .{key});
    var rec = try recordOf(d.a, row);
    for (d.fonts.items) |*r| {
        if (std.mem.eql(u8, r.get("key"), key)) {
            r.free(d.a);
            r.* = rec;
            return;
        }
    }
    d.fonts.append(d.a, rec) catch {
        rec.free(d.a);
        return msg.oom("the file");
    };
}

// ---- which font draws ---------------------------------------------------------------------------------------

/// The sentence for a font the document was made with and this machine does not have: family, style, PostScript
/// name, file, the first sixteen digits of the file's SHA-256, whose work it is, its licence class. A front end
/// knows the case by this sentence's number and offers the person's choices beside it.
pub const missing_template = "the font {s} {s} is not on this machine. The document was made with it: PostScript name {s}, file {s} (SHA-256 {s}), by {s}; its licence class: {s}. Nothing is fetched and no other font is drawn in its place: choose another font for the text, or install this font and look for fonts again";
/// The same for a font the document keeps no record of (a graph that came as text): only its name is known.
pub const missing_unrecorded_template = "the font \"{s}\" is not on this machine, and the document keeps no record of where it came from. Choose another font for the text, or install the font and look for fonts again";

pub const How = enum(u8) {
    /// The font the document names, and (where the document keeps a record) the very file it was made with.
    same = 0,
    /// The file the document was made with, found under another name of this machine's index.
    same_file_other_name = 1,
    /// A font of the same family and style whose file is not the one the document was made with.
    other_version = 2,
};

pub const Resolved = struct {
    /// The index key the renderer is handed.
    key: []const u8,
    how: How = .same,
    row: *const Row,
};

/// A Text is drawn through the font index: without one, nothing says which file a font's name stands for.
pub fn needIndex() Refused!void {
    load();
    if (index_path.len == 0) return msg.refuse("a Text is drawn with a font of this machine, and no font index was named: make one with \"wz fontindex\" and name it with --fonts or SWZ_FONTINDEX (the editor makes its own)", .{});
    if (rows.len == 0) return msg.refuse("a Text is drawn with a font of this machine, and {s}", .{load_error});
}

/// Which font of this machine draws a Text that names `key`, with the document's record of that font when it
/// has one. A font that is not here is refused by name; another font is never drawn in its place.
pub fn resolve(key: []const u8, rec: ?*const kfile.FontRec) Refused!Resolved {
    load();
    if (key.len == 0) return msg.refuse("the Text names no font: choose one (the glyph browser lists this machine's fonts)", .{});
    try needIndex();
    const named = byKey(key);
    const r = rec orelse {
        if (named) |row| return .{ .key = row.key, .row = row };
        return msg.refuse(missing_unrecorded_template, .{key});
    };
    const want_sha = r.get("sha256");
    if (named) |row| {
        if (std.mem.eql(u8, row.family, r.get("family")) or r.get("family").len == 0) {
            const sha = try sha256Of(row.file);
            if (want_sha.len == 0 or std.mem.eql(u8, &sha, want_sha)) return .{ .key = row.key, .row = row };
        }
    }
    // the same family and style under another key: the very file first, then another version
    var other: ?*const Row = null;
    for (rows) |*row| {
        if (!std.ascii.eqlIgnoreCase(row.family, r.get("family")) or !std.ascii.eqlIgnoreCase(row.style, r.get("style"))) continue;
        const sha = sha256Of(row.file) catch continue;
        if (std.mem.eql(u8, &sha, want_sha)) return .{ .key = row.key, .how = if (std.mem.eql(u8, row.key, key)) .same else .same_file_other_name, .row = row };
        if (other == null or std.mem.eql(u8, row.key, key)) other = row;
    }
    if (other) |row| return .{ .key = row.key, .how = .other_version, .row = row };
    return msg.refuse(missing_template, .{
        r.get("family"),                                                   r.get("style"),
        orDash(r.get("postscript")),                                       orDash(r.get("file")),
        want_sha[0..@min(want_sha.len, 16)],                               orDash(if (r.get("designer").len != 0) r.get("designer") else r.get("copyright")),
        orDash(r.get("licence")),
    });
}

fn orDash(s: []const u8) []const u8 {
    return if (s.len == 0) "(not stated)" else s;
}

// ---- a font's characters and a glyph as a seed --------------------------------------------------------------------

/// The characters the font maps, from place `first` on, into `out`; returns how many the font maps in all.
pub fn chars(key: []const u8, first: usize, out: []u32) Refused!usize {
    var kb: [600]u8 = undefined;
    const kz = std.fmt.bufPrintZ(&kb, "{s}", .{key}) catch return msg.refuse("the font's name is too long: {s}", .{key});
    var err: [300]u8 = undefined;
    err[0] = 0;
    const n = swzt_chars(kz.ptr, @intCast(first), out.ptr, @intCast(out.len), &err, err.len);
    if (n < 0) return msg.refuse("{s}", .{std.mem.sliceTo(&err, 0)});
    return @intCast(n);
}

pub fn isDrawingChar(cp: u32) bool {
    return uc_drawing(cp) != 0;
}

pub fn glyphName(key: []const u8, cp: u32, out: []u8) []const u8 {
    var kb: [600]u8 = undefined;
    const kz = std.fmt.bufPrintZ(&kb, "{s}", .{key}) catch return "";
    out[0] = 0;
    _ = swzt_glyph_name(kz.ptr, cp, out.ptr, @intCast(out.len));
    return std.mem.sliceTo(out, 0);
}

fn wordOf(v: f32) u32 {
    return @bitCast(v);
}

/// The twelve parameter words of a Text (version 2) that draws the one glyph of character `cp` white, its ink
/// centred in the picture and `fill` of the picture's side at its longer side (0.75 leaves a margin). `side` is
/// the picture's side in pixels: the text starts two pixels right and down of its position, as werkkzeug3's
/// does. The maths is the fitter's own for a seed (fitter/pixels/p2p.zig, seedText). `form` is the glyph form: 0
/// the richest the font holds, 1 its outline (a shape, white on black: a seed).
pub fn seedWords(key: []const u8, cp: u32, fill: f32, side: f32, form: u32, out: *[12]u32) Refused!void {
    var kb: [600]u8 = undefined;
    const kz = std.fmt.bufPrintZ(&kb, "{s}", .{key}) catch return msg.refuse("the font's name is too long: {s}", .{key});
    var v: [6]f32 = .{ 0, 0, 0, 0, 0, 0 };
    var fm: c_int = 0;
    const rc = swzt_glyph_measures(kz.ptr, cp, &v, &fm);
    if (rc == 1) return msg.refuse("the font \"{s}\" has no glyph for U+{X:0>4}", .{ key, cp });
    if (rc == 2) return msg.refuse("the glyph of U+{X:0>4} in \"{s}\" has no ink: there is nothing to place", .{ cp, key });
    const aspect = @max(v[0], 1e-4); // the ink's width over its height
    var hw: f32 = fill / 2;
    var hh: f32 = fill / 2;
    if (aspect >= 1) hh = hw / aspect else hw = hh * aspect;
    const bh = 2.0 * hh * side;
    const em = bh / @max(v[1], 1e-4);
    const pen0 = (0.5 - hw) * side - v[4] * em;
    const top = (0.5 - hh) * side - v[2] * em;
    out.* = .{
        wordOf((pen0 - 2.0) / side), wordOf((top - 2.0) / side), wordOf(em / side), wordOf(0.0),
        0xffffffff,                  0,                          0,                 wordOf(0.0),
        wordOf(1.0),                 2,                          0,                 form,
    };
}

// ---- the index itself -----------------------------------------------------------------------------------------

/// The folders this machine keeps fonts in, as fontconfig's own configuration names them: the system's, the
/// administrator's, and the person's two. SWZ_FONT_DIRS (folders separated by colons) replaces the list.
pub fn machineFolders(out: *[8][512]u8) usize {
    var n: usize = 0;
    if (getenv("SWZ_FONT_DIRS")) |e| {
        var it = std.mem.splitScalar(u8, std.mem.sliceTo(e, 0), ':');
        while (it.next()) |d| {
            if (d.len == 0 or n == out.len) continue;
            _ = std.fmt.bufPrintZ(&out[n], "{s}", .{d}) catch continue;
            n += 1;
        }
        return n;
    }
    _ = std.fmt.bufPrintZ(&out[n], "/usr/share/fonts", .{}) catch {};
    n += 1;
    _ = std.fmt.bufPrintZ(&out[n], "/usr/local/share/fonts", .{}) catch {};
    n += 1;
    if (getenv("HOME")) |h| {
        const home = std.mem.sliceTo(h, 0);
        if (std.fmt.bufPrintZ(&out[n], "{s}/.local/share/fonts", .{home})) |_| {
            n += 1;
        } else |_| {}
        if (std.fmt.bufPrintZ(&out[n], "{s}/.fonts", .{home})) |_| {
            n += 1;
        } else |_| {}
    }
    return n;
}

/// Write the font index of the given sources (NAME=FOLDER, as the fitter's `p2p fontindex` takes them) to
/// standard output: the fitter's own indexer.
pub fn writeIndex(sources: [][*:0]u8) c_int {
    return fi_index(@intCast(sources.len), sources.ptr);
}
