//! front: what a front end with a window needs above the core's C interface, kept here so that every front
//! end (the KDE editor today, a page in a browser later) shows the same panel and gives partners the same
//! tools: the logic lives on this side, a front end draws it. C interface: include/stereo_werkkzeug_front.h.
//!
//!   the panel     an operator class's parameter panel as fields a window can draw: werkkzeug3's own lines
//!                 (WinPara::Edit* in winpara.cpp, read through the operator table), each with its label, its
//!                 words, its range and its choices
//!   the partners  one call of a partner's tool on the document the front end holds (src/partners.zig)
//!
//! Like the partners' server this file goes through the core's C interface only.
//!
//! Licence: BSD 2-clause, see LICENSE.txt. The operators and their panels are Farbrausch's.
const std = @import("std");
const partners = @import("partners.zig");
const c = partners.c;

const gpa = std.heap.c_allocator;

// ---- the panel ------------------------------------------------------------------------------------------------------

pub const FieldKind = enum(u32) {
    whole = 0, // one parameter word, a whole number
    decimal = 1, // one parameter word, a single-precision number
    colour = 2, // one parameter word, 0xaarrggbb
    choice = 3, // `bits` bits of a word from `shift`: one of the field's choices
    toggle = 4, // one choice of two whose first has no name: on or off, named by the second
    bits = 5, // `bits` bits of a word, each on or off (werkkzeug3's mask)
    link = 6, // the name of another operator: link number `word`
    string = 7, // string number `word`
    note = 8, // a line this panel only names (a group's heading, a spline, a button)
};

pub const Field = extern struct {
    kind: u32,
    line: u32,
    word: u32,
    shift: u32,
    bits: u32,
    min: f64,
    max: f64,
    step: f64,
    choices: u32,
};

pub const Line = extern struct {
    /// The panel's own label, without werkkzeug3's marks in front of it.
    label: [*:0]const u8,
    kind: u32, // SWZ_PARAM_*
    first_field: u32,
    field_count: u32,
    /// werkkzeug3 marks it as a value an animation can drive.
    animated: u32,
    /// How many more lines the panel has for the same words under the same label (it shows one of them).
    more: u32,
};

const Choice = struct { text: []const u8, value: u32 };
const Panel = struct {
    lines: []Line = &.{},
    fields: []Field = &.{},
    /// For field f: choices[first_choice[f] .. first_choice[f + 1]].
    first_choice: []u32 = &.{},
    choices: []Choice = &.{},
    built: bool = false,
};

var panels: []Panel = &.{};

/// werkkzeug3's label rule (WinPara::Label): a leading "*" marks an animated value, and one digit may follow it.
fn plainLabel(label: []const u8) struct { text: []const u8, animated: bool } {
    if (label.len == 0 or label[0] != '*') return .{ .text = label, .animated = false };
    var t = label[1..];
    if (t.len != 0 and t[0] >= '0' and t[0] <= '9') t = t[1..];
    return .{ .text = t, .animated = true };
}

const Builder = struct {
    lines: std.ArrayList(Line) = .empty,
    fields: std.ArrayList(Field) = .empty,
    first_choice: std.ArrayList(u32) = .empty,
    choices: std.ArrayList(Choice) = .empty,

    fn field(b: *Builder, f: Field) !void {
        try b.first_choice.append(gpa, @intCast(b.choices.items.len));
        try b.fields.append(gpa, f);
    }

    /// werkkzeug3's choice text (sControl in _gui.cpp): groups parted by ":", each "*N" (the first bit), then
    /// the choices parted by "|"; a group holds as many bits as its choices need.
    fn groups(b: *Builder, line: u32, word: u32, text: []const u8) !void {
        var it = std.mem.splitScalar(u8, text, ':');
        while (it.next()) |group_raw| {
            var g = group_raw;
            while (g.len != 0 and (g[0] == '#' or g[0] == '\n')) g = g[1..];
            var shift: u32 = 0;
            if (g.len != 0 and g[0] == '*') {
                g = g[1..];
                var n: usize = 0;
                while (n < g.len and g[n] >= '0' and g[n] <= '9') n += 1;
                shift = std.fmt.parseInt(u32, g[0..n], 10) catch 0;
                g = g[n..];
            }
            if (g.len != 0 and g[0] == '+') {
                g = g[1..];
                while (g.len != 0 and g[0] >= '0' and g[0] <= '9') g = g[1..];
            }
            const from = b.choices.items.len;
            var cit = std.mem.splitScalar(u8, g, '|');
            var value: u32 = 0;
            while (cit.next()) |ch| : (value += 1) try b.choices.append(gpa, .{ .text = ch, .value = value });
            const count: u32 = @intCast(b.choices.items.len - from);
            var bits: u32 = 1;
            while ((@as(u32, 1) << @intCast(bits)) < count) bits += 1;
            const two_unnamed_first = count == 2 and b.choices.items[from].text.len == 0;
            try b.first_choice.append(gpa, @intCast(from));
            try b.fields.append(gpa, .{
                .kind = @intFromEnum(if (two_unnamed_first) FieldKind.toggle else FieldKind.choice),
                .line = line,
                .word = word,
                .shift = shift,
                .bits = bits,
                .min = 0,
                .max = @floatFromInt(count - 1),
                .step = 1,
                .choices = count,
            });
        }
    }
};

fn build(ci_index: u32) !Panel {
    var ci: c.swz_class_info_t = undefined;
    if (c.swz_class_at(ci_index, &ci) != 0) return error.NoClass;
    // how many parameter words an operator of this class has: the low byte of its convention word
    const word_count: usize = ci.conv & 0xff;
    var b: Builder = .{};
    var k: u32 = 0;
    while (k < ci.param_count) : (k += 1) {
        var p: c.swz_param_info_t = undefined;
        if (c.swz_class_param(ci_index, k, &p) != 0) return error.NoClass;
        if (p.kind == c.SWZ_PARAM_DEFAULTS) continue; // a new operator's values, not a line
        const pl = plainLabel(std.mem.sliceTo(p.label, 0));
        const is_words = partners.isWordLine(p.kind) and p.offset >= 0;
        const zones: u32 = if (p.kind == c.SWZ_PARAM_MASK) 1 else @intCast(@max(p.zones, 1));
        if (is_words) {
            // the same label for the same words is one line, however many the panel has for it
            var again = false;
            for (b.lines.items) |*l| {
                if (!partners.isWordLine(l.kind) or l.field_count == 0) continue;
                const f0 = b.fields.items[l.first_field];
                const l_zones: u32 = if (l.kind == c.SWZ_PARAM_MASK) 1 else l.field_count;
                if (f0.word == @as(u32, @intCast(p.offset)) and (l_zones == zones or l.kind == c.SWZ_PARAM_FLAGS or l.kind == c.SWZ_PARAM_CYCLE) and l.kind == p.kind and std.mem.eql(u8, std.mem.sliceTo(l.label, 0), pl.text)) {
                    l.more += 1;
                    again = true;
                    break;
                }
            }
            if (again) continue;
        }
        const line_no: u32 = @intCast(b.lines.items.len);
        const first: u32 = @intCast(b.fields.items.len);
        const label_z = try gpa.dupeZ(u8, pl.text);
        const base: Field = .{ .kind = 0, .line = line_no, .word = @intCast(@max(p.offset, 0)), .shift = 0, .bits = 32, .min = p.min, .max = p.max, .step = p.step, .choices = 0 };
        switch (p.kind) {
            c.SWZ_PARAM_INT, c.SWZ_PARAM_FLOAT, c.SWZ_PARAM_ANGLES, c.SWZ_PARAM_POS2D, c.SWZ_PARAM_RGBA => {
                var z: u32 = 0;
                while (z < zones) : (z += 1) {
                    var f = base;
                    f.word += z;
                    f.kind = @intFromEnum(switch (partners.wordKind(&ci, f.word, word_count, p.kind)) {
                        .int => FieldKind.whole,
                        .float => FieldKind.decimal,
                        .colour => FieldKind.colour,
                    });
                    try b.field(f);
                }
            },
            c.SWZ_PARAM_BOOLEAN => {
                var f = base;
                f.kind = @intFromEnum(FieldKind.toggle);
                f.bits = 1;
                try b.field(f);
            },
            c.SWZ_PARAM_CYCLE, c.SWZ_PARAM_FLAGS => try b.groups(line_no, base.word, std.mem.sliceTo(p.choices, 0)),
            c.SWZ_PARAM_MASK => {
                var f = base;
                f.kind = @intFromEnum(FieldKind.bits);
                f.bits = @intCast(@min(@max(p.zones, 1), 32));
                try b.first_choice.append(gpa, @intCast(b.choices.items.len));
                // one letter per row of eight bits (werkkzeug3's "picks")
                for (std.mem.sliceTo(p.choices, 0), 0..) |_, i| try b.choices.append(gpa, .{ .text = std.mem.sliceTo(p.choices, 0)[i .. i + 1], .value = @intCast(i) });
                f.choices = @intCast(std.mem.sliceTo(p.choices, 0).len);
                try b.fields.append(gpa, f);
            },
            c.SWZ_PARAM_LINK => {
                var f = base;
                f.kind = @intFromEnum(FieldKind.link);
                try b.field(f);
            },
            c.SWZ_PARAM_STRING, c.SWZ_PARAM_FILE, c.SWZ_PARAM_TEXT => {
                var f = base;
                f.kind = @intFromEnum(FieldKind.string);
                try b.field(f);
            },
            else => {
                var f = base;
                f.kind = @intFromEnum(FieldKind.note);
                try b.field(f);
            },
        }
        try b.lines.append(gpa, .{
            .label = label_z.ptr,
            .kind = p.kind,
            .first_field = first,
            .field_count = @intCast(b.fields.items.len - first),
            .animated = @intFromBool(pl.animated),
            .more = 0,
        });
    }
    try b.first_choice.append(gpa, @intCast(b.choices.items.len));
    return .{ .lines = b.lines.items, .fields = b.fields.items, .first_choice = b.first_choice.items, .choices = b.choices.items, .built = true };
}

fn panelOf(ci_index: u32) ?*const Panel {
    const n = c.swz_class_count();
    if (ci_index >= n) return null;
    if (panels.len == 0) {
        panels = gpa.alloc(Panel, n) catch return null;
        for (panels) |*p| p.* = .{};
    }
    if (!panels[ci_index].built) panels[ci_index] = build(ci_index) catch return null;
    return &panels[ci_index];
}

/// How many lines the panel of class number `class_index` has; 0 for a class that is not there.
export fn swz_panel_lines(class_index: u32) u32 {
    const p = panelOf(class_index) orelse return 0;
    return @intCast(p.lines.len);
}

export fn swz_panel_line(class_index: u32, k: u32, out: *Line) c_int {
    const p = panelOf(class_index) orelse return 1;
    if (k >= p.lines.len) return 1;
    out.* = p.lines[k];
    return 0;
}

/// Field number `f` of the class's panel (a line's fields are first_field .. first_field + field_count - 1).
export fn swz_panel_field(class_index: u32, f: u32, out: *Field) c_int {
    const p = panelOf(class_index) orelse return 1;
    if (f >= p.fields.len) return 1;
    out.* = p.fields[f];
    return 0;
}

/// Choice number `n` of a field: its name as werkkzeug3 writes it (not zero-terminated) and the value the
/// field's bits hold for it.
export fn swz_panel_choice(class_index: u32, f: u32, n: u32, text: *[*]const u8, len: *u32, value: *u32) c_int {
    const p = panelOf(class_index) orelse return 1;
    if (f >= p.fields.len) return 1;
    const from = p.first_choice[f];
    const to = p.first_choice[f + 1];
    if (n >= to - from) return 1;
    const ch = p.choices[from + n];
    text.* = ch.text.ptr;
    len.* = @intCast(ch.text.len);
    value.* = ch.value;
    return 0;
}

/// The class's number in the table (what the swz_panel_* functions take) from its werkkzeug3 id, or -1.
export fn swz_class_index(class_id: u32) i32 {
    var i: u32 = 0;
    const n = c.swz_class_count();
    while (i < n) : (i += 1) {
        var ci: c.swz_class_info_t = undefined;
        if (c.swz_class_at(i, &ci) == 0 and ci.id == class_id) return @intCast(i);
    }
    return -1;
}

// ---- the partners ---------------------------------------------------------------------------------------------------

pub const Host = extern struct {
    /// The person's kept choice: SWZ_MODE_*; SWZ_MODE_NOT_CHOSEN refuses every change, with all three offered.
    mode: u32,
    /// The project's file name, as project_info says it.
    project_name: [*:0]const u8,
    /// One sentence for a partner whose change is refused: how the person chooses with this front end.
    how_to_choose: [*:0]const u8,
    limits: c.swz_limits_t,
    user: ?*anyopaque,
    /// "Ask each time": ask the person about the suggestion that now waits, take or drop it (swz_take, swz_drop)
    /// and say which: SWZ_ASKED_*.
    ask: ?*const fn (user: ?*anyopaque) callconv(.c) u32,
    /// "Suggest only": a suggestion now waits.
    suggestion_waits: ?*const fn (user: ?*anyopaque) callconv(.c) void,
};

pub const AnswerC = extern struct {
    refused: u32,
    /// The answer as JSON text, or with `refused` the reason as a sentence. Free with swz_free.
    text: ?[*]u8,
    text_len: usize,
    /// A PNG as base64 when the tool made a picture, else null. Free with swz_free.
    png_base64: ?[*]u8,
    png_base64_len: usize,
};

var host_now: *const Host = undefined;

fn hostMode(_: partners.Alloc) partners.ModeRead {
    return switch (host_now.mode) {
        c.SWZ_MODE_APPLY_AND_SHOW, c.SWZ_MODE_SUGGEST_ONLY, c.SWZ_MODE_ASK_EACH_TIME => .{ .mode = host_now.mode },
        else => .not_chosen,
    };
}

fn hostAsk() partners.Asked {
    const f = host_now.ask orelse return .nobody;
    return switch (f(host_now.user)) {
        1 => .took,
        2 => .dropped,
        4 => .no_answer,
        else => .nobody,
    };
}

fn hostWaits() void {
    if (host_now.suggestion_waits) |f| f(host_now.user);
}

fn dupeOut(bytes: []const u8, ptr: *?[*]u8, len: *usize) bool {
    const m = gpa.alloc(u8, @max(bytes.len, 1)) catch return false;
    @memcpy(m[0..bytes.len], bytes);
    ptr.* = m.ptr;
    len.* = bytes.len;
    return true;
}

fn runTool(doc: *c.swz_doc, host: *const Host, partner: [*:0]const u8, tool: [*:0]const u8, args: [*]const u8, args_len: usize, split: ?*partners.Split, out: *AnswerC) c_int {
    out.* = .{ .refused = 0, .text = null, .text_len = 0, .png_base64 = null, .png_base64_len = 0 };
    const t = partners.toolByName(std.mem.sliceTo(tool, 0)) orelse return 1;
    var arena_state = std.heap.ArenaAllocator.init(gpa);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    var obj: ?std.json.ObjectMap = null;
    if (args_len != 0) {
        const parsed = std.json.parseFromSliceLeaky(std.json.Value, a, args[0..args_len], .{}) catch return 2;
        switch (parsed) {
            .object => |o| obj = o,
            .null => {},
            else => return 2,
        }
    }
    host_now = host;
    partners.st = .{
        .doc = doc,
        .project_name = std.mem.sliceTo(host.project_name, 0),
        .limits = host.limits,
        .how_to_choose = std.mem.sliceTo(host.how_to_choose, 0),
        .read_mode = hostMode,
        .ask = hostAsk,
        .suggestion_waits = hostWaits,
        .split = split,
    };
    const name = std.mem.sliceTo(partner, 0);
    const answer = partners.call(a, if (name.len != 0) name else "an unnamed partner", t, obj);
    if (answer.failed) return 3;
    out.refused = @intFromBool(answer.refused);
    if (!dupeOut(answer.text, &out.text, &out.text_len)) return 3;
    if (answer.image_base64) |b64| {
        if (!dupeOut(b64, &out.png_base64, &out.png_base64_len)) return 3;
    }
    return 0;
}

/// One call of a partner's tool on the document a front end holds. `partner` is the partner's own name (the
/// client's name), `tool` one of the partners' tools, `args` its arguments as JSON text (an object; empty text
/// stands for none). Returns 0 with the answer in *out; 1 when no tool has that name; 2 when the arguments are
/// not a JSON object; 3 when memory ran out. One call at a time: a front end that is asked in the middle of a
/// call (the ask function) lets no second call in until the first has returned.
export fn swz_partner_call(doc: *c.swz_doc, host: *const Host, partner: [*:0]const u8, tool: [*:0]const u8, args: [*]const u8, args_len: usize, out: *AnswerC) c_int {
    return runTool(doc, host, partner, tool, args, args_len, null, out);
}

pub const DrawBegun = extern struct {
    /// 1: the tool refused before any drawing; `text` is the reason as a sentence, and there is no graph.
    refused: u32,
    text: ?[*]u8,
    text_len: usize,
    /// The texture's operator, to hand to swz_partner_draw_end.
    id: u32,
    /// 1 when the partner asked that Text operators hand their input on.
    text_rule: u32,
    /// The texture as a packed graph for the drawing process. Free with swz_free.
    graph: ?[*]u8,
    graph_len: usize,
};

/// draw_texture in two halves, for a front end that must not stand still while a picture is drawn. The first
/// half finds the texture the arguments name and gives its packed graph; the front end draws that outside
/// its own thread (swz-draw) and hands the picture to swz_partner_draw_end, which answers as the tool does.
/// Returns as swz_partner_call does.
export fn swz_partner_draw_begin(doc: *c.swz_doc, host: *const Host, partner: [*:0]const u8, args: [*]const u8, args_len: usize, out: *DrawBegun) c_int {
    out.* = std.mem.zeroes(DrawBegun);
    var split: partners.Split = .{ .phase = .prepare };
    var answer: AnswerC = undefined;
    const rc = runTool(doc, host, partner, "draw_texture", args, args_len, &split, &answer);
    if (rc != 0) return rc;
    if (answer.png_base64) |p| c.swz_free(p);
    if (answer.refused != 0) {
        out.refused = 1;
        out.text = answer.text;
        out.text_len = answer.text_len;
        return 0;
    }
    if (answer.text) |p| c.swz_free(p);
    var bytes: [*c]u8 = null;
    var len: usize = 0;
    if (c.swz_graph_pack(doc, split.id, &bytes, &len) != 0) {
        out.refused = 1;
        if (!dupeOut(std.mem.sliceTo(c.swz_message(), 0), &out.text, &out.text_len)) return 3;
        return 0;
    }
    out.id = split.id;
    out.text_rule = split.text_rule;
    out.graph = bytes;
    out.graph_len = len;
    return 0;
}

/// draw_stereo in two halves, like draw_texture: the first gives the stereo job of this moment (in `graph`; `id`
/// is the eye width asked for), the front end draws it outside its own thread (swz-draw), and the second half
/// answers as the tool does from the two eyes that were drawn.
export fn swz_partner_stereo_begin(doc: *c.swz_doc, host: *const Host, partner: [*:0]const u8, args: [*]const u8, args_len: usize, out: *DrawBegun) c_int {
    out.* = std.mem.zeroes(DrawBegun);
    var split: partners.Split = .{ .phase = .prepare };
    var answer: AnswerC = undefined;
    const rc = runTool(doc, host, partner, "draw_stereo", args, args_len, &split, &answer);
    if (rc != 0) return rc;
    if (answer.png_base64) |p| c.swz_free(p);
    if (answer.refused != 0) {
        out.refused = 1;
        out.text = answer.text;
        out.text_len = answer.text_len;
        return 0;
    }
    if (answer.text) |p| c.swz_free(p);
    var bytes: [*c]u8 = null;
    var len: usize = 0;
    if (c.swz_stereo_job(doc, split.eye_width, &bytes, &len) != 0) {
        out.refused = 1;
        if (!dupeOut(std.mem.sliceTo(c.swz_message(), 0), &out.text, &out.text_len)) return 3;
        return 0;
    }
    out.id = split.eye_width;
    out.text_rule = split.text_rule;
    out.graph = bytes;
    out.graph_len = len;
    return 0;
}

/// draw_material in two halves, the same way: the first gives the material view's job of this moment in `graph`
/// (`id` is the texture), the front end draws it outside its own thread (swz-draw, at the document's bits), and
/// the second answers as the tool does from the two eyes that were drawn.
export fn swz_partner_material_begin(doc: *c.swz_doc, host: *const Host, partner: [*:0]const u8, args: [*]const u8, args_len: usize, out: *DrawBegun) c_int {
    out.* = std.mem.zeroes(DrawBegun);
    var split: partners.Split = .{ .phase = .prepare };
    var answer: AnswerC = undefined;
    const rc = runTool(doc, host, partner, "draw_material", args, args_len, &split, &answer);
    if (rc != 0) return rc;
    if (answer.png_base64) |p| c.swz_free(p);
    if (answer.refused != 0) {
        out.refused = 1;
        out.text = answer.text;
        out.text_len = answer.text_len;
        return 0;
    }
    if (answer.text) |p| c.swz_free(p);
    var bytes: [*c]u8 = null;
    var len: usize = 0;
    if (c.swz_material_job(doc, split.id, &split.view, &bytes, &len) != 0) {
        out.refused = 1;
        if (!dupeOut(std.mem.sliceTo(c.swz_message(), 0), &out.text, &out.text_len)) return 3;
        return 0;
    }
    out.id = split.id;
    out.text_rule = split.text_rule;
    out.graph = bytes;
    out.graph_len = len;
    return 0;
}

export fn swz_partner_material_end(doc: *c.swz_doc, host: *const Host, partner: [*:0]const u8, args: [*]const u8, args_len: usize, pair: *const c.swz_pair_t, out: *AnswerC) c_int {
    var split: partners.Split = .{ .phase = .finish, .pair = pair };
    return runTool(doc, host, partner, "draw_material", args, args_len, &split, out);
}

export fn swz_partner_stereo_end(doc: *c.swz_doc, host: *const Host, partner: [*:0]const u8, args: [*]const u8, args_len: usize, pair: *const c.swz_pair_t, out: *AnswerC) c_int {
    var split: partners.Split = .{ .phase = .finish, .pair = pair };
    return runTool(doc, host, partner, "draw_stereo", args, args_len, &split, out);
}

pub const FitBegun = extern struct {
    /// 1: refused before any fit; `text` is the reason as a sentence
    refused: u32,
    text: ?[*]u8,
    text_len: usize,
    /// SWZ_FIT_CHOSEN: the picture the person chose in the front end. SWZ_FIT_PHOTOGRAPH: the project's stereo
    /// photograph, one fit for each eye.
    which: u32,
    /// the name the partner asked for, zero-terminated; empty when the front end is to name the procedure
    name: [24]u8,
    /// what the partner asked of the fit: arguments for the fitter's adapter (swz-fit), each ended by a zero byte
    /// (--procedures, 4x2, --option, bands=7 ...); `args_len` bytes in all, 0 for a fit as the adapter starts it
    args: [320]u8,
    args_len: u32,
};

/// fit_picture in two halves: the first checks the call and says which picture is to be fitted; the front end
/// runs the fitter outside its own thread, where the person sees it and can stop it, and hands what the fitter
/// found to the second half, which lays it on its page as one step of the partner's, taken the person's way.
export fn swz_partner_fit_begin(doc: *c.swz_doc, host: *const Host, partner: [*:0]const u8, args: [*]const u8, args_len: usize, out: *FitBegun) c_int {
    out.* = std.mem.zeroes(FitBegun);
    var split: partners.Split = .{ .phase = .prepare };
    var answer: AnswerC = undefined;
    const rc = runTool(doc, host, partner, "fit_picture", args, args_len, &split, &answer);
    if (rc != 0) return rc;
    if (answer.png_base64) |p| c.swz_free(p);
    if (answer.refused != 0) {
        out.refused = 1;
        out.text = answer.text;
        out.text_len = answer.text_len;
        return 0;
    }
    if (answer.text) |p| c.swz_free(p);
    out.which = split.which;
    @memcpy(out.name[0..split.name_len], split.name[0..split.name_len]);
    @memcpy(out.args[0..split.fit_args_len], split.fit_args[0..split.fit_args_len]);
    out.args_len = @intCast(split.fit_args_len);
    return 0;
}

/// `name` is the procedure's name (the partner's, or the front end's when the partner gave none); `scripts` are
/// the fitter's answers, one, or two with the left eye's first.
export fn swz_partner_fit_end(doc: *c.swz_doc, host: *const Host, partner: [*:0]const u8, args: [*]const u8, args_len: usize, name: [*:0]const u8, scripts: [*]const [*]const u8, script_lens: [*]const usize, count: u32, out: *AnswerC) c_int {
    var split: partners.Split = .{ .phase = .finish };
    const nm = std.mem.sliceTo(name, 0);
    if (nm.len > split.name.len or count > 2) {
        out.* = .{ .refused = 1, .text = null, .text_len = 0, .png_base64 = null, .png_base64_len = 0 };
        if (!dupeOut("the fit's name is too long, or it has more than two procedures", &out.text, &out.text_len)) return 3;
        return 0;
    }
    @memcpy(split.name[0..nm.len], nm);
    split.name_len = nm.len;
    split.script_count = count;
    for (0..count) |k| split.scripts[k] = scripts[k][0..script_lens[k]];
    return runTool(doc, host, partner, "fit_picture", args, args_len, &split, out);
}

/// The second half: `picture` is what the drawing process made of the graph of the first half (its rgba stays
/// the caller's). The answer is the one draw_texture gives. When the project changed meanwhile so that the
/// arguments now name another operator, the answer is a refusal that says so.
export fn swz_partner_draw_end(doc: *c.swz_doc, host: *const Host, partner: [*:0]const u8, args: [*]const u8, args_len: usize, id: u32, picture: *const c.swz_picture_t, out: *AnswerC) c_int {
    var split: partners.Split = .{ .phase = .finish, .id = id, .pic = picture };
    defer partners.front_notes_len = 0;
    return runTool(doc, host, partner, "draw_texture", args, args_len, &split, out);
}

/// What the drawing of the picture about to be handed to swz_partner_draw_end said beside it, as this front end
/// says it to the person (in the person's language): the tool's answer carries it as "notes". Call it before
/// swz_partner_draw_end; it holds for that one call.
export fn swz_partner_draw_notes(text: [*]const u8, len: usize) void {
    const n = @min(len, partners.front_notes.len);
    @memcpy(partners.front_notes[0..n], text[0..n]);
    partners.front_notes_len = n;
}

/// Where werkkzeug3's own "add operator" menus put a class (WinPage::AddOps in winpage.cpp): by what it makes.
/// SWZ_GROUP_*; -1 when there is no class with that number.
export fn swz_class_group(class_index: u32) i32 {
    var ci: c.swz_class_info_t = undefined;
    if (c.swz_class_at(class_index, &ci) != 0) return -1;
    return switch (ci.output) {
        1 => 1, // KC_BITMAP: Texture
        6 => 2, // KC_MESH: Mesh
        3 => 3, // KC_SCENE: Scene
        8 => 4, // KC_IPP: IPP
        2 => 5, // KC_MINMESH: MinMesh
        else => 0, // Misc
    };
}

/// 1 when the tool of that name changes the project, 0 when it only reads, -1 when no tool has that name.
export fn swz_partner_tool_changes(tool: [*:0]const u8) c_int {
    const t = partners.toolByName(std.mem.sliceTo(tool, 0)) orelse return -1;
    return @intFromBool(t.changes);
}
