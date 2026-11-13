//! capi_fonts: the fonts in the core's C interface (include/stereo_werkkzeug.h, "fonts"): the font index in use,
//! its fonts and their characters, a glyph as a seed, and what a document keeps about the fonts it names.
//! Licence: BSD 2-clause, see ../LICENSE.txt.
const std = @import("std");
const msg = @import("msg.zig");
const kfile = @import("kfile.zig");
const graph = @import("graph.zig");
const stg = @import("stg.zig");
const render = @import("render.zig");
const table = @import("table.zig");
const fonts = @import("fonts.zig");
const capi = @import("capi.zig");

const alloc = std.heap.c_allocator;
const Handle = capi.Handle;

pub const Text = extern struct {
    text: [*]const u8,
    len: u32,
    fn of(s: []const u8) Text {
        return .{ .text = s.ptr, .len = @intCast(s.len) };
    }
};

export fn swz_fonts_use_index(path: [*]const u8, len: u32) void {
    fonts.useIndex(path[0..len]);
}

export fn swz_fonts_index(len: *u32) [*]const u8 {
    const p = fonts.indexPath();
    len.* = @intCast(p.len);
    return p.ptr;
}

/// How many faces the index holds; 0 when there is none, and swz_fonts_error says why.
export fn swz_font_count() u32 {
    return @intCast(fonts.all().len);
}

export fn swz_fonts_error(len: *u32) [*]const u8 {
    const e = fonts.indexError();
    len.* = @intCast(e.len);
    return e.ptr;
}

pub const Font = extern struct {
    key: Text,
    family: Text,
    style: Text,
    version: Text,
    source: Text,
    file: Text,
    format: Text,
    colour: Text,
    axes: Text,
    designer: Text,
    copyright: Text,
    licence: Text,
    licence_url: Text,
    licence_class: Text,
    face: u32,
    glyphs: u32,
    chars: u32,
    drawings: u32,
    is_drawing: u32,
    same_as: u32,
};

export fn swz_font(i: u32, out: *Font) c_int {
    const rows = fonts.all();
    if (i >= rows.len) {
        msg.set("there is no font {d}; the font index holds {d}", .{ i, rows.len });
        return 1;
    }
    const r = &rows[i];
    out.* = .{
        .key = Text.of(r.key),
        .family = Text.of(r.family),
        .style = Text.of(r.style),
        .version = Text.of(r.version),
        .source = Text.of(r.source),
        .file = Text.of(r.file),
        .format = Text.of(r.format),
        .colour = Text.of(r.colour),
        .axes = Text.of(r.axes),
        .designer = Text.of(r.designer),
        .copyright = Text.of(r.copyright),
        .licence = Text.of(r.licence),
        .licence_url = Text.of(r.licence_url),
        .licence_class = Text.of(fonts.licenceClass(r.licence, r.licence_url)),
        .face = r.face,
        .glyphs = r.glyphs,
        .chars = r.chars,
        .drawings = r.drawings,
        .is_drawing = @intFromBool(r.isDrawing()),
        .same_as = if (fonts.duplicateOf(i)) |j| @intCast(j) else 0xffffffff,
    };
    return 0;
}

/// The place of the font with this key in the index, or -1.
export fn swz_font_find(key: [*]const u8, len: u32) i64 {
    const rows = fonts.all();
    for (rows, 0..) |r, i| if (std.mem.eql(u8, r.key, key[0..len])) return @intCast(i);
    return -1;
}

fn rowAt(i: u32) msg.Refused!*const fonts.Row {
    const rows = fonts.all();
    if (i >= rows.len) return msg.refuse("there is no font {d}; the font index holds {d}", .{ i, rows.len });
    return &rows[i];
}

/// The characters font i maps, in rising order, from place `first` on, up to `max` of them into `out`. Returns
/// how many the font maps in all, or -1 with a message.
export fn swz_font_chars(i: u32, first: u32, out: [*]u32, max: u32) i64 {
    const r = rowAt(i) catch return -1;
    return @intCast(fonts.chars(r.key, first, out[0..max]) catch return -1);
}

/// 1 when the character is a drawing rather than a letter (Unicode general categories So and Sm, and private
/// use, where icon fonts put their pictures).
export fn swz_char_is_drawing(cp: u32) u32 {
    return @intFromBool(fonts.isDrawingChar(cp));
}

/// The name font i gives the glyph of the character, written into out (at most max bytes); returns its length.
export fn swz_glyph_name(i: u32, cp: u32, out: [*]u8, max: u32) u32 {
    const r = rowAt(i) catch return 0;
    if (max == 0) return 0;
    return @intCast(fonts.glyphName(r.key, cp, out[0..max]).len);
}

/// The graph of a seed: a Flat (black, `side` pixels) and under it a Text that draws the one glyph centred.
fn seedGraph(r: *const fonts.Row, cp: u32, fill: f32, form: u32, side: u32) msg.Refused!graph.Flat {
    var size_code: u32 = 0;
    while ((@as(u32, 1) << @intCast(size_code)) < side and size_code < 13) size_code += 1;
    if ((@as(u32, 1) << @intCast(size_code)) != side or side < 16 or side > 4096)
        return msg.refuse("a seed's picture has a side that is a power of two from 16 to 4096, not {d}", .{side});
    if (!(fill > 0.01 and fill <= 4)) return msg.refuse("a seed fills {d} of the picture's side; it must be above 0.01 and at most 4", .{fill});
    if (form > 5) return msg.refuse("the glyph form is 0 (the richest the font holds) to 5, not {d}", .{form});
    var w: [12]u32 = undefined;
    try fonts.seedWords(r.key, cp, fill, @floatFromInt(side), form, &w);
    var ch: [4]u8 = undefined;
    const cl = std.unicode.utf8Encode(std.math.cast(u21, cp) orelse return msg.refuse("U+{X} is not a character", .{cp}), &ch) catch return msg.refuse("U+{X} is not a character", .{cp});
    var f: graph.Flat = .{ .a = alloc, .owns_words = true };
    errdefer f.deinit();
    const oom = struct {
        fn no() msg.Refused {
            return msg.oom("the graph");
        }
    }.no;
    const fw = alloc.dupe(u32, &[_]u32{ size_code, size_code, 0xff000000 }) catch return oom();
    f.nodes.append(alloc, .{ .class = 0x21, .op = 0xffffffff, .words = fw, .first_input = 0, .input_count = 0 }) catch {
        alloc.free(fw);
        return oom();
    };
    const tw = alloc.dupe(u32, &w) catch return oom();
    f.nodes.append(alloc, .{ .class = table.class_text, .op = 0xffffffff, .words = tw, .first_input = 0, .input_count = 1 }) catch {
        alloc.free(tw);
        return oom();
    };
    const node = &f.nodes.items[1];
    node.strings[0] = alloc.dupe(u8, ch[0..cl]) catch return oom();
    node.strings[1] = alloc.dupe(u8, r.key) catch return oom();
    f.inputs.append(alloc, 0) catch return oom();
    f.top = 1;
    return f;
}

/// The glyph of the character in font i as a picture of side by side pixels (RGBA, one byte each, side * side * 4
/// bytes into rgba), drawn by the Text operator itself, centred, on black: what a seed of it draws. form 0 is the
/// richest form the font holds (its colours), 1 the outline in white.
export fn swz_glyph_picture(i: u32, cp: u32, side: u32, form: u32, rgba: [*]u8) c_int {
    const r = rowAt(i) catch return 1;
    var f = seedGraph(r, cp, 0.8, form, side) catch return 1;
    defer f.deinit();
    var pic = render.draw(alloc, &f, .{ .memory_mb = 64, .seconds = 10 }) catch return 1;
    defer pic.deinit();
    if (pic.w != side or pic.h != side) return 1; // the seed's Flat has the side asked for
    @memcpy(rgba[0 .. @as(usize, side) * side * 4], pic.rgba);
    return 0;
}

/// A seed as the script a procedure is placed from (swz_place_procedure): a black Flat and a Text of the one
/// glyph, centred, its ink `fill` of the picture's side. *bytes is what the Text costs: its twelve words and
/// its strings. The caller frees *script with swz_free.
export fn swz_seed_script(i: u32, cp: u32, fill: f32, form: u32, side: u32, script: *?[*]u8, len: *usize, bytes: *u32) c_int {
    const r = rowAt(i) catch return 1;
    var f = seedGraph(r, cp, fill, form, side) catch return 1;
    defer f.deinit();
    var t: std.ArrayList(u8) = .empty;
    errdefer t.deinit(alloc);
    const oom = struct {
        fn no() c_int {
            msg.set("out of memory for the graph", .{});
            return 1;
        }
    }.no;
    for (f.nodes.items, 0..) |node, k| {
        const cls = table.byId(node.class).?;
        t.print(alloc, "v{d} {s} {s}", .{ k, cls.name, if (k == 0) "-" else "v0" }) catch return oom();
        for (node.words) |w| t.print(alloc, " {x}", .{w}) catch return oom();
        if (node.class == table.class_text) {
            for (node.strings) |st| {
                t.appendSlice(alloc, " s=") catch return oom();
                for (st) |c| t.print(alloc, "{x:0>2}", .{c}) catch return oom();
            }
        }
        t.append(alloc, '\n') catch return oom();
    }
    t.appendSlice(alloc, "out v1\n") catch return oom();
    bytes.* = @intCast(12 * 4 + f.nodes.items[1].strings[0].len + f.nodes.items[1].strings[1].len);
    const owned = t.toOwnedSlice(alloc) catch return oom();
    script.* = owned.ptr;
    len.* = owned.len;
    return 0;
}

// ---- the fonts a document names -------------------------------------------------------------------------------

pub const DocFont = extern struct {
    key: Text,
    family: Text,
    style: Text,
    version: Text,
    postscript: Text,
    sha256: Text,
    licence: Text,
    file: Text,
    designer: Text,
    copyright: Text,
    licence_url: Text,
    /// 0 the font is on this machine as the document names it (and, where the document keeps a record, it is the
    /// very file); 1 the same file under another name of this machine's index; 2 another version of the font
    /// (drawn, and said); 3 the font is not on this machine (refused by name).
    state: u32,
    /// 1 when the document keeps a record of the font (the values above are the record's; otherwise they are
    /// this machine's font's, where there is one).
    recorded: u32,
    /// how many Text operators name it
    uses: u32,
    /// the version of this machine's font, for state 2
    here_version: Text,
};

threadlocal var doc_keys: std.ArrayList([]const u8) = .empty;
threadlocal var doc_uses: std.ArrayList(u32) = .empty;
threadlocal var here_rec: kfile.FontRec = .{};

fn listDocFonts(d: *const kfile.Doc) void {
    doc_keys.clearRetainingCapacity();
    doc_uses.clearRetainingCapacity();
    for (d.ops.items) |o| {
        if (!fonts.isText2(o.class, o.words) or o.strings.len < 2) continue;
        const key = o.strings[1].text();
        var at: ?usize = null;
        for (doc_keys.items, 0..) |k, i| {
            if (std.mem.eql(u8, k, key)) at = i;
        }
        if (at) |i| {
            doc_uses.items[i] += 1;
        } else {
            doc_keys.append(alloc, key) catch return;
            doc_uses.append(alloc, 1) catch return;
        }
    }
}

/// How many fonts the document's Text operators name (each font once).
export fn swz_doc_font_count(h: *Handle) u32 {
    listDocFonts(&h.s.doc);
    return @intCast(doc_keys.items.len);
}

/// Font i of that list: what the document keeps about it, and whether it is on this machine. The texts stay
/// good until the document or the font index changes.
export fn swz_doc_font(h: *Handle, i: u32, out: *DocFont) c_int {
    const d = &h.s.doc;
    listDocFonts(d);
    if (i >= doc_keys.items.len) {
        msg.set("the document names {d} fonts; there is no font {d}", .{ doc_keys.items.len, i });
        return 1;
    }
    const key = doc_keys.items[i];
    const rec = fonts.recordFor(d, key);
    var state: u32 = 3;
    var here_version: []const u8 = "";
    var row: ?*const fonts.Row = null;
    if (fonts.resolve(key, rec)) |got| {
        state = @intFromEnum(got.how);
        here_version = got.row.version;
        row = got.row;
    } else |_| {}
    var shown: *const kfile.FontRec = undefined;
    if (rec) |r| {
        shown = r;
    } else {
        here_rec.free(alloc);
        here_rec = .{};
        if (row) |r| here_rec = fonts.recordOf(alloc, r) catch .{};
        if (here_rec.get("key").len == 0) here_rec.set(alloc, "key", key) catch {};
        shown = &here_rec;
    }
    out.* = .{
        .key = Text.of(key),
        .family = Text.of(shown.get("family")),
        .style = Text.of(shown.get("style")),
        .version = Text.of(shown.get("version")),
        .postscript = Text.of(shown.get("postscript")),
        .sha256 = Text.of(shown.get("sha256")),
        .licence = Text.of(shown.get("licence")),
        .file = Text.of(shown.get("file")),
        .designer = Text.of(shown.get("designer")),
        .copyright = Text.of(shown.get("copyright")),
        .licence_url = Text.of(shown.get("licence_url")),
        .state = state,
        .recorded = @intFromBool(rec != null),
        .uses = doc_uses.items[i],
        .here_version = Text.of(here_version),
    };
    return 0;
}

/// Inside a step: every Text that names the font `from` names the font `to` from now on (the person's "Choose
/// Another Font"). `to` must be a font of this machine's index. *changed is how many operators were changed.
export fn swz_replace_font(h: *Handle, from: [*]const u8, from_len: u32, to: [*]const u8, to_len: u32, changed: *u32) c_int {
    defer h.stale();
    changed.* = 0;
    const d = &h.s.doc;
    if (fonts.byKey(to[0..to_len]) == null) {
        msg.set("the font \"{s}\" is not on this machine", .{to[0..to_len]});
        return 1;
    }
    var ids: std.ArrayList(u32) = .empty;
    defer ids.deinit(alloc);
    for (d.ops.items) |o| {
        if (fonts.isText2(o.class, o.words) and o.strings.len > 1 and std.mem.eql(u8, o.strings[1].text(), from[0..from_len])) ids.append(alloc, o.id) catch {
            msg.set("out of memory for the graph", .{});
            return 1;
        };
    }
    if (ids.items.len == 0) {
        msg.set("no Text of the document names the font \"{s}\"", .{from[0..from_len]});
        return 1;
    }
    for (ids.items) |id| h.s.setString(id, 1, to[0..to_len]) catch return 1;
    changed.* = @intCast(ids.items.len);
    return 0;
}

/// This machine's font of that name becomes the one the document keeps a record of (the person's word where
/// another version of the font is drawn). The record is not a step of the journal: it says which file the
/// document was made with.
export fn swz_take_font(h: *Handle, key: [*]const u8, len: u32) c_int {
    return if (fonts.adopt(&h.s.doc, key[0..len])) |_| 0 else |_| 1;
}

/// Bring the document's font records in line with its Text operators (done by itself before every write).
export fn swz_sync_fonts(h: *Handle) c_int {
    return if (fonts.syncRecords(&h.s.doc)) |_| 0 else |_| 1;
}

/// What the last drawing said beside its picture, one sentence per line (the fonts that drew its texts, a font
/// that stood in for one of werkkzeug3's names, another version of a font than the document was made with).
export fn swz_draw_notes(len: *u32) [*]const u8 {
    const n = render.notes();
    len.* = @intCast(n.len);
    return n.ptr;
}

/// The same notes, language-free: line i is note i's number in the catalogue (swz_catalogue) and, each after a
/// tab, the values that stand in its places. A front end with the catalogue says note i in the person's
/// language from it.
export fn swz_draw_note_records(len: *u32) [*]const u8 {
    const n = render.noteRecords();
    len.* = @intCast(n.len);
    return n.ptr;
}

/// The last note's sentence as the source writes its template, with {s} and {d} for its places.
export fn swz_draw_note_template() [*:0]const u8 {
    return msg.noteTemplateAsWritten();
}

/// The numbers (swz_message_number, or swz_message_inner_number inside "operator 3 of 7 (Text): ...") of the two
/// sentences that say a font is not on this machine: with the document's record of it, and without one.
export fn swz_message_font_missing() u32 {
    return msg.number(fonts.missing_template);
}
export fn swz_message_font_unrecorded() u32 {
    return msg.number(fonts.missing_unrecorded_template);
}
