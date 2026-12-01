//! render: draw a texture's operators with Farbrausch's code (bridge.cpp), within limits.
//!
//! Two limits, both said when they stop a drawing:
//!   memory   the pictures of one drawing may hold so many megabytes at once; every operator's answer is
//!            sized before it is made
//!   time     checked before every operator; `drawApart` draws in a process of its own, where the limit also
//!            ends an operator that is still running, and where a crash of the operator code cannot take
//!            the program that asked (an editor, a partner's server) with it
const std = @import("std");
const builtin = @import("builtin");
const msg = @import("msg.zig");
const graph = @import("graph.zig");
const table = @import("table.zig");
const modern = @import("modern.zig");
const fonts = @import("fonts.zig");

const Alloc = std.mem.Allocator;
const Refused = msg.Refused;

extern fn swzb_init() void;
extern fn swzb_set_limit(bytes: usize) void;
extern fn swzb_live() usize;
extern fn swzb_peak() usize;
extern fn swzb_reset_peak() void;
extern fn swzb_draws(cls: c_int) c_int;
extern fn swzb_apply(cls: c_int, words: [*]const u32, nwords: c_int, nin: c_int, inp: [*]?*anyopaque, out: *?*anyopaque, err: [*]u8, errlen: c_int) c_int;
extern fn swzb_free(p: ?*anyopaque) void;
extern fn swzb_new(xs: c_int, ys: c_int) ?*anyopaque;
extern fn swzb_data(p: ?*anyopaque) [*]u16;
extern fn swzb_width(p: ?*anyopaque) c_int;
extern fn swzb_height(p: ?*anyopaque) c_int;
extern fn swzb_rgba(p: ?*anyopaque, dst: [*]u8) void;
extern fn swzb_said_template() [*:0]const u8;
extern fn swzb_said_count() c_int;
extern fn swzb_said_value(i: c_int) [*:0]const u8;
extern fn swzb_strings(text: [*:0]const u8, font: [*:0]const u8, axes: [*:0]const u8) void;
extern fn swzb_text_notes() [*:0]const u8;
extern fn swzb_text_recs() [*:0]const u8;
extern fn swzb_text_notes_clear() void;
extern fn swzb_hscb_over() c_ulong;
extern fn swzb_hscb_over_clear() void;

// What the last drawing has to say beside its picture: one sentence per line. The font that drew each text
// (and the font that stood in for one of werkkzeug3's names), the form each glyph was drawn in, every character
// a font had no glyph for, another version of a font than the document was made with, and, for a picture of 16
// bits, that a text's edges have 256 levels of coverage. Empty when there is nothing to say.
var notes_buf: [4096]u8 = undefined;
var notes_len: usize = 0;
// The same notes once more, language-free: line i is note i's number in the catalogue (`wz messages`) and its
// values, each after a tab. A front end says note i in the person's language from it; the English line above is
// what a front end without a catalogue shows.
var recs_buf: [6144]u8 = undefined;
var recs_len: usize = 0;

pub fn notes() []const u8 {
    return notes_buf[0..notes_len];
}

pub fn noteRecords() []const u8 {
    return recs_buf[0..recs_len];
}

fn addNote(t: []const u8, number: u32, values: []const []const u8) void {
    // every sentence once
    var it = std.mem.splitScalar(u8, notes_buf[0..notes_len], '\n');
    while (it.next()) |have| if (std.mem.eql(u8, have, t)) return;
    var need: usize = 12;
    for (values) |v| need += v.len + 1;
    if (notes_len + t.len + 1 > notes_buf.len or recs_len + need > recs_buf.len) return;
    @memcpy(notes_buf[notes_len .. notes_len + t.len], t);
    notes_buf[notes_len + t.len] = '\n';
    notes_len += t.len + 1;
    const head = std.fmt.bufPrint(recs_buf[recs_len..], "{d}", .{number}) catch return;
    recs_len += head.len;
    for (values) |v| {
        recs_buf[recs_len] = '\t';
        recs_len += 1;
        for (v) |ch| {
            recs_buf[recs_len] = if (ch == '\t' or ch == '\n') ' ' else ch;
            recs_len += 1;
        }
    }
    recs_buf[recs_len] = '\n';
    recs_len += 1;
}

fn noteLine(comptime fmt: []const u8, args: anytype) void {
    var line: [700]u8 = undefined;
    var rec: msg.Rec = .{};
    const t = msg.note(fmt, args, &line, &rec);
    if (t.len == 0) return;
    var vals: [msg.max_values][]const u8 = undefined;
    for (0..rec.count) |i| vals[i] = rec.value(i);
    addNote(t, rec.number, vals[0..rec.count]);
}

// The sentences the font renderer says (text/, the fitter's wzfont.c and wztext2.c), as it writes their templates:
// kept here so that they are in the catalogue, and so that a sentence the renderer says without being listed is
// seen (it is then said as a plain line, and the tests look for that).
const renderer_templates = [_][]const u8{
    "{s}",
    "the text is drawn with {s}",
    "{s} stands in for {s} (metric-compatible): {s} is not installed on this machine",
    "{s} stands in for {s} (not metric-compatible: its letters are a different width): {s} is not installed on this machine",
    "{s}: the font has no OS/2 table, the line height is taken from hhea",
    "{s}: no glyph for character 0x{s}, the font's missing-glyph shape (.notdef) is drawn as Windows does",
    "{s}: no glyph drawn",
    "{s}: {s} glyph(s) drawn from outlines",
    "{s}: {s} glyph(s) drawn from COLR colour layers, {s} of them version 1 paint graphs",
    "{s}: {s} glyph(s) drawn from SVG glyph documents",
    "{s}: {s} glyph(s) drawn from colour bitmaps (CBDT or sbix)",
    "{s}: {s} glyph(s) drawn from the font's {s} px bitmap strike laid at {s} px",
    "{s}: variable axes set to {s}",
    "{s}: right-to-left runs ordered by UAX #9",
    "{s}: CPAL palette {s}",
    "{s}: no glyph for {s}, the font's missing glyph is drawn",
    "{s}: {s} glyph(s) not drawn; the first is U+{s}, which has no form this renderer draws",
    "{s}: {s} glyph(s) not drawn; the first is U+{s}, whose outline could not be drawn",
    "{s}: {s} glyph(s) not drawn; the first is U+{s}, whose COLR colour layers could not be drawn",
    "{s}: {s} glyph(s) not drawn; the first is U+{s}, whose SVG glyph document could not be drawn",
    "{s}: {s} glyph(s) not drawn; the first is U+{s}, whose colour bitmap (CBDT or sbix) could not be drawn",
    "{s}: {s} glyph(s) not drawn; the first is U+{s}, whose bitmap strike could not be drawn",
    "{s}: SVG glyphs are drawn by plutosvg through FreeType's hooks, which pass no foreground colour: currentColor is black",
};

fn rendererTemplate(i: usize) [*:0]const u8 {
    return switch (i) {
        inline 0...renderer_templates.len - 1 => |k| msg.keepTemplate(renderer_templates[k]),
        else => "",
    };
}

/// One record of the font renderer: its template, then each value after a unit separator.
fn noteFromRenderer(record: []const u8) void {
    var parts = std.mem.splitScalar(u8, record, 0x1f);
    const template = parts.next() orelse return;
    var vals: [msg.max_values][]const u8 = undefined;
    var n: usize = 0;
    while (parts.next()) |v| {
        if (n < vals.len) {
            vals[n] = v;
            n += 1;
        }
    }
    // the sentence in English: the values in the template's places
    var line: [700]u8 = undefined;
    var o: usize = 0;
    var k: usize = 0;
    var i: usize = 0;
    while (i < template.len and o < line.len) {
        if (k < n and std.mem.startsWith(u8, template[i..], "{s}")) {
            const l = @min(vals[k].len, line.len - o);
            @memcpy(line[o .. o + l], vals[k][0..l]);
            o += l;
            k += 1;
            i += 3;
        } else {
            line[o] = template[i];
            o += 1;
            i += 1;
        }
    }
    for (renderer_templates, 0..) |t, ti| {
        if (std.mem.eql(u8, t, template)) {
            msg.noteSaidFrom(rendererTemplate(ti));
            addNote(line[0..o], msg.numberOf(template), vals[0..n]);
            return;
        }
    }
    // a sentence the renderer says and this list does not hold: said as it is, as a plain line
    msg.noteSaidFrom(rendererTemplate(0));
    const whole = [1][]const u8{line[0..o]};
    addNote(line[0..o], msg.numberOf("{s}"), &whole);
}


const timespec = extern struct { sec: i64, nsec: i64 };
extern "c" fn clock_gettime(clock: c_int, ts: *timespec) c_int;

fn now() f64 {
    var ts: timespec = .{ .sec = 0, .nsec = 0 };
    _ = clock_gettime(1, &ts); // CLOCK_MONOTONIC
    return @as(f64, @floatFromInt(ts.sec)) + @as(f64, @floatFromInt(ts.nsec)) / 1e9;
}

pub const TextRule = enum(u8) {
    /// A Text operator is drawn with its font; a font that is not on this machine is refused by name. The default.
    draw = 0,
    /// A Text operator hands its input on unchanged; the picture's note says how many did. The person's choice
    /// for a document whose font is missing, and how the textures were compared before Text was drawn.
    hand_on = 1,
};

pub const Limits = struct {
    memory_mb: u32 = 256,
    seconds: f64 = 30,
    text: TextRule = .draw,
    /// The side, in pixels, of the picture that operators without a size of their own are drawn at (the
    /// modern operators); 0 is 512.
    canvas: u32 = 0,
    /// The bits of each channel of the picture handed out: 8 (as werkkzeug3 writes a texture) or 16.
    bits: u8 = 8,
};

pub const Picture = struct {
    a: Alloc,
    w: u32 = 0,
    h: u32 = 0,
    /// Red, green, blue, alpha for every pixel: one byte each at 8 bits, two bytes each (the low byte first) at 16.
    rgba: []u8 = &.{},
    bits: u8 = 8,
    ops: u32 = 0,
    text_handed_on: u32 = 0,
    seconds: f64 = 0,
    peak_bytes: usize = 0,

    pub fn deinit(p: *Picture) void {
        if (p.rgba.len != 0) p.a.free(p.rgba);
        p.* = .{ .a = p.a };
    }
};

var initialised = false;

/// 1 when this build draws operators of the class.
pub fn draws(class: u32) bool {
    return swzb_draws(@intCast(class)) != 0 or class == table.class_nop or modern.isModern(class);
}

fn className(class: u32) []const u8 {
    return if (table.byId(class)) |c| c.name else "?";
}

/// What one drawing holds while it runs.
const Ctx = struct {
    a: Alloc,
    f: *const graph.Flat,
    lim: Limits,
    t0: f64,
    text_handed_on: u32 = 0,
    texts_drawn: u32 = 0,
};

/// Before a Text operator is drawn: its strings go to the bridge, and for version 2 (a font of the font index)
/// the font the document names is found on this machine, or refused by name. The strings are the caller's to
/// free after the operator ran.
const TextStrings = struct {
    text: [:0]u8,
    font: [:0]u8,
    axes: [:0]u8,
    fn free(t: *const TextStrings, a: Alloc) void {
        a.free(t.text);
        a.free(t.font);
        a.free(t.axes);
    }
};

/// A refusal the fonts said (msg holds it) as the operator's: the font's own sentence travels inside
/// "operator 3 of 7 (Text): ...", with its template and its values, so that a front end knows the case.
fn fontRefusal(i: usize, total: usize) Refused {
    var said: [1024]u8 = undefined;
    const t = msg.text();
    const n = @min(t.len, said.len);
    @memcpy(said[0..n], t[0..n]);
    const tpl = std.mem.sliceTo(msg.templateAsWritten(), 0);
    const r = msg.record().*;
    var vals: [msg.max_values][]const u8 = undefined;
    for (0..r.count) |k| vals[k] = r.value(k);
    return msg.refuseAround("operator {d} of {d} ({s}): {s}", .{ i + 1, total, "Text", said[0..n] }, tpl, vals[0..r.count]);
}

fn textStrings(c: *Ctx, node: graph.Node, i: usize, total: usize) Refused!TextStrings {
    const a = c.a;
    var font: []const u8 = node.strings[1];
    fonts.needIndex() catch return fontRefusal(i, total);
    if (fonts.isText2(node.class, node.words)) {
        var rec: ?*const @import("kfile.zig").FontRec = null;
        for (c.f.fonts) |*r| {
            if (std.mem.eql(u8, r.get("key"), font)) rec = r;
        }
        const got = fonts.resolve(font, rec) catch return fontRefusal(i, total);
        font = got.key;
        if (got.how == .other_version) {
            const made = if (rec) |r| r.get("version") else "";
            if (std.mem.eql(u8, got.row.version, made))
                noteLine("{s} {s}: this machine's font file is not the one the document was made with (both name the version {s}, their checksums differ); it is drawn, and the text may differ. The document's record can take this machine's font", .{ got.row.family, got.row.style, made })
            else
                noteLine("{s} {s}: this machine's font is another version ({s}) than the one the document was made with ({s}); it is drawn, and the text may differ. The document's record can take this machine's font", .{ got.row.family, got.row.style, got.row.version, made });
        }
    }
    const text = a.dupeZ(u8, node.strings[0]) catch return msg.oom("the drawing");
    errdefer a.free(text);
    const fz = a.dupeZ(u8, font) catch return msg.oom("the drawing");
    errdefer a.free(fz);
    const axes = a.dupeZ(u8, node.strings[2]) catch return msg.oom("the drawing");
    return .{ .text = text, .font = fz, .axes = axes };
}

/// The window of the picture a canvas shows, in parts of the picture: the whole picture is 0, 0, 1.
const Win = struct { x: f32 = 0, y: f32 = 0, s: f32 = 1 };
const Drawn = struct { bm: ?*anyopaque, m: usize };

/// Marks the operators `top` is drawn from, itself among them.
fn reachOf(c: *Ctx, top: usize, mark: []bool) void {
    @memset(mark, false);
    mark[top] = true;
    var i = top + 1;
    while (i > 0) {
        i -= 1;
        if (!mark[i]) continue;
        for (c.f.inputsOf(i)) |x| mark[x] = true;
    }
}

/// Draws the operators `top` is drawn from, one after another on the canvas that is set, and hands back the
/// picture of `top` (the caller frees it).
fn runPlain(c: *Ctx, top: usize, mark: []const bool) Refused!?*anyopaque {
    const a = c.a;
    const f = c.f;
    const lim = c.lim;
    const n = top + 1;
    const total = f.nodes.items.len;
    const maps = a.alloc(?*anyopaque, n) catch return msg.oom("the drawing");
    defer a.free(maps);
    @memset(maps, null);
    // An operator that hands its input on has no picture of its own: `owner` is the operator whose picture it
    // shows. `uses` counts who still needs an owner's picture; at zero the picture is freed.
    const owner = a.alloc(u32, n) catch return msg.oom("the drawing");
    defer a.free(owner);
    const uses = a.alloc(u32, n) catch return msg.oom("the drawing");
    defer a.free(uses);
    @memset(uses, 0);
    for (f.nodes.items[0..n], 0..) |node, i| {
        owner[i] = @intCast(i);
        if (!mark[i]) continue;
        const inputs = f.inputsOf(i);
        const hand_on = node.class == table.class_nop or (node.class == table.class_text and lim.text == .hand_on);
        if (hand_on and inputs.len != 1) return msg.refuse("operator {d} ({s}) hands on one input and has {d}", .{ i + 1, className(node.class), inputs.len });
        if (hand_on) owner[i] = owner[inputs[0]];
        for (inputs) |x| uses[owner[x]] += 1;
    }
    uses[owner[top]] += 1;
    defer for (0..n) |i| if (owner[i] == i and maps[i] != null) swzb_free(maps[i]);

    var err: [320]u8 = undefined;
    var ins: [graph.max_inputs]?*anyopaque = undefined;
    for (f.nodes.items[0..n], 0..) |node, i| {
        if (!mark[i]) continue;
        const elapsed = now() - c.t0;
        if (elapsed > lim.seconds)
            return msg.refuse("the drawing was stopped after {d:.1} seconds, before operator {d} of {d} ({s}); the limit is {d:.1} seconds", .{ elapsed, i + 1, total, className(node.class), lim.seconds });
        const inputs = f.inputsOf(i);
        if (inputs.len > ins.len) return msg.refuse("operator {d} ({s}) has {d} inputs; an operator takes at most {d}", .{ i + 1, className(node.class), inputs.len, ins.len });
        for (inputs, 0..) |x, k| ins[k] = maps[owner[x]];
        if (owner[i] != i) {
            if (node.class == table.class_text) c.text_handed_on += 1;
        } else if (modern.isModern(node.class)) {
            var pins: [modern.most_inputs]modern.Picture = undefined;
            if (inputs.len > pins.len) return msg.refuse("operator {d} ({s}) has {d} inputs; an operator takes at most {d}", .{ i + 1, className(node.class), inputs.len, pins.len });
            for (inputs, 0..) |_, k| pins[k] = .{ .data = swzb_data(ins[k]), .w = @intCast(swzb_width(ins[k])), .h = @intCast(swzb_height(ins[k])) };
            const side = modern.canvasSide();
            const o = swzb_new(@intCast(side), @intCast(side)) orelse
                return msg.refuse("operator {d} of {d} ({s}): a picture of {d} by {d} pixels does not fit the memory limit of {d} MB", .{ i + 1, total, className(node.class), side, side, lim.memory_mb });
            if (modern.draw(node.class, node.words, pins[0..inputs.len], .{ .data = swzb_data(o), .w = side, .h = side }, &err)) |len| {
                swzb_free(o);
                return msg.refuse("operator {d} of {d} ({s}): {s}", .{ i + 1, total, className(node.class), err[0..len] });
            }
            maps[i] = o;
        } else {
            err[0] = 0;
            var ts: ?TextStrings = null;
            defer if (ts) |t| t.free(a);
            if (node.class == table.class_text) {
                ts = try textStrings(c, node, i, total);
                swzb_strings(ts.?.text.ptr, ts.?.font.ptr, ts.?.axes.ptr);
                c.texts_drawn += 1;
            }
            const rc = swzb_apply(@intCast(node.class), node.words.ptr, @intCast(@min(node.words.len, 32)), @intCast(inputs.len), &ins, &maps[i], &err, err.len);
            if (ts != null) swzb_strings("", "", "");
            if (rc != 0) {
                maps[i] = null;
                // the bridge's sentence travels with its own template and values, for a front end to translate
                var vals: [4][]const u8 = undefined;
                const nv: usize = @intCast(@min(@max(swzb_said_count(), 0), 4));
                for (0..nv) |k| vals[k] = std.mem.sliceTo(swzb_said_value(@intCast(k)), 0);
                return msg.refuseAround("operator {d} of {d} ({s}): {s}", .{ i + 1, total, className(node.class), std.mem.sliceTo(&err, 0) }, std.mem.sliceTo(swzb_said_template(), 0), vals[0..nv]);
            }
        }
        for (inputs) |x| {
            const o = owner[x];
            uses[o] -= 1;
            if (uses[o] == 0) {
                swzb_free(maps[o]);
                maps[o] = null;
            }
        }
        if (owner[i] == i and uses[i] == 0) { // nobody reads it
            swzb_free(maps[i]);
            maps[i] = null;
        }
    }
    const o = owner[top];
    const bm = maps[o] orelse return msg.refuse("the graph's result was not drawn", .{});
    maps[o] = null;
    return bm;
}

/// The margin, in pixels of a canvas whose pixel is `pxs` parts of the picture wide, that the neighbourhood
/// operators among the marked ones read. An operator that lays whole procedures (Quad, Grid, Stack) among them
/// is refused: `under` names the operator they stand under.
fn marginOf(c: *Ctx, top: usize, mark: []const bool, pxs: f32, under: []const u8) Refused!usize {
    var reach: f32 = 0;
    var any = false;
    for (c.f.nodes.items[0 .. top + 1], 0..) |node, i| {
        if (!mark[i] or !modern.isModern(node.class)) continue;
        if (modern.laysProcedures(node.class) and !(i == top and under.len == 0))
            return msg.refuse("operator {d} ({s}) lays whole procedures, each on its own canvas, and stands {s}; it is a procedure's last operator (a Stack may lay Quads and Grids)", .{ i + 1, className(node.class), if (under.len == 0) "above another operator" else under });
        if (i == top and modern.laysProcedures(node.class)) continue;
        const r = modern.reachOf(node.class, node.words);
        if (r > 0) any = true;
        reach += r; // neighbourhoods chained one after another add up
    }
    return if (any) @as(usize, @intFromFloat(@ceil(reach / pxs))) + 2 else 0;
}

/// Draws operator `top` on a canvas of `side` pixels that shows the window `win` of the picture, as the fitter's
/// own program does (fitter/pixels/p2p.zig, drawCanvas): a Quad's four procedures and a Grid's tiles each on a
/// canvas of their own, a Stack's procedures over the same window, anything else on one canvas with the margin
/// its neighbourhood operators read.
fn drawWindow(c: *Ctx, top: usize, side: usize, win: Win) Refused!Drawn {
    const a = c.a;
    const node = c.f.nodes.items[top];
    const inputs = c.f.inputsOf(top);
    const mark = a.alloc(bool, top + 1) catch return msg.oom("the drawing");
    defer a.free(mark);
    const fside: f32 = @floatFromInt(side);
    const quad = modern.isA(node.class, "Quad");
    const grid = modern.isA(node.class, "Grid");
    var err: [320]u8 = undefined;
    if (quad or grid) {
        var cols: usize = 2;
        var rows: usize = 2;
        if (grid) {
            if (node.words.len < 3) return msg.refuse("operator {d} (Grid) has no columns and rows", .{top + 1});
            cols = node.words[1];
            rows = node.words[2];
        }
        const nt = cols * rows;
        if (cols < 1 or rows < 1 or cols > 8 or rows > 8 or nt > modern.ops.grid.MAXT or inputs.len != nt)
            return msg.refuse("operator {d} ({s}): {d} by {d} tiles take {d} procedures, the graph gives {d}", .{ top + 1, className(node.class), cols, rows, nt, inputs.len });
        const sc: f32 = if (quad) 2.0 else modern.ops.grid.scaleOf(cols, rows);
        // row 508 milestone 4: version 2 draws each tile's procedure with its overlap, through the operator's own rule
        const ov: f32 = if (quad) modern.ops.quad.overlapOf(node.words) else modern.ops.grid.overlapOf(node.words);
        const pxs = modern.ops.grid.tileWindow(win.x, win.y, win.s, 0, 0, cols, rows, sc, ov).pixel(fside);
        var m: usize = 0;
        for (inputs) |x| {
            reachOf(c, x, mark[0 .. x + 1]);
            m = @max(m, try marginOf(c, x, mark[0 .. x + 1], pxs, if (quad) "under a Quad" else "under a Grid"));
        }
        m = (m + 1) & ~@as(usize, 1);
        const cw = side + 2 * m;
        var parts: [modern.most_inputs]?*anyopaque = [_]?*anyopaque{null} ** modern.most_inputs;
        defer for (parts) |p| if (p != null) swzb_free(p);
        var pins: [modern.most_inputs]modern.Picture = undefined;
        for (inputs, 0..) |x, q| {
            const tw = modern.ops.grid.tileWindow(win.x, win.y, win.s, q % cols, q / cols, cols, rows, sc, ov);
            modern.ops.c.cv = .{ .w = cw, .h = cw, .m = m, .wx = tw.x, .wy = tw.y, .ws = tw.s, .maxoct = 99, .wp = tw.wrap, .wcx = tw.cx, .wcy = tw.cy, .ts = tw.ts, .tbx = tw.bx, .tby = tw.by, .tk = tw.k };
            reachOf(c, x, mark[0 .. x + 1]);
            parts[q] = try runPlain(c, x, mark[0 .. x + 1]);
            pins[q] = .{ .data = swzb_data(parts[q]), .w = @intCast(swzb_width(parts[q])), .h = @intCast(swzb_height(parts[q])) };
        }
        modern.ops.c.cv = .{ .w = cw, .h = cw, .m = m, .wx = win.x, .wy = win.y, .ws = win.s, .maxoct = 99 };
        const o = swzb_new(@intCast(cw), @intCast(cw)) orelse
            return msg.refuse("operator {d} ({s}): a picture of {d} by {d} pixels does not fit the memory limit of {d} MB", .{ top + 1, className(node.class), cw, cw, c.lim.memory_mb });
        if (modern.draw(node.class, node.words, pins[0..nt], .{ .data = swzb_data(o), .w = cw, .h = cw }, &err)) |len| {
            swzb_free(o);
            return msg.refuse("operator {d} ({s}): {s}", .{ top + 1, className(node.class), err[0..len] });
        }
        return .{ .bm = o, .m = m };
    }
    if (modern.isA(node.class, "Stack")) {
        if (inputs.len < 2 or inputs.len > modern.ops.stack.MAXL)
            return msg.refuse("operator {d} (Stack) lays two to {d} procedures, the graph gives {d}", .{ top + 1, modern.ops.stack.MAXL, inputs.len });
        var parts: [modern.most_inputs]?*anyopaque = [_]?*anyopaque{null} ** modern.most_inputs;
        defer for (parts) |p| if (p != null) swzb_free(p);
        var pins: [modern.most_inputs]modern.Picture = undefined;
        for (inputs, 0..) |x, q| {
            reachOf(c, x, mark[0 .. x + 1]);
            for (c.f.nodes.items[0 .. x + 1], 0..) |nd, i| {
                if (mark[i] and modern.isA(nd.class, "Stack"))
                    return msg.refuse("operator {d} (Stack): its procedure {d} holds another Stack (operator {d}); one Stack per procedure, its last operator", .{ top + 1, q + 1, i + 1 });
            }
            const d = try drawWindow(c, x, side, win);
            defer swzb_free(d.bm);
            const dw: usize = @intCast(swzb_width(d.bm));
            if (dw != side + 2 * d.m or swzb_height(d.bm) != swzb_width(d.bm))
                return msg.refuse("operator {d} (Stack): its procedure {d} makes a picture of {d} by {d} pixels and the canvas is {d}; an operator of werkkzeug3 under a Stack must make a picture of the canvas's size", .{ top + 1, q + 1, dw, swzb_height(d.bm), side });
            const cp = swzb_new(@intCast(side), @intCast(side)) orelse
                return msg.refuse("operator {d} (Stack): a picture of {d} by {d} pixels does not fit the memory limit of {d} MB", .{ top + 1, side, side, c.lim.memory_mb });
            const src = swzb_data(d.bm);
            const dst = swzb_data(cp);
            for (0..side) |j| {
                const from = ((j + d.m) * dw + d.m) * 4;
                @memcpy(dst[j * side * 4 .. (j + 1) * side * 4], src[from .. from + side * 4]);
            }
            parts[q] = cp;
            pins[q] = .{ .data = dst, .w = side, .h = side };
        }
        modern.ops.c.cv = .{ .w = side, .h = side, .m = 0, .wx = win.x, .wy = win.y, .ws = win.s, .maxoct = 99 };
        const o = swzb_new(@intCast(side), @intCast(side)) orelse
            return msg.refuse("operator {d} (Stack): a picture of {d} by {d} pixels does not fit the memory limit of {d} MB", .{ top + 1, side, side, c.lim.memory_mb });
        if (modern.draw(node.class, node.words, pins[0..inputs.len], .{ .data = swzb_data(o), .w = side, .h = side }, &err)) |len| {
            swzb_free(o);
            return msg.refuse("operator {d} (Stack): {s}", .{ top + 1, err[0..len] });
        }
        return .{ .bm = o, .m = 0 };
    }
    reachOf(c, top, mark);
    var m = try marginOf(c, top, mark, win.s / fside, "");
    m = (m + 1) & ~@as(usize, 1); // even, so a canvas of a power-of-two side stays a multiple of four pixels
    modern.ops.c.cv = .{ .w = side + 2 * m, .h = side + 2 * m, .m = m, .wx = win.x, .wy = win.y, .ws = win.s, .maxoct = 99 };
    return .{ .bm = try runPlain(c, top, mark), .m = m };
}

pub fn draw(a: Alloc, f: *const graph.Flat, lim: Limits) Refused!Picture {
    var deep = try drawDeep(a, f, lim);
    defer deep.deinit();
    var pic: Picture = .{ .a = a, .w = deep.w, .h = deep.h, .bits = lim.bits, .ops = deep.ops, .text_handed_on = deep.text_handed_on, .seconds = deep.seconds, .peak_bytes = deep.peak_bytes };
    const count = @as(usize, pic.w) * pic.h * 4;
    if (lim.bits == 16) {
        // the operators' fifteen bits in sixteen: nothing is narrowed on the way out
        pic.rgba = a.alloc(u8, count * 2) catch return msg.oom("the picture");
        for (deep.px, 0..) |v, i| std.mem.writeInt(u16, pic.rgba[2 * i ..][0..2], widen(v), .little);
    } else {
        pic.rgba = a.alloc(u8, count) catch return msg.oom("the picture");
        narrow(deep.px, pic.rgba);
    }
    return pic;
}

/// A picture at the depth the operators hold it: red, green, blue, alpha, each a number from 0 to 0x7fff
/// (fifteen bits, werkkzeug3's own depth for a texture while it is made).
pub const Deep = struct {
    a: Alloc,
    w: u32 = 0,
    h: u32 = 0,
    px: []u16 = &.{},
    ops: u32 = 0,
    text_handed_on: u32 = 0,
    seconds: f64 = 0,
    peak_bytes: usize = 0,

    pub fn deinit(p: *Deep) void {
        if (p.px.len != 0) p.a.free(p.px);
        p.* = .{ .a = p.a };
    }
};

/// Eight bits from fifteen, as werkkzeug3 writes a texture out (the bridge's swzb_rgba does the same).
pub fn narrow(deep: []const u16, rgba: []u8) void {
    for (deep, 0..) |v, i| rgba[i] = @intCast(@min(@as(u32, v) >> 7, 255));
}

/// Sixteen bits from fifteen: 0 stays 0 and 0x7fff becomes 0xffff (the top bit is repeated below the others).
pub fn widen(v: u16) u16 {
    const x: u32 = @min(@as(u32, v), 0x7fff);
    return @intCast((x << 1) | (x >> 14));
}

pub fn drawDeep(a: Alloc, f: *const graph.Flat, lim: Limits) Refused!Deep {
    if (!initialised) {
        swzb_init();
        initialised = true;
    }
    if (lim.memory_mb == 0 or lim.memory_mb > 65536) return msg.refuse("the memory limit is {d} MB; it must be 1 to 65536", .{lim.memory_mb});
    if (!(lim.seconds > 0 and lim.seconds <= 86400)) return msg.refuse("the time limit is {d} seconds; it must be above 0 and at most a day", .{lim.seconds});
    if (lim.bits != 8 and lim.bits != 16) return msg.refuse("a picture is handed out with 8 or 16 bits a channel, not {d}", .{lim.bits});
    const n = f.nodes.items.len;
    if (n == 0) return msg.refuse("the graph has no operator", .{});
    swzb_set_limit(@as(usize, lim.memory_mb) << 20);
    swzb_reset_peak();
    notes_len = 0;
    recs_len = 0;
    swzb_text_notes_clear();
    swzb_hscb_over_clear();
    fonts.fromEnv();
    var c: Ctx = .{ .a = a, .f = f, .lim = lim, .t0 = now() };
    if (f.top >= n) return msg.refuse("the graph's result is operator {d}; it has {d}", .{ f.top, n });
    for (f.nodes.items, 0..) |_, i| {
        for (f.inputsOf(i)) |x| if (x >= i) return msg.refuse("operator {d} takes operator {d}, which is not before it", .{ i, x });
    }

    // the modern operators draw at the canvas the drawing is asked for, on a margin their neighbourhoods read
    var has_modern = false;
    for (f.nodes.items) |node| {
        if (modern.isModern(node.class)) has_modern = true;
    }
    var d: Drawn = undefined;
    if (has_modern) {
        const side: u32 = if (lim.canvas == 0) modern.default_canvas else lim.canvas;
        if (side < modern.min_canvas or side > modern.max_canvas)
            return msg.refuse("the canvas is {d} pixels; operators without a size of their own are drawn at {d} to {d}", .{ side, modern.min_canvas, modern.max_canvas });
        d = try drawWindow(&c, f.top, side, .{});
    } else {
        const mark = a.alloc(bool, f.top + 1) catch return msg.oom("the drawing");
        defer a.free(mark);
        reachOf(&c, f.top, mark);
        d = .{ .bm = try runPlain(&c, f.top, mark), .m = 0 };
    }
    defer swzb_free(d.bm);

    var pic: Deep = .{ .a = a };
    const bw: usize = @intCast(swzb_width(d.bm));
    const bh: usize = @intCast(swzb_height(d.bm));
    const src = swzb_data(d.bm);
    var m = d.m;
    if (!(m != 0 and bw > 2 * m and bh == bw)) m = 0;
    const w = bw - 2 * m;
    const h = bh - 2 * m;
    pic.px = a.alloc(u16, w * h * 4) catch return msg.oom("the picture");
    // the margin the neighbourhood operators read is cut away
    // (the operators hold blue, green, red, alpha; a picture is handed out as red, green, blue, alpha)
    for (0..h) |j| {
        const from = ((j + m) * bw + m) * 4;
        const to = j * w * 4;
        for (0..w) |i| {
            pic.px[to + 4 * i + 0] = src[from + 4 * i + 2];
            pic.px[to + 4 * i + 1] = src[from + 4 * i + 1];
            pic.px[to + 4 * i + 2] = src[from + 4 * i + 0];
            pic.px[to + 4 * i + 3] = src[from + 4 * i + 3];
        }
    }
    pic.w = @intCast(w);
    pic.h = @intCast(h);
    pic.ops = @intCast(n);
    pic.text_handed_on = c.text_handed_on;
    pic.seconds = now() - c.t0;
    pic.peak_bytes = swzb_peak();
    // what the font renderer said, after what this file said itself
    var said = std.mem.splitScalar(u8, std.mem.sliceTo(swzb_text_recs(), 0), '\n');
    while (said.next()) |record| {
        if (record.len != 0) noteFromRenderer(record);
    }
    if (swzb_hscb_over() != 0)
        noteLine("{d} samples reached an HSCB above the range its table covers (a Bump's strongest highlight wraps); they read the table's top", .{swzb_hscb_over()});
    if (c.texts_drawn != 0 and lim.bits == 16)
        noteLine("a text's edges are drawn with 256 levels of coverage and a colour glyph with 8 bits a channel, as the font renderer gives them; the picture under the text keeps its 16 bits", .{});
    return pic;
}

// ---- apart: the same drawing in a process of its own ------------------------------------------------------------

const pollfd = extern struct { fd: c_int, events: c_short, revents: c_short };
const rlimit = extern struct { cur: u64, max: u64 };
/// The process calls, which only Linux has. Elsewhere (WebAssembly) nothing names them, so nothing is missing
/// at link time; drawApart refuses there before it would reach one.
const has_processes = builtin.os.tag == .linux;
const px = if (has_processes) struct {
    extern "c" fn fork() c_int;
    extern "c" fn pipe(fds: *[2]c_int) c_int;
    extern "c" fn read(fd: c_int, buf: [*]u8, n: usize) isize;
    extern "c" fn write(fd: c_int, buf: [*]const u8, n: usize) isize;
    extern "c" fn close(fd: c_int) c_int;
    extern "c" fn poll(fds: [*]pollfd, n: c_ulong, timeout_ms: c_int) c_int;
    extern "c" fn kill(pid: c_int, sig: c_int) c_int;
    extern "c" fn waitpid(pid: c_int, status: *c_int, options: c_int) c_int;
    extern "c" fn _exit(code: c_int) noreturn;
    extern "c" fn setrlimit(resource: c_int, lim: *const rlimit) c_int;
} else struct {
    fn fork() c_int {
        return -1;
    }
    fn pipe(_: *[2]c_int) c_int {
        return -1;
    }
    fn read(_: c_int, _: [*]u8, _: usize) isize {
        return -1;
    }
    fn write(_: c_int, _: [*]const u8, _: usize) isize {
        return -1;
    }
    fn close(_: c_int) c_int {
        return -1;
    }
    fn poll(_: [*]pollfd, _: c_ulong, _: c_int) c_int {
        return -1;
    }
    fn kill(_: c_int, _: c_int) c_int {
        return -1;
    }
    fn waitpid(_: c_int, _: *c_int, _: c_int) c_int {
        return -1;
    }
    fn _exit(_: c_int) noreturn {
        unreachable;
    }
    fn setrlimit(_: c_int, _: *const rlimit) c_int {
        return -1;
    }
};
const fork = px.fork;
const pipe = px.pipe;
const read = px.read;
const write = px.write;
const close = px.close;
const poll = px.poll;
const kill = px.kill;
const waitpid = px.waitpid;
const _exit = px._exit;
const setrlimit = px.setrlimit;

fn writeAll(fd: c_int, b: []const u8) bool {
    var done: usize = 0;
    while (done < b.len) {
        const r = write(fd, b.ptr + done, b.len - done);
        if (r <= 0) return false;
        done += @intCast(r);
    }
    return true;
}

/// Read exactly b.len bytes before the deadline. 0 done, 1 the other side closed early, 2 time is up.
fn readAll(fd: c_int, b: []u8, deadline: f64) u8 {
    var done: usize = 0;
    while (done < b.len) {
        const left = deadline - now();
        if (left <= 0) return 2;
        var p = [1]pollfd{.{ .fd = fd, .events = 1, .revents = 0 }}; // POLLIN
        const ms: c_int = @intFromFloat(@min(left * 1000 + 1, 2e9));
        const pr = poll(&p, 1, ms);
        if (pr == 0) return 2;
        if (pr < 0) continue; // interrupted: look at the clock again
        const r = read(fd, b.ptr + done, b.len - done);
        if (r == 0) return 1;
        if (r < 0) continue;
        done += @intCast(r);
    }
    return 0;
}

/// Draw in a process of its own. The time limit ends it even inside one operator; a crash of the operator
/// code is said and harms nobody. Where a process cannot be made (WebAssembly), this is refused: ask `draw`.
pub fn drawApart(a: Alloc, f: *const graph.Flat, lim: Limits) Refused!Picture {
    if (!has_processes) return msg.refuse("drawing in a process of its own is built for Linux only; draw in this process instead", .{});
    if (!(lim.seconds > 0 and lim.seconds <= 86400)) return msg.refuse("the time limit is {d} seconds; it must be above 0 and at most a day", .{lim.seconds});
    var fds: [2]c_int = undefined;
    if (pipe(&fds) != 0) return msg.refuse("the drawing's process could not be started (no pipe)", .{});
    const t0 = now();
    const pid = fork();
    if (pid < 0) {
        _ = close(fds[0]);
        _ = close(fds[1]);
        return msg.refuse("the drawing's process could not be started (fork failed)", .{});
    }
    if (pid == 0) {
        // the child: no core file whatever happens, then the same drawing, sent back through the pipe
        _ = close(fds[0]);
        _ = setrlimit(4, &.{ .cur = 0, .max = 0 }); // RLIMIT_CORE
        var head: [24]u8 = [_]u8{0} ** 24;
        if (draw(a, f, lim)) |pic| {
            head[0] = 0;
            std.mem.writeInt(u32, head[4..8], pic.w, .little);
            std.mem.writeInt(u32, head[8..12], pic.h, .little);
            std.mem.writeInt(u32, head[12..16], pic.text_handed_on, .little);
            std.mem.writeInt(u64, head[16..24], pic.peak_bytes, .little);
            var nl: [4]u8 = undefined;
            std.mem.writeInt(u32, &nl, @intCast(notes_len), .little);
            var rl: [4]u8 = undefined;
            std.mem.writeInt(u32, &rl, @intCast(recs_len), .little);
            _ = writeAll(fds[1], &head) and writeAll(fds[1], pic.rgba) and writeAll(fds[1], &nl) and writeAll(fds[1], notes_buf[0..notes_len]) and
                writeAll(fds[1], &rl) and writeAll(fds[1], recs_buf[0..recs_len]);
        } else |_| {
            // the refusal whole: its sentence, its number and its values (msg.pack)
            var packed_buf: [msg.packed_max]u8 = undefined;
            const m = msg.pack(&packed_buf);
            head[0] = 1;
            std.mem.writeInt(u32, head[4..8], @intCast(m.len), .little);
            _ = writeAll(fds[1], &head) and writeAll(fds[1], m);
        }
        _exit(0);
    }
    _ = close(fds[1]);
    defer _ = close(fds[0]);
    const deadline = t0 + lim.seconds;
    var pic: Picture = .{ .a = a };
    errdefer pic.deinit();
    var head: [24]u8 = undefined;
    var how = readAll(fds[0], &head, deadline);
    var refused_text: [msg.packed_max]u8 = undefined;
    var refused_len: usize = 0;
    if (how == 0 and head[0] == 0) {
        pic.w = std.mem.readInt(u32, head[4..8], .little);
        pic.h = std.mem.readInt(u32, head[8..12], .little);
        pic.text_handed_on = std.mem.readInt(u32, head[12..16], .little);
        pic.peak_bytes = @intCast(std.mem.readInt(u64, head[16..24], .little));
        pic.bits = lim.bits;
        const bytes = @as(u64, pic.w) * pic.h * 4 * (if (lim.bits == 16) @as(u64, 2) else 1);
        if (bytes == 0 or bytes > (@as(u64, lim.memory_mb) << 20) * 2) {
            how = 1;
        } else {
            pic.rgba = a.alloc(u8, @intCast(bytes)) catch {
                _ = kill(pid, 9);
                var st: c_int = 0;
                _ = waitpid(pid, &st, 0);
                return msg.oom("the picture");
            };
            how = readAll(fds[0], pic.rgba, deadline);
            notes_len = 0;
            recs_len = 0;
            if (how == 0) {
                var nl: [4]u8 = undefined;
                how = readAll(fds[0], &nl, deadline);
                const n = @min(std.mem.readInt(u32, &nl, .little), notes_buf.len);
                if (how == 0 and n != 0) {
                    how = readAll(fds[0], notes_buf[0..n], deadline);
                    if (how == 0) notes_len = n;
                }
            }
            if (how == 0) {
                var rl: [4]u8 = undefined;
                how = readAll(fds[0], &rl, deadline);
                const n = @min(std.mem.readInt(u32, &rl, .little), recs_buf.len);
                if (how == 0 and n != 0) {
                    how = readAll(fds[0], recs_buf[0..n], deadline);
                    if (how == 0) recs_len = n;
                }
            }
        }
    } else if (how == 0) {
        refused_len = @min(std.mem.readInt(u32, head[4..8], .little), refused_text.len);
        how = readAll(fds[0], refused_text[0..refused_len], deadline);
        if (how == 0) how = 3;
    }
    if (how == 2) _ = kill(pid, 9);
    var status: c_int = 0;
    _ = waitpid(pid, &status, 0);
    switch (how) {
        0 => {
            pic.ops = @intCast(f.nodes.items.len);
            pic.seconds = now() - t0;
            return pic;
        },
        3 => {
            if (!msg.unpack(refused_text[0..refused_len])) return msg.refuse("the drawing's process sent an answer that cannot be read", .{});
            return error.Refused;
        },
        2 => return msg.refuse("the drawing was stopped after {d:.1} seconds, inside an operator; the limit is {d:.1} seconds", .{ now() - t0, lim.seconds }),
        else => {
            const sig = status & 0x7f;
            if (sig != 0) return msg.refuse("the operator code crashed while drawing (signal {d}); it ran in a process of its own, so nothing else was harmed", .{sig});
            return msg.refuse("the drawing's process ended without an answer (exit status {d})", .{(status >> 8) & 0xff});
        },
    }
}
