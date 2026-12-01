//! capi: the core's C interface (include/stereo_werkkzeug.h). Every front end goes through it: the KDE
//! editor, the partners' server, the command line and the WebAssembly module.
//!
//! A function that can refuse returns 0 when it did what it is for and 1 when it did not; swz_message()
//! then holds the reason as a sentence. Nothing prints and nothing is silently replaced by something else.
const std = @import("std");
const msg = @import("msg.zig");
const kfile = @import("kfile.zig");
const ktext = @import("ktext.zig");
const journal = @import("journal.zig");
const graph = @import("graph.zig");
const stg = @import("stg.zig");
const render = @import("render.zig");
const fit = @import("fit.zig");
const table = @import("table.zig");
const stereo = @import("stereo.zig");
const material = @import("material.zig");

const fonts = @import("fonts.zig");

comptime {
    _ = @import("capi_fonts.zig"); // the fonts' part of the interface
}

const alloc = std.heap.c_allocator;
extern "c" fn free(p: ?*anyopaque) void;

pub const version_text = "Stereo Werkkzeug core 0.6 (operators by Farbrausch)";

pub const Handle = struct {
    s: journal.Session,
    net: ?graph.Net = null,

    pub fn stale(h: *Handle) void {
        if (h.net) |*n| n.deinit();
        h.net = null;
    }
    fn connected(h: *Handle) msg.Refused!*const graph.Net {
        if (h.net == null) h.net = try graph.connect(&h.s.doc);
        return &h.net.?;
    }
};

fn ok(r: msg.Refused!void) c_int {
    r catch return 1;
    return 0;
}

fn give(bytes: []u8, out: *?[*]u8, len: *usize) void {
    out.* = bytes.ptr;
    len.* = bytes.len;
}

export fn swz_version() [*:0]const u8 {
    return version_text;
}

threadlocal var message_z: [1025]u8 = undefined;
export fn swz_message() [*:0]const u8 {
    const t = msg.text();
    @memcpy(message_z[0..t.len], t);
    message_z[t.len] = 0;
    return @ptrCast(&message_z);
}

// The last refusal for a front end that says it in the person's language (see msg.zig).
export fn swz_message_number() u32 {
    return if (msg.text().len == 0) 0 else msg.record().number;
}

export fn swz_message_template() [*:0]const u8 {
    return if (msg.text().len == 0) "" else msg.templateAsWritten();
}

export fn swz_message_values() u32 {
    return msg.record().count;
}

threadlocal var value_z: [2][257]u8 = undefined;
fn valueZ(slot: usize, v: []const u8) [*:0]const u8 {
    const n = @min(v.len, 256);
    @memcpy(value_z[slot][0..n], v[0..n]);
    value_z[slot][n] = 0;
    return @ptrCast(&value_z[slot]);
}

export fn swz_message_value(i: u32) [*:0]const u8 {
    return valueZ(0, msg.record().value(i));
}

export fn swz_message_inner_number() u32 {
    return msg.innerRecord().number;
}

export fn swz_message_inner_values() u32 {
    return if (msg.innerRecord().number == 0) 0 else msg.innerRecord().count;
}

export fn swz_message_inner_value(i: u32) [*:0]const u8 {
    return valueZ(1, if (msg.innerRecord().number == 0) "" else msg.innerRecord().value(i));
}

/// The catalogue: every sentence this program can say, as "number<TAB>template" lines, the template with %1,
/// %2 ... for its places. Sorted by number, each once; the reasons of swz_why_text are in it too.
pub export fn swz_catalogue(out: *?[*]u8, len: *usize) c_int {
    const Entry = struct { number: u32, text: []const u8 };
    const Ctx = struct {
        list: std.ArrayList(Entry) = .empty,
        failed: bool = false,
        clash: bool = false,
        fn each(cx: *@This(), t: []const u8) void {
            const n = msg.numberOf(t);
            for (cx.list.items) |e| if (e.number == n) {
                if (!std.mem.eql(u8, e.text, t)) cx.clash = true; // two sentences, one number: the catalogue would lie
                return;
            };
            cx.list.append(alloc, .{ .number = n, .text = t }) catch {
                cx.failed = true;
            };
        }
    };
    var cx: Ctx = .{};
    defer cx.list.deinit(alloc);
    if (!msg.catalogue(&cx, Ctx.each)) {
        msg.set("this build keeps no catalogue of its sentences; read it from a Linux build", .{});
        return 1;
    }
    inline for (@typeInfo(graph.Why).@"enum".fields) |f| cx.each(comptime @as(graph.Why, @enumFromInt(f.value)).text());
    for (@import("fit_messages.zig").templates) |template| cx.each(template);
    std.mem.sort(Entry, cx.list.items, {}, struct {
        fn less(_: void, x: Entry, y: Entry) bool {
            return x.number < y.number;
        }
    }.less);
    var b: std.ArrayList(u8) = .empty;
    for (cx.list.items) |e| {
        var line: [2048]u8 = undefined;
        var head: [16]u8 = undefined;
        const h = std.fmt.bufPrint(&head, "{d}\t", .{e.number}) catch unreachable;
        const t = msg.portable(e.text, &line);
        if (std.mem.indexOfAny(u8, t, "\n\t") != null) cx.failed = true; // a template is one line
        b.appendSlice(alloc, h) catch {
            cx.failed = true;
        };
        b.appendSlice(alloc, t) catch {
            cx.failed = true;
        };
        b.append(alloc, '\n') catch {
            cx.failed = true;
        };
    }
    if (cx.clash) {
        b.deinit(alloc);
        msg.set("two sentences of this build share one number; one of them must be worded differently", .{});
        return 1;
    }
    if (cx.failed) {
        b.deinit(alloc);
        msg.set("out of memory for the catalogue", .{});
        return 1;
    }
    b.append(alloc, 0) catch { // the text ends with a zero byte, which the length does not count
        b.deinit(alloc);
        msg.set("out of memory for the catalogue", .{});
        return 1;
    };
    const bytes = b.toOwnedSlice(alloc) catch {
        b.deinit(alloc);
        msg.set("out of memory for the catalogue", .{});
        return 1;
    };
    out.* = bytes.ptr;
    len.* = bytes.len - 1;
    return 0;
}

pub export fn swz_free(p: ?*anyopaque) void {
    free(p);
}

// ---- documents ------------------------------------------------------------------------------------------------

fn wrap(doc: kfile.Doc) ?*Handle {
    const h = alloc.create(Handle) catch {
        var d = doc;
        d.deinit();
        msg.set("out of memory for the document", .{});
        return null;
    };
    h.* = .{ .s = journal.Session.init(doc) };
    return h;
}

export fn swz_open_k(bytes: [*]const u8, len: usize) ?*Handle {
    const d = kfile.read(alloc, bytes[0..len]) catch return null;
    return wrap(d);
}

export fn swz_open_text(text: [*]const u8, len: usize) ?*Handle {
    const d = ktext.parse(alloc, text[0..len]) catch return null;
    return wrap(d);
}

pub fn emptyDoc() msg.Refused!kfile.Doc {
    var d = kfile.Doc.initEmpty(alloc);
    errdefer d.deinit();
    var p: kfile.Page = .{};
    errdefer p.free(alloc);
    p.name = try kfile.Str.make(alloc, "start");
    p.owner = try kfile.Str.make(alloc, "");
    p.next_owner = try kfile.Str.make(alloc, "");
    d.pages.append(alloc, p) catch return msg.oom("the document");
    p = .{}; // the document owns it now
    d.demo_name = try kfile.Str.make(alloc, "");
    d.song_name = try kfile.Str.make(alloc, "");
    d.sample_name = try kfile.Str.make(alloc, "");
    return d;
}

/// An empty document with one page, in the form werkkzeug3 itself saves (version 14).
export fn swz_new() ?*Handle {
    const d = emptyDoc() catch return null;
    return wrap(d);
}

export fn swz_close(h: ?*Handle) void {
    const x = h orelse return;
    x.stale();
    x.s.deinit();
    alloc.destroy(x);
}

export fn swz_write_k(h: *Handle, out: *?[*]u8, len: *usize) c_int {
    if (h.s.open != null) {
        msg.set("a step is open; commit or cancel it before the document is written", .{});
        return 1;
    }
    // what the document keeps about the fonts its Text operators name: a font that got no record yet gets one
    // while it is on this machine, and a record nothing names any more goes
    fonts.syncRecords(&h.s.doc) catch return 1;
    const b = kfile.write(&h.s.doc) catch return 1;
    give(b, out, len);
    return 0;
}

export fn swz_write_text(h: *Handle, labels: c_int, out: *?[*]u8, len: *usize) c_int {
    const b = ktext.print(&h.s.doc, .{ .labels = labels != 0 }) catch return 1;
    give(b, out, len);
    return 0;
}

/// What a reader should know about the file as it was read; *count is 0 for a file werkkzeug3 would write the same.
export fn swz_remarks(h: *Handle, out: *?[*]u8, len: *usize, count: *u32) c_int {
    const buf = alloc.alloc(u8, 16384) catch {
        msg.set("out of memory for the remarks", .{});
        return 1;
    };
    const r = kfile.remarks(&h.s.doc, buf);
    out.* = buf.ptr;
    len.* = r.len;
    count.* = @intCast(r.count);
    return 0;
}

// ---- reading a document -------------------------------------------------------------------------------------------

pub const DocInfo = extern struct { version: u32, outer_nova: u32, pages: u32, ops: u32, events: u32, tail_bytes: u32 };

export fn swz_doc_info(h: *Handle, out: *DocInfo) void {
    const d = &h.s.doc;
    out.* = .{ .version = d.version, .outer_nova = @intFromBool(d.outer_nova), .pages = @intCast(d.pages.items.len), .ops = @intCast(d.ops.items.len), .events = @intCast(d.events.items.len), .tail_bytes = @intCast(d.tail.len) };
}

pub const PageInfo = extern struct { name: [*]const u8, name_len: u32, ops: u32, shows_scratch: u32, has_scratch: u32 };

export fn swz_page_info(h: *Handle, page: u32, out: *PageInfo) c_int {
    const d = &h.s.doc;
    if (page >= d.pages.items.len) {
        msg.set("there is no page {d}", .{page});
        return 1;
    }
    const p = d.pages.items[page];
    out.* = .{ .name = p.name.raw.ptr, .name_len = p.name.len, .ops = d.shownCount(page), .shows_scratch = @intFromBool(p.showsScratch()), .has_scratch = @intFromBool(p.head[5] != 0) };
    return 0;
}

pub const OpInfo = extern struct {
    id: u32,
    class: u32,
    page: u32,
    x: i32,
    y: i32,
    width: i32,
    conv: u32,
    scratch: u32,
    bypass: u32,
    hide: u32,
    name: [*]const u8,
    name_len: u32,
    word_count: u32,
    words: [*]const u32,
    link_count: u32,
    string_count: u32,
    /// 0 when the editor's rules find nothing wrong; otherwise why it is not drawn (swz_why_text).
    why: u32,
    input_count: u32,
};

/// The operator at this place in the file (0 .. ops-1). The pointers are good until the next change.
export fn swz_op_at(h: *Handle, index: u32, out: *OpInfo) c_int {
    const d = &h.s.doc;
    if (index >= d.ops.items.len) {
        msg.set("there is no operator at place {d}; the document has {d}", .{ index, d.ops.items.len });
        return 1;
    }
    const net = h.connected() catch return 1;
    const o = d.ops.items[index];
    out.* = .{
        .id = o.id,
        .class = o.class,
        .page = o.page,
        .x = @bitCast(o.x),
        .y = @bitCast(o.y),
        .width = @bitCast(o.width),
        .conv = o.conv,
        .scratch = o.scratch,
        .bypass = o.bypass,
        .hide = o.hide,
        .name = o.name.raw.ptr,
        .name_len = o.name.len,
        .word_count = @intCast(o.words.len),
        .words = o.words.ptr,
        .link_count = @intCast(o.links.len),
        .string_count = @intCast(o.strings.len),
        .why = @intFromEnum(net.why[index]),
        .input_count = net.count[index],
    };
    return 0;
}

/// The place in the file of the operator with this id, or -1.
export fn swz_op_index(h: *Handle, id: u32) i64 {
    return if (h.s.doc.indexOfId(id)) |i| @intCast(i) else -1;
}

/// The ids of the operators that feed the operator at this place, left to right; returns how many there are.
export fn swz_op_inputs(h: *Handle, index: u32, out: [*]u32, max: u32) u32 {
    const net = h.connected() catch return 0;
    if (index >= h.s.doc.ops.items.len) return 0;
    const ins = net.inputs(index);
    for (ins[0..@min(ins.len, max)], 0..) |x, i| out[i] = h.s.doc.ops.items[x].id;
    return @intCast(ins.len);
}

fn strOut(s: kfile.Str, out: *[*]const u8, len: *u32) void {
    out.* = s.raw.ptr;
    len.* = s.len;
}

export fn swz_op_link(h: *Handle, id: u32, k: u32, out: *[*]const u8, len: *u32) c_int {
    const i = h.s.doc.indexOfId(id) orelse {
        msg.set("there is no operator {d}", .{id});
        return 1;
    };
    const o = h.s.doc.ops.items[i];
    if (k >= o.links.len) {
        msg.set("operator {d} has {d} links; link {d} does not exist", .{ id, o.links.len, k });
        return 1;
    }
    strOut(o.links[k], out, len);
    return 0;
}

export fn swz_op_string(h: *Handle, id: u32, k: u32, out: *[*]const u8, len: *u32) c_int {
    const i = h.s.doc.indexOfId(id) orelse {
        msg.set("there is no operator {d}", .{id});
        return 1;
    };
    const o = h.s.doc.ops.items[i];
    if (k >= o.strings.len) {
        msg.set("operator {d} has {d} strings; string {d} does not exist", .{ id, o.strings.len, k });
        return 1;
    }
    strOut(o.strings[k], out, len);
    return 0;
}

export fn swz_why_text(why: u32) [*:0]const u8 {
    inline for (@typeInfo(graph.Why).@"enum".fields) |f| {
        if (f.value == why) return comptime (@as(graph.Why, @enumFromInt(f.value)).text() ++ "")[0.. :0];
    }
    return "an unknown reason";
}

/// The number of that reason in the catalogue.
export fn swz_why_number(why: u32) u32 {
    inline for (@typeInfo(graph.Why).@"enum".fields) |f| {
        if (f.value == why) return comptime msg.number(@as(graph.Why, @enumFromInt(f.value)).text());
    }
    return 0;
}

// ---- the operator table ---------------------------------------------------------------------------------------------

pub const ClassInfo = extern struct {
    name: [*:0]const u8,
    id: u32,
    output: u32,
    min_inputs: u32,
    max_inputs: u32,
    conv: u32,
    column: u32,
    shortcut: u32,
    packing: [*:0]const u8,
    param_count: u32,
    /// 1 when this build draws it, 0 when drawing it is refused by name.
    draws: u32,
};

fn zstr(comptime s: []const u8) [*:0]const u8 {
    return (s ++ "")[0.. :0];
}

const class_names = blk: {
    @setEvalBranchQuota(100000);
    var names: [table.classes.len][*:0]const u8 = undefined;
    var packs: [table.classes.len][*:0]const u8 = undefined;
    for (table.classes, 0..) |c, i| {
        names[i] = zstr(c.name);
        packs[i] = zstr(c.packing);
    }
    break :blk .{ names, packs };
};

export fn swz_class_count() u32 {
    return table.classes.len;
}

export fn swz_class_at(i: u32, out: *ClassInfo) c_int {
    if (i >= table.classes.len) {
        msg.set("there is no class number {d}; the table has {d}", .{ i, table.classes.len });
        return 1;
    }
    const c = table.classes[i];
    out.* = .{ .name = class_names[0][i], .id = c.id, .output = c.output, .min_inputs = c.min_inputs, .max_inputs = c.max_inputs, .conv = c.conv, .column = c.column, .shortcut = c.shortcut, .packing = class_names[1][i], .param_count = c.param_count, .draws = @intFromBool(c.output == table.kc_bitmap and render.draws(c.id)) };
    return 0;
}

pub const ParamInfo = extern struct {
    kind: u32,
    label: [*:0]const u8,
    offset: i32,
    zones: i32,
    def: f64,
    min: f64,
    max: f64,
    step: f64,
    choices: [*:0]const u8,
    def_text: [*:0]const u8,
};

const param_strs = blk: {
    @setEvalBranchQuota(400000);
    var labels: [table.params.len][*:0]const u8 = undefined;
    var choices: [table.params.len][*:0]const u8 = undefined;
    var defs: [table.params.len][*:0]const u8 = undefined;
    for (table.params, 0..) |p, i| {
        labels[i] = zstr(p.label);
        choices[i] = zstr(p.choices);
        defs[i] = zstr(p.def_text);
    }
    break :blk .{ labels, choices, defs };
};

/// Line `k` of the parameter panel of class number `i`.
export fn swz_class_param(i: u32, k: u32, out: *ParamInfo) c_int {
    if (i >= table.classes.len or k >= table.classes[i].param_count) {
        msg.set("class number {d} has no parameter line {d}", .{ i, k });
        return 1;
    }
    const n = table.classes[i].first_param + k;
    const p = table.params[n];
    out.* = .{ .kind = @intFromEnum(p.kind), .label = param_strs[0][n], .offset = p.offset, .zones = p.zones, .def = if (p.def.len != 0) p.def[0] else std.math.nan(f64), .min = p.min, .max = p.max, .step = p.step, .choices = param_strs[1][n], .def_text = param_strs[2][n] };
    return 0;
}

// ---- the journal ------------------------------------------------------------------------------------------------------

export fn swz_partner_mode(h: *Handle) u32 {
    return @intFromEnum(h.s.partner_mode);
}

/// Record the person's choice of how partners work (1 apply and show, 2 suggest only, 3 ask each time).
/// 0, "not chosen", cannot be set: the choice is the person's and is made once, from all three.
export fn swz_set_partner_mode(h: *Handle, mode: u32) c_int {
    if (mode < 1 or mode > 3) {
        msg.set("the partner mode is 1 (apply and show), 2 (suggest only) or 3 (ask each time), not {d}", .{mode});
        return 1;
    }
    if (h.s.held) {
        msg.set("a partner's suggestion waits for the person's answer; take it or drop it first", .{});
        return 1;
    }
    h.s.partner_mode = @enumFromInt(mode);
    return 0;
}

export fn swz_begin(h: *Handle, author_kind: u32, author: [*:0]const u8, label: [*:0]const u8) c_int {
    if (author_kind > 1) {
        msg.set("an author is a person (0) or a partner (1), not {d}", .{author_kind});
        return 1;
    }
    return ok(h.s.begin(@enumFromInt(author_kind), std.mem.sliceTo(author, 0), std.mem.sliceTo(label, 0)));
}

/// Close the open step. *result: 0 it changed nothing and was dropped, 1 applied, 2 held as a partner's
/// suggestion for the person (swz_take or swz_drop).
export fn swz_commit(h: *Handle, result: *u32) c_int {
    const r = h.s.commit() catch {
        h.stale();
        return 1;
    };
    result.* = @intFromEnum(r);
    h.stale();
    return 0;
}

export fn swz_cancel(h: *Handle) c_int {
    defer h.stale();
    return ok(h.s.cancel());
}
export fn swz_undo(h: *Handle) c_int {
    defer h.stale();
    return ok(h.s.undo());
}
export fn swz_redo(h: *Handle) c_int {
    defer h.stale();
    return ok(h.s.redo());
}
export fn swz_take(h: *Handle) c_int {
    defer h.stale();
    return ok(h.s.take());
}
export fn swz_drop(h: *Handle) c_int {
    defer h.stale();
    return ok(h.s.drop());
}

pub const JournalInfo = extern struct { steps: u32, applied: u32, open: u32, held: u32 };

export fn swz_journal_info(h: *Handle, out: *JournalInfo) void {
    out.* = .{ .steps = @intCast(h.s.steps.items.len), .applied = @intCast(h.s.applied), .open = @intFromBool(h.s.open != null), .held = @intFromBool(h.s.held) };
}

pub const StepInfo = extern struct { author_kind: u32, author: [*]const u8, author_len: u32, label: [*]const u8, label_len: u32, changes: u32, applied: u32 };

export fn swz_step_at(h: *Handle, i: u32, out: *StepInfo) c_int {
    if (i >= h.s.steps.items.len) {
        msg.set("the journal has {d} steps; step {d} does not exist", .{ h.s.steps.items.len, i });
        return 1;
    }
    const st = h.s.steps.items[i];
    out.* = .{ .author_kind = @intFromEnum(st.kind), .author = st.author.ptr, .author_len = @intCast(st.author.len), .label = st.label.ptr, .label_len = @intCast(st.label.len), .changes = @intCast(st.changes.items.len), .applied = @intFromBool(i < h.s.applied) };
    return 0;
}

// ---- changes (inside a step) --------------------------------------------------------------------------------------------

export fn swz_set_words(h: *Handle, id: u32, first: u32, values: [*]const u32, count: u32) c_int {
    defer h.stale();
    return ok(h.s.setWords(id, first, values[0..count]));
}
export fn swz_set_name(h: *Handle, id: u32, name: [*]const u8, len: u32) c_int {
    defer h.stale();
    return ok(h.s.setName(id, name[0..len]));
}
export fn swz_set_link(h: *Handle, id: u32, k: u32, name: [*]const u8, len: u32) c_int {
    defer h.stale();
    return ok(h.s.setLink(id, k, name[0..len]));
}
export fn swz_set_string(h: *Handle, id: u32, k: u32, text: [*]const u8, len: u32) c_int {
    defer h.stale();
    return ok(h.s.setString(id, k, text[0..len]));
}
export fn swz_place(h: *Handle, id: u32, x: i32, y: i32, width: i32) c_int {
    defer h.stale();
    return ok(h.s.place(id, x, y, width));
}
export fn swz_set_bypass(h: *Handle, id: u32, on: c_int) c_int {
    defer h.stale();
    return ok(h.s.setBypass(id, on != 0));
}
export fn swz_set_hide(h: *Handle, id: u32, on: c_int) c_int {
    defer h.stale();
    return ok(h.s.setHide(id, on != 0));
}

/// Add an operator of a werkkzeug3 class with the parameters a new operator has in werkkzeug3's own panel.
export fn swz_add_op(h: *Handle, class: u32, page: u32, x: i32, y: i32, width: i32, name: [*]const u8, name_len: u32, id_out: *u32) c_int {
    defer h.stale();
    const cls = table.byId(class) orelse {
        msg.set("0x{x} is not a class of werkkzeug3", .{class});
        return 1;
    };
    var words: [256]u32 = undefined;
    const n = kfile.convData(cls.conv);
    table.defaultWords(cls, words[0..n]);
    id_out.* = h.s.addOp(.{ .class = class, .conv = cls.conv, .page = page, .x = x, .y = y, .width = width, .words = words[0..n], .name = name[0..name_len] }) catch return 1;
    return 0;
}
export fn swz_remove_op(h: *Handle, id: u32) c_int {
    defer h.stale();
    return ok(h.s.removeOp(id));
}
export fn swz_add_page(h: *Handle, name: [*]const u8, len: u32, index_out: *u32) c_int {
    defer h.stale();
    index_out.* = h.s.addPage(name[0..len]) catch return 1;
    return 0;
}
export fn swz_rename_page(h: *Handle, page: u32, name: [*]const u8, len: u32) c_int {
    defer h.stale();
    return ok(h.s.renamePage(page, name[0..len]));
}
export fn swz_remove_page(h: *Handle, page: u32) c_int {
    defer h.stale();
    return ok(h.s.removePage(page));
}

/// Inside a step: a procedure the fitter found, laid on a page as operators (src/fit.zig).
/// The relief a fit placed beside the procedure whose picture is `picture` (row 1022): its operator's id, and the
/// heights that are its deepest point, its surface and its highest point. 1 when the picture has none.
export fn swz_fitted_relief(h: *Handle, picture: u32, relief_out: *u32, levels_out: *[3]f32) c_int {
    const r = fit.fittedRelief(&h.s.doc, picture) orelse return 1;
    relief_out.* = r;
    levels_out.* = fit.relief_levels;
    return 0;
}

export fn swz_place_procedure(h: *Handle, page: u32, name: [*]const u8, name_len: u32, script: [*]const u8, len: usize, replace: c_int, root_out: *u32) c_int {
    defer h.stale();
    root_out.* = fit.place(&h.s, page, name[0..name_len], script[0..len], replace != 0) catch return 1;
    return 0;
}

// ---- a place, tried before it is taken ---------------------------------------------------------------------------------

pub const PlaceCheck = extern struct {
    /// What the editor's rules would say of the operator at that place: 0, or why it would not be drawn.
    why: u32,
    /// How many operators it would take (the row right above), and how many would take it (the row right below).
    inputs: u32,
    takers: u32,
    /// How many other operators the rules would then mark that they do not mark now, and how many they would
    /// no longer mark.
    newly_marked: u32,
    newly_cleared: u32,
    /// The first eight ids of each, for a front end that shows them.
    input_ids: [8]u32,
    taker_ids: [8]u32,
    marked_ids: [8]u32,
};

/// Try a place without taking it: for the operator `id`, or with id 0 for a new operator of `class` on
/// `page`. Returns 1 with the sentence when werkkzeug3's editor refuses the place itself (outside the page,
/// or a cell another operator stands on). Otherwise 0, and *out says what the connection rules would make of
/// it there. The document is as it was when the call returns; nothing is journalled.
export fn swz_place_check(h: *Handle, id: u32, class: u32, page: u32, x: i32, y: i32, width: i32, out: *PlaceCheck) c_int {
    const d = &h.s.doc;
    out.* = std.mem.zeroes(PlaceCheck);
    if (h.s.open != null) {
        msg.set("a step is open; commit or cancel it before trying a place", .{});
        return 1;
    }
    // the connections as they are, worked out before anything is tried
    const before = h.connected() catch return 1;
    var at: usize = undefined;
    var saved: [3]u32 = undefined;
    if (id != 0) { // ids start at 1
        at = d.indexOfId(id) orelse {
            msg.set("there is no operator {d}", .{id});
            return 1;
        };
        const o = d.ops.items[at];
        journal.checkPlace(d, o.page, o.scratch, at, x, y, width) catch return 1;
    } else {
        const cls = table.byId(class) orelse {
            msg.set("0x{x} is not a class of werkkzeug3", .{class});
            return 1;
        };
        if (page >= d.pages.items.len) {
            msg.set("there is no page {d}", .{page});
            return 1;
        }
        const scratch: u32 = if (d.version >= 3 and d.pages.items[page].showsScratch()) 1 else 0;
        journal.checkPlace(d, page, scratch, null, x, y, width) catch return 1;
        at = d.ops.items.len;
        d.ops.append(d.a, .{ .id = 0xffffffff, .class = class, .page = page, .conv = cls.conv, .scratch = scratch }) catch {
            msg.set("out of memory for the trial", .{});
            return 1;
        };
    }
    {
        const o = &d.ops.items[at];
        saved = .{ o.x, o.y, o.width };
        o.x = @bitCast(x);
        o.y = @bitCast(y);
        o.width = @bitCast(width);
    }
    var trial_or = graph.connect(d);
    {
        const o = &d.ops.items[at];
        o.x = saved[0];
        o.y = saved[1];
        o.width = saved[2];
    }
    if (trial_or) |*trial| {
        defer trial.deinit();
        out.why = @intFromEnum(trial.why[at]);
        const ins = trial.inputs(at);
        out.inputs = @intCast(ins.len);
        for (ins[0..@min(ins.len, 8)], 0..) |q, k| out.input_ids[k] = d.ops.items[q].id;
        const known = before.why.len; // without the trial operator itself
        for (0..d.ops.items.len) |j| {
            if (j == at) continue;
            for (trial.inputs(j)) |q| {
                if (q != at) continue;
                if (out.takers < 8) out.taker_ids[out.takers] = d.ops.items[j].id;
                out.takers += 1;
                break;
            }
            if (j >= known) continue;
            const was = before.why[j] != .none;
            const is = trial.why[j] != .none;
            if (is and !was) {
                if (out.newly_marked < 8) out.marked_ids[out.newly_marked] = d.ops.items[j].id;
                out.newly_marked += 1;
            } else if (was and !is) out.newly_cleared += 1;
        }
    } else |_| {
        if (id == 0) _ = d.ops.pop();
        return 1;
    }
    if (id == 0) _ = d.ops.pop();
    return 0;
}

/// The operators that step `step` of the journal touches, each once: ids[k] with kinds[k] 1 changed, 2 added,
/// 3 removed. Returns how many there are (it may be more than `max`), or -1 with a message.
export fn swz_step_ops(h: *Handle, step: u32, ids: [*]u32, kinds: [*]u32, max: u32) i64 {
    if (step >= h.s.steps.items.len) {
        msg.set("the journal has {d} steps; step {d} does not exist", .{ h.s.steps.items.len, step });
        return -1;
    }
    const k: [*]journal.Touch = @ptrCast(kinds);
    return @intCast(h.s.touched(step, ids[0..max], k[0..max]));
}

/// The step a comparison is about: a waiting suggestion, else the last applied step; -1 when there is none.
export fn swz_compared_step(h: *Handle) i64 {
    return if (h.s.compared()) |i| @intCast(i) else -1;
}

/// The texture's operators as a packed graph on the other side of that step: with a waiting suggestion, as
/// they would be when it is taken; otherwise as they were before the last applied step. The document is as it
/// was when the call returns.
export fn swz_graph_pack_across(h: *Handle, id: u32, out: *?[*]u8, len: *usize) c_int {
    h.s.acrossBegin() catch return 1;
    h.stale();
    defer {
        h.s.acrossEnd();
        h.stale();
    }
    var f = flatOf(h, id) catch return 1;
    defer f.deinit();
    const t = stg.pack(&f) catch return 1;
    give(t, out, len);
    return 0;
}

// ---- textures -------------------------------------------------------------------------------------------------------------

/// The ids of the named operators that stand for a texture the editor's rules allow to be drawn, in the order
/// of werkkzeug3's store list (by name). The caller frees *ids with swz_free.
export fn swz_textures(h: *Handle, ids: *?[*]u32, count: *u32) c_int {
    const net = h.connected() catch return 1;
    const d = &h.s.doc;
    const out = alloc.alloc(u32, @max(net.stores.len, 1)) catch {
        msg.set("out of memory for the list of textures", .{});
        return 1;
    };
    var n: u32 = 0;
    for (net.stores) |oi| {
        if (graph.isTexture(d, net, oi)) {
            out[n] = d.ops.items[oi].id;
            n += 1;
        }
    }
    ids.* = out.ptr;
    count.* = n;
    return 0;
}

pub const Limits = extern struct {
    memory_mb: u32,
    seconds: f64,
    /// 0 a graph with a Text operator is refused by name; 1 Text hands its input on and the picture says how many did
    text_rule: u32,
    /// 0 draw in this process; 1 draw in a process of its own (the time limit then also ends a running operator)
    apart: u32,
    /// the side, in pixels, of the picture that operators without a size of their own are drawn at; 0 is 512
    canvas: u32 = 0,
    /// the bits of each channel of the picture handed out: 8, or 16; 0 is 8
    bits: u32 = 0,
};

/// `rgba` holds width * height * 4 samples: one byte each at 8 bits, two bytes each (the low byte first) at 16.
pub const Picture = extern struct { width: u32, height: u32, rgba: ?[*]u8, ops: u32, text_handed_on: u32, seconds: f64, peak_bytes: u64, bits: u32 = 8 };

fn limits(l: *const Limits) msg.Refused!render.Limits {
    if (l.text_rule > 1) return msg.refuse("the text rule is 0 (draw) or 1 (hand on), not {d}", .{l.text_rule});
    return .{ .memory_mb = l.memory_mb, .seconds = l.seconds, .text = @enumFromInt(l.text_rule), .canvas = l.canvas, .bits = if (l.bits == 0) 8 else if (l.bits > 255) 255 else @intCast(l.bits) };
}

fn drawFlat(f: *const graph.Flat, l: *const Limits, out: *Picture) c_int {
    const lim = limits(l) catch return 1;
    var pic = (if (l.apart != 0) render.drawApart(alloc, f, lim) else render.draw(alloc, f, lim)) catch return 1;
    out.* = .{ .width = pic.w, .height = pic.h, .rgba = pic.rgba.ptr, .ops = pic.ops, .text_handed_on = pic.text_handed_on, .seconds = pic.seconds, .peak_bytes = pic.peak_bytes, .bits = pic.bits };
    pic.rgba = &.{};
    return 0;
}

fn flatOf(h: *Handle, id: u32) msg.Refused!graph.Flat {
    const net = try h.connected();
    const i = h.s.doc.indexOfId(id) orelse return msg.refuse("there is no operator {d}", .{id});
    return graph.collect(&h.s.doc, net, @intCast(i));
}

/// Draw the texture the operator `id` stands for. The caller frees out->rgba with swz_free.
export fn swz_draw(h: *Handle, id: u32, l: *const Limits, out: *Picture) c_int {
    var f = flatOf(h, id) catch return 1;
    defer f.deinit();
    return drawFlat(&f, l, out);
}

/// The texture's operators as typed text (the form the stereo texture module reads).
export fn swz_graph_text(h: *Handle, id: u32, out: *?[*]u8, len: *usize) c_int {
    var f = flatOf(h, id) catch return 1;
    defer f.deinit();
    const t = stg.printText(&f) catch return 1;
    give(t, out, len);
    return 0;
}

/// The texture's operators as a packed graph (STG2).
export fn swz_graph_pack(h: *Handle, id: u32, out: *?[*]u8, len: *usize) c_int {
    var f = flatOf(h, id) catch return 1;
    defer f.deinit();
    const t = stg.pack(&f) catch return 1;
    give(t, out, len);
    return 0;
}

/// How many operators the texture of `id` has, or -1 with a message.
export fn swz_graph_size(h: *Handle, id: u32) i64 {
    var f = flatOf(h, id) catch return -1;
    defer f.deinit();
    return @intCast(f.nodes.items.len);
}

/// Draw a graph given as typed text or as a packed graph.
export fn swz_draw_graph(bytes: [*]const u8, len: usize, l: *const Limits, out: *Picture) c_int {
    var f = stg.parse(alloc, bytes[0..len]) catch return 1;
    defer f.deinit();
    return drawFlat(&f, l, out);
}

/// Typed text to a packed graph, or a packed graph to typed text (to_text != 0).
export fn swz_graph_convert(bytes: [*]const u8, len: usize, to_text: c_int, out: *?[*]u8, out_len: *usize) c_int {
    var f = stg.parse(alloc, bytes[0..len]) catch return 1;
    defer f.deinit();
    const t = (if (to_text != 0) stg.printText(&f) else stg.pack(&f)) catch return 1;
    give(t, out, out_len);
    return 0;
}

// ---- stereo ---------------------------------------------------------------------------------------------------------------

pub const StereoValues = extern struct {
    kind: u32,
    first: u32,
    second: u32,
    luma: u32,
    edge_cut: u32,
    behind: f32,
    front: f32,
    deepest: u32,
    surface: u32,
    highest: u32,
    source: ?[*]const u8,
    source_len: u32,
};

/// What makes the document stereo; kind 0 when it is not. `source` is good until the next change.
export fn swz_stereo(h: *Handle, out: *StereoValues) void {
    const st = h.s.doc.stereo;
    out.* = .{
        .kind = @intFromEnum(st.kind),
        .first = st.first,
        .second = st.second,
        .luma = @intFromBool(st.luma),
        .edge_cut = @intFromBool(st.edge_cut),
        .behind = st.depth[0],
        .front = st.depth[1],
        .deepest = @intFromFloat(st.depth[2]),
        .surface = @intFromFloat(st.depth[3]),
        .highest = @intFromFloat(st.depth[4]),
        .source = if (st.source.len != 0) st.source.ptr else null,
        .source_len = @intCast(st.source.len),
    };
}

/// Inside a step: say what makes the document stereo, as a whole. Kind 0 makes it a document as werkkzeug3 knows it.
export fn swz_set_stereo(h: *Handle, v: *const StereoValues) c_int {
    if (v.kind > 3) return ok(msg.refuse("the stereo kind is 0 (none), 1 (relief), 2 (pair) or 3 (photograph), not {d}", .{v.kind}));
    if (v.deepest > 255 or v.surface > 255 or v.highest > 255) return ok(journal.checkDepth(.{ 0, 0, 256, 256, 256 }));
    const st: kfile.Stereo = .{
        .kind = @enumFromInt(v.kind),
        .first = v.first,
        .second = v.second,
        .luma = v.luma != 0,
        .edge_cut = v.edge_cut != 0,
        .depth = .{ v.behind, v.front, @floatFromInt(v.deepest), @floatFromInt(v.surface), @floatFromInt(v.highest) },
        .source = if (v.source) |p| @constCast(p[0..v.source_len]) else &.{},
    };
    return ok(h.s.setStereo(st));
}

fn jobOf(h: *Handle, eye_width: u32) msg.Refused![]u8 {
    const net = try h.connected();
    return stereo.jobOfDoc(alloc, &h.s.doc, net, eye_width);
}

/// What a drawing process needs to draw the document's two eyes (swz_draw_stereo_job, swz-draw). eye_width is the
/// width, in the picture's own pixels, of the eye the picture is shown in; 0 is the picture's own width.
export fn swz_stereo_job(h: *Handle, eye_width: u32, out: *?[*]u8, len: *usize) c_int {
    const j = jobOf(h, eye_width) catch return 1;
    give(j, out, len);
    return 0;
}

pub const PairOut = extern struct {
    pair: Picture, // full side by side: 2 * eye_width by height, the left eye first
    eye_width: u32,
    cut: u32,
    behind_px: f32,
    front_px: f32,
};

fn givePair(p: *stereo.Pair, out: *PairOut) void {
    out.* = .{
        .pair = .{ .width = 2 * p.eye_w, .height = p.h, .rgba = p.rgba.ptr, .ops = p.ops, .text_handed_on = p.text_handed_on, .seconds = p.seconds, .peak_bytes = p.peak_bytes, .bits = p.bits },
        .eye_width = p.eye_w,
        .cut = p.cut,
        .behind_px = p.sunk_px,
        .front_px = p.pop_px,
    };
    p.rgba = &.{};
}

export fn swz_draw_stereo_job(bytes: [*]const u8, len: usize, l: *const Limits, out: *PairOut) c_int {
    const lim = limits(l) catch return 1;
    var p = (if (material.isJob(bytes[0..len])) material.drawJob(alloc, bytes[0..len], lim, l.apart != 0) else stereo.drawJob(alloc, bytes[0..len], lim, l.apart != 0)) catch return 1;
    givePair(&p, out);
    return 0;
}

/// Draw the document's two eyes. The caller frees out->pair.rgba with swz_free.
export fn swz_draw_stereo(h: *Handle, eye_width: u32, l: *const Limits, out: *PairOut) c_int {
    const j = jobOf(h, eye_width) catch return 1;
    defer alloc.free(j);
    return swz_draw_stereo_job(j.ptr, j.len, l, out);
}

/// 1 when the bytes are a stereo job (what swz_stereo_job gives), 0 for anything else.
export fn swz_is_stereo_job(bytes: [*]const u8, len: usize) c_int {
    return @intFromBool(stereo.isJob(bytes[0..len]) or material.isJob(bytes[0..len]));
}

// ---- the material view --------------------------------------------------------------------------------------------

pub const MaterialView = extern struct {
    /// 0 a sphere, 1 a plane, 2 a cube
    shape: u32,
    /// 1 two cameras (the pair is the two eyes); 0 one camera in the middle (the two halves are the same picture)
    two_cameras: u32,
    eye_width: u32,
    height: u32,
    /// how the object is turned, in turns
    yaw: f32,
    pitch: f32,
    /// the deepest point of the relief below the surface, in parts of the object's radius (0 to 0.5)
    relief: f32,
    repeats: u32,
    /// 1 one ray a pixel, 2 four
    quality: u32,
    /// where the document names no relief for the picture: 0 by the rule (a modern operator's height is its alpha,
    /// any other picture's is its brightness), 1 the picture's brightness, 2 its alpha
    relief_from: u32 = 0,
};

fn viewOf(v: *const MaterialView) msg.Refused!material.View {
    if (v.shape > 2) return msg.refuse("the material view's shape is 0 (a sphere), 1 (a plane) or 2 (a cube), not {d}", .{v.shape});
    if (v.relief_from > 2) return msg.refuse("the material view's relief is read 0 (by the rule), 1 (from the picture's brightness) or 2 (from its alpha), not {d}", .{v.relief_from});
    return .{ .shape = @enumFromInt(v.shape), .two_cameras = v.two_cameras != 0, .eye_w = v.eye_width, .h = v.height, .yaw = v.yaw, .pitch = v.pitch, .relief = v.relief, .repeats = v.repeats, .quality = v.quality, .relief_alpha = v.relief_from == 2 };
}

/// What a drawing process needs to draw the material view of operator `id` (swz_draw_stereo_job, swz-draw): the
/// texture on a lit sphere, plane or cube with its relief, seen by two cameras. The answer is a pair, the left
/// eye first.
export fn swz_material_job(h: *Handle, id: u32, v: *const MaterialView, out: *?[*]u8, len: *usize) c_int {
    const view = viewOf(v) catch return 1;
    const net = h.connected() catch return 1;
    const j = material.jobOfDoc(alloc, &h.s.doc, net, id, view, v.relief_from == 0) catch return 1;
    give(j, out, len);
    return 0;
}

/// The scene's own numbers, for whoever predicts where a point must fall: the cameras' distance to the window
/// (the plane of no parallax, through the object's centre), half the window's height, how far apart the cameras
/// are, the wall's distance, the sphere's radius, half the plane's side, half the cube's side.
export fn swz_material_scene(out: *[7]f32) void {
    out.* = .{ material.distance, material.half_height, material.interaxial, material.wall, material.sphere_radius, material.plane_half, material.cube_half };
}

/// A stereo picture for viewing: a PNG with the registered chunk sTER (the file name ends in .pns).
export fn swz_pns(rgba: [*]const u8, eye_width: u32, height: u32, out: *?[*]u8, len: *usize) c_int {
    const b = stereo.pns(alloc, eye_width, height, rgba[0 .. @as(usize, eye_width) * 2 * height * 4]) catch return 1;
    give(b, out, len);
    return 0;
}

/// Read a written stereo picture back as a reader must: every chunk's checksum, sTER right after the header.
/// The same for a pair of 8 or 16 bits a channel (at 16: two bytes a sample, the low byte first; the file says in
/// sBIT that fifteen bits are significant).
export fn swz_pns_bits(rgba: [*]const u8, eye_width: u32, height: u32, bits: u32, out: *?[*]u8, len: *usize) c_int {
    if (bits != 8 and bits != 16) return ok(msg.refuse("a picture is written with 8 or 16 bits a channel, not {d}", .{bits}));
    const b = stereo.pnsBits(alloc, eye_width, height, rgba[0 .. @as(usize, eye_width) * 2 * height * (bits / 2)], @intCast(bits)) catch return 1;
    give(b, out, len);
    return 0;
}

/// One picture (not a pair) as a PNG of 8 or 16 bits a channel.
export fn swz_png_bits(rgba: [*]const u8, width: u32, height: u32, bits: u32, out: *?[*]u8, len: *usize) c_int {
    if (bits != 8 and bits != 16) return ok(msg.refuse("a picture is written with 8 or 16 bits a channel, not {d}", .{bits}));
    const b = stereo.pngBits(alloc, width, height, rgba[0 .. @as(usize, width) * height * (bits / 2)], @intCast(bits)) catch return 1;
    give(b, out, len);
    return 0;
}

pub const PnsInfo = extern struct { eye_width: u32, height: u32, mode: u32, bits: u32, significant: u32, red_levels: u32, beyond_eight: u64 };

/// Read a stereo PNG back with what its samples hold: the bits of a sample, how many the file says are
/// significant (0: not said), how many values red takes in the left eye and how many sixteen-bit samples hold
/// more than eight bits (both 0 where the data is not stored as this program writes it).
export fn swz_pns_info(bytes: [*]const u8, len: usize, out: *PnsInfo) c_int {
    const i = stereo.pnsCheck(bytes[0..len]) catch return 1;
    out.* = .{ .eye_width = i.eye_w, .height = i.h, .mode = i.mode, .bits = i.bits, .significant = i.significant, .red_levels = i.red_levels, .beyond_eight = i.beyond_eight };
    return 0;
}

/// The bits of each channel of the pictures the document gives: 8 or 16.
export fn swz_bits(h: *Handle) u32 {
    return h.s.doc.bits;
}

/// Inside a step: 8 or 16 bits a channel for the document's pictures.
export fn swz_set_bits(h: *Handle, bits: u32) c_int {
    return ok(h.s.setBits(bits));
}

export fn swz_pns_check(bytes: [*]const u8, len: usize, eye_width: *u32, height: *u32, mode: *u32) c_int {
    const i = stereo.pnsCheck(bytes[0..len]) catch return 1;
    eye_width.* = i.eye_w;
    height.* = i.h;
    mode.* = i.mode;
    return 0;
}
