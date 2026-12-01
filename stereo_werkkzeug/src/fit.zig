//! fit: a procedure found by the fitter, laid on a page as operators.
//!
//! The fitter (fitter/, the edition's "procedures from pixels" work) reads a picture and writes the procedure
//! it found as a script: one operator per line, `NAME OPERATOR INPUTS WORDS...` with the words in hexadecimal and
//! INPUTS a comma list of earlier names or `-`, then `out NAME`. This file is the one place that knows that form.
//! It lays the script's operators on a page by werkkzeug3's own rule (an operator takes the operators in the row
//! right above it, from left to right), so the answer is operators like any others: the person moves, changes and
//! removes them. An operator that feeds several others is named and reached through Load operators, which is
//! werkkzeug3's own way to use a picture twice.
//!
//! A later fitter that answers with several procedures for one picture gives several scripts: each is placed by
//! its own call, on its own page.
//!
//! A script may also say `relief NAME` (row 1022): NAME's picture is the procedure's relief, a grey picture (its
//! brightness is the height), placed beside the picture as a stack of its own named PROCEDURE.relief, so the Stereo
//! page and `wz place --relief` can name it. A fitted relief puts the surface at half the height (kind.zig), so it is
//! drawn with the levels `relief_levels`.
const std = @import("std");
const msg = @import("msg.zig");
const kfile = @import("kfile.zig");
const table = @import("table.zig");
const journal = @import("journal.zig");

const Alloc = std.mem.Allocator;
const Refused = msg.Refused;

pub const max_nodes = 600; // a 32-tile join and its relief (row 1022, continuation 4)
/// The heights that are the deepest point, the surface and the highest point of a fitted relief (fitter/pixels/kind.zig:
/// "Both kinds put the surface (the screen level) at height 0.5, the deepest point at 0 and the highest at 1").
pub const relief_levels = [3]f32{ 0, 128, 255 };
/// The suffix of a placed relief's name: the procedure NAME's relief is NAME.relief.
pub const relief_suffix = ".relief";
const max_in = 32; // a Grid of eight by four tiles
const op_width = 4; // columns of an operator with no or one input, as wide as a name of a few letters
const columns = 192; // a page's grid, as werkkzeug3's editor has it
const rows = 96;

const Node = struct {
    name: []const u8,
    class: u32 = 0,
    words: [80]u32 = undefined, // a Grid of version 3 stores 71
    nw: usize = 0,
    in: [max_in]u16 = undefined,
    nin: usize = 0,
    strs: [3][]const u8 = .{ "", "", "" }, // a Text's strings: the text, the font's name, the axis values
    nstr: usize = 0,
    used: u16 = 0, // how many inputs of reachable operators name it
    reach: bool = false,
    apart: bool = false, // a whole procedure under a Quad, a Grid or a Stack
    width: i32 = 0,
    depth: i32 = 0,
    id: u32 = 0,
};

pub const Script = struct {
    nodes: [max_nodes]Node = undefined,
    n: usize = 0,
    root: usize = 0,
    /// the operator whose picture is the procedure's relief (`relief NAME`), when the script names one
    relief: ?usize = null,
    /// the bytes of the Text operators' strings (the script writes them in hexadecimal)
    text: [16384]u8 = undefined,
    text_len: usize = 0,

    fn find(s: *const Script, name: []const u8) ?u16 {
        for (s.nodes[0..s.n], 0..) |nd, i| if (std.mem.eql(u8, nd.name, name)) return @intCast(i);
        return null;
    }
};

fn wordCount(line: []const u8) usize {
    var it = std.mem.tokenizeAny(u8, line, " \t");
    var n: usize = 0;
    while (it.next() != null) n += 1;
    return n;
}

/// Read a script. The names point into `text`.
pub fn parse(text: []const u8, s: *Script) Refused!void {
    s.n = 0;
    s.text_len = 0;
    s.relief = null; // the Script is made by create(): no field has its start value
    var out: ?usize = null;
    var line_no: usize = 0;
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| {
        line_no += 1;
        const t = std.mem.trim(u8, raw, " \t\r");
        if (t.len == 0 or t[0] == '#') continue;
        var it = std.mem.tokenizeAny(u8, t, " \t");
        const first = it.next().?;
        if (std.mem.eql(u8, first, "out")) {
            const nm = it.next() orelse return msg.refuse("the fitter's answer, line {d}: out names no operator", .{line_no});
            out = s.find(nm) orelse return msg.refuse("the fitter's answer, line {d}: out names {s}, which no line before it makes", .{ line_no, nm });
            continue;
        }
        // `relief NAME` has two words; an operator line has at least three, so an operator may be named relief
        if (std.mem.eql(u8, first, "relief") and wordCount(t) == 2) {
            const nm = it.next() orelse return msg.refuse("the fitter's answer, line {d}: relief names no operator", .{line_no});
            s.relief = s.find(nm) orelse return msg.refuse("the fitter's answer, line {d}: relief names {s}, which no line before it makes", .{ line_no, nm });
            continue;
        }
        if (s.n == max_nodes) return msg.refuse("the fitter's answer has more than {d} operators", .{max_nodes});
        const opname = it.next() orelse return msg.refuse("the fitter's answer, line {d}: an operator line is NAME OPERATOR INPUTS WORDS", .{line_no});
        const ins = it.next() orelse return msg.refuse("the fitter's answer, line {d}: an operator line is NAME OPERATOR INPUTS WORDS", .{line_no});
        if (s.find(first) != null) return msg.refuse("the fitter's answer, line {d}: the name {s} is used twice", .{ line_no, first });
        const cls = table.byName(opname) orelse return msg.refuse("the fitter's answer, line {d}: there is no operator {s} in this program", .{ line_no, opname });
        if (cls.output != table.kc_bitmap) return msg.refuse("the fitter's answer, line {d}: {s} does not make a picture", .{ line_no, opname });
        var nd: Node = .{ .name = first, .class = cls.id };
        if (!std.mem.eql(u8, ins, "-")) {
            var ii = std.mem.splitScalar(u8, ins, ',');
            while (ii.next()) |nm| {
                if (nd.nin == max_in) return msg.refuse("the fitter's answer, line {d}: {s} has more than {d} inputs", .{ line_no, first, max_in });
                nd.in[nd.nin] = s.find(nm) orelse return msg.refuse("the fitter's answer, line {d}: {s} takes {s}, which no line before it makes", .{ line_no, first, nm });
                nd.nin += 1;
            }
        }
        const variable = cls.conv & 0x01000000 != 0;
        if (nd.nin < cls.min_inputs or (!variable and nd.nin > cls.max_inputs))
            return msg.refuse("the fitter's answer, line {d}: {s} has {d} inputs; {s} takes {d} to {d}", .{ line_no, first, nd.nin, opname, cls.min_inputs, cls.max_inputs });
        const full = kfile.convData(cls.conv);
        if (full > nd.words.len) return msg.refuse("the fitter's answer, line {d}: {s} has {d} parameter words, more than a placed procedure holds", .{ line_no, opname, full });
        // an earlier version of an operator stores fewer words: the rest are the table's own starting values
        table.defaultWords(cls, nd.words[0..full]);
        var k: usize = 0;
        while (it.next()) |w| {
            if (std.mem.startsWith(u8, w, "s=")) {
                // a Text's string, its bytes in hexadecimal
                const hex = w[2..];
                if (cls.id != table.class_text) return msg.refuse("the fitter's answer, line {d}: the texts of {s} are not what a Text holds: at most {d}, each as whole bytes in hexadecimal, {d} bytes in all", .{ line_no, first, nd.strs.len, s.text.len });
                if (nd.nstr == nd.strs.len) return msg.refuse("the fitter's answer, line {d}: the texts of {s} are not what a Text holds: at most {d}, each as whole bytes in hexadecimal, {d} bytes in all", .{ line_no, first, nd.strs.len, s.text.len });
                if (hex.len % 2 != 0 or s.text_len + hex.len / 2 > s.text.len) return msg.refuse("the fitter's answer, line {d}: the texts of {s} are not what a Text holds: at most {d}, each as whole bytes in hexadecimal, {d} bytes in all", .{ line_no, first, nd.strs.len, s.text.len });
                const dst = s.text[s.text_len .. s.text_len + hex.len / 2];
                _ = std.fmt.hexToBytes(dst, hex) catch return msg.refuse("the fitter's answer, line {d}: the texts of {s} are not what a Text holds: at most {d}, each as whole bytes in hexadecimal, {d} bytes in all", .{ line_no, first, nd.strs.len, s.text.len });
                s.text_len += dst.len;
                nd.strs[nd.nstr] = dst;
                nd.nstr += 1;
                continue;
            }
            if (k >= full) return msg.refuse("the fitter's answer, line {d}: {s} gives more than the {d} parameter words {s} has", .{ line_no, first, full, opname });
            nd.words[k] = std.fmt.parseInt(u32, w, 16) catch return msg.refuse("the fitter's answer, line {d}: \"{s}\" is not a word in hexadecimal", .{ line_no, w });
            k += 1;
        }
        // a Text of nine words is werkkzeug3's own: its version word says so, whatever a new Text starts with
        if (cls.id == table.class_text and k <= table.text_version and full > table.text_version) nd.words[table.text_version] = 0;
        nd.nw = full;
        s.nodes[s.n] = nd;
        s.n += 1;
    }
    s.root = out orelse return msg.refuse("the fitter's answer has no out line: it does not say which operator is the picture", .{});
    if (s.relief) |r| {
        if (r == s.root) return msg.refuse("the fitter's answer names its picture as its own relief; a relief is a grey picture of its own", .{});
    }
    // what the picture (and its relief) is made of, and how often each operator is taken
    s.nodes[s.root].reach = true;
    if (s.relief) |r| s.nodes[r].reach = true;
    var i: usize = @max(s.root, s.relief orelse 0) + 1;
    while (i > 0) : (i -= 1) {
        const nd = &s.nodes[i - 1];
        if (!nd.reach) continue;
        for (nd.in[0..nd.nin]) |x| {
            s.nodes[x].reach = true;
            s.nodes[x].used += 1;
            if (table.modern.laysProcedures(nd.class)) s.nodes[x].apart = true;
        }
    }
}

/// An operator that stands as a stack of its own, named, and is taken through Load operators: one that feeds
/// several others, and a whole procedure under a Quad, a Grid or a Stack (sixteen procedures side by side above one
/// Grid would be wider than a page; each as its own stack is also how a person reads them).
fn shared(s: *const Script, i: usize) bool {
    return s.nodes[i].used > 1 or s.nodes[i].apart;
}

/// An operator that is the bottom of a stack of its own: the picture, the relief, or a shared one.
fn standsAlone(s: *const Script, i: usize) bool {
    return i == s.root or (s.relief != null and s.relief.? == i) or shared(s, i);
}

/// The width and depth of the stack that ends in operator i: its inputs side by side above it, a shared input as
/// a Load operator.
fn measure(s: *Script, i: usize) void {
    const nd = &s.nodes[i];
    var w: i32 = 0;
    var d: i32 = 0;
    for (nd.in[0..nd.nin]) |x| {
        if (shared(s, x)) {
            w += op_width;
            d = @max(d, 1);
        } else {
            measure(s, x);
            w += s.nodes[x].width;
            d = @max(d, s.nodes[x].depth);
        }
    }
    nd.width = @max(op_width, w);
    nd.depth = d + 1;
}

const Placer = struct {
    s: *Script,
    ses: *journal.Session,
    page: u32,
    prefix: []const u8,
    name_buf: [kfile.name_max + 1]u8 = undefined,

    fn nameOf(p: *Placer, i: usize) Refused![]const u8 {
        if (i == p.s.root) return p.prefix;
        if (p.s.relief != null and p.s.relief.? == i) return std.fmt.bufPrint(&p.name_buf, "{s}.{s}", .{ p.prefix, relief_suffix[1..] }) catch
            return msg.refuse("the name {s}.{s} is longer than the {d} bytes werkkzeug3 gives a name; choose a shorter name for the procedure", .{ p.prefix, relief_suffix[1..], kfile.name_max });
        return std.fmt.bufPrint(&p.name_buf, "{s}.{s}", .{ p.prefix, p.s.nodes[i].name }) catch
            return msg.refuse("the name {s}.{s} is longer than the {d} bytes werkkzeug3 gives a name; choose a shorter name for the procedure", .{ p.prefix, p.s.nodes[i].name, kfile.name_max });
    }

    /// Operator i at column x, in row y, with its stack above it.
    fn put(p: *Placer, i: usize, x: i32, y: i32) Refused!void {
        const nd = &p.s.nodes[i];
        const cls = table.byId(nd.class).?;
        const named = standsAlone(p.s, i);
        nd.id = try p.ses.addOp(.{ .class = nd.class, .conv = cls.conv, .page = p.page, .x = x, .y = y, .width = nd.width, .words = nd.words[0..nd.nw], .name = if (named) try p.nameOf(i) else "" });
        for (nd.strs[0..nd.nstr], 0..) |t, k| {
            if (t.len != 0) try p.ses.setString(nd.id, k, t);
        }
        var cx = x;
        for (nd.in[0..nd.nin]) |in| {
            if (shared(p.s, in)) {
                const load = table.byId(table.class_load).?;
                const id = try p.ses.addOp(.{ .class = table.class_load, .conv = load.conv, .page = p.page, .x = cx, .y = y - 1, .width = op_width, .words = &.{} });
                try p.ses.setLink(id, 0, try p.nameOf(in));
                cx += op_width;
            } else {
                try p.put(in, cx, y - 1);
                cx += p.s.nodes[in].width;
            }
        }
    }
};

/// The relief a fit placed beside the procedure whose picture is the operator `picture` (its id): the operator of the
/// same page named NAME.relief, where NAME is the picture's own name; null when the picture has no name or no such
/// relief stands beside it (a procedure fitted without a kind, or one whose relief was removed).
pub fn fittedRelief(d: *const kfile.Doc, picture: u32) ?u32 {
    const i = d.indexOfId(picture) orelse return null;
    const pic = d.ops.items[i];
    const nm = pic.name.text();
    if (nm.len == 0) return null;
    for (d.ops.items) |o| {
        const t = o.name.text();
        if (o.page == pic.page and t.len == nm.len + relief_suffix.len and std.mem.startsWith(u8, t, nm) and std.mem.endsWith(u8, t, relief_suffix)) return o.id;
    }
    return null;
}

/// Inside a step: lay the script's procedure on the page `page`, named `name` (its picture's operator carries the
/// name; an operator that feeds several others is named NAME.ITSNAME). With `replace`, the operators that stand on
/// the page are removed first: an earlier answer of the same fit gives way to the next. Returns the id of the
/// picture's operator.
pub fn place(ses: *journal.Session, page: u32, name: []const u8, text: []const u8, replace: bool) Refused!u32 {
    return placeWithRelief(ses, page, name, text, replace, null);
}

/// As `place`; `relief_out` is given the id of the relief's operator (NAME.relief), or 0 when the script names none.
pub fn placeWithRelief(ses: *journal.Session, page: u32, name: []const u8, text: []const u8, replace: bool, relief_out: ?*u32) Refused!u32 {
    const d = &ses.doc;
    if (page >= d.pages.items.len) return msg.refuse("there is no page {d}", .{page});
    if (name.len == 0) return msg.refuse("a placed procedure needs a name", .{});
    const s = d.a.create(Script) catch return msg.oom("the fitter's answer");
    defer d.a.destroy(s);
    try parse(text, s);
    if (replace) {
        var i: usize = d.ops.items.len;
        while (i > 0) : (i -= 1) {
            if (d.ops.items[i - 1].page == page) try ses.removeOp(d.ops.items[i - 1].id);
        }
    } else {
        for (d.ops.items) |o| if (o.page == page) return msg.refuse("the page already holds operators; a procedure is placed on an empty page", .{});
    }
    var p: Placer = .{ .s = s, .ses = ses, .page = page, .prefix = name };
    // a name is a store, found by name from anywhere: no other operator of the project may carry one of ours
    for (0..s.n) |i| {
        if (!s.nodes[i].reach or !standsAlone(s, i)) continue;
        const nm = try p.nameOf(i);
        for (d.ops.items) |o| {
            if (std.mem.eql(u8, o.name.text(), nm)) return msg.refuse("the project already has an operator named {s}; choose another name for the procedure", .{nm});
        }
    }
    // the stacks: the operators that feed several others first, in the script's order, then the picture's own;
    // side by side, in bands when the page's width is used up
    var x: i32 = 1;
    var top: i32 = 1;
    var band: i32 = 0;
    for (0..s.n) |i| {
        if (!s.nodes[i].reach or !standsAlone(s, i)) continue;
        measure(s, i);
        const nd = s.nodes[i];
        if (nd.width > columns - 2) return msg.refuse("the procedure is {d} columns wide and a page has {d}; it cannot be laid on one page", .{ nd.width, columns });
        if (x + nd.width > columns - 1) {
            x = 1;
            top += band + 1;
            band = 0;
        }
        if (top + nd.depth > rows - 1) return msg.refuse("the procedure needs more than the {d} rows of a page", .{rows});
        try p.put(i, x, top + nd.depth - 1);
        x += nd.width + 1;
        band = @max(band, nd.depth);
    }
    if (relief_out) |r| r.* = if (s.relief) |ri| s.nodes[ri].id else 0;
    return s.nodes[s.root].id;
}
