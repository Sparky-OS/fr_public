//! journal: every change to a document, who made it, and the way back.
//!
//! A change is made inside a step. A step has an author (a person or an AI partner, with a name) and a label
//! in plain words; it holds the operators and pages as they were before and after. Undo puts back what was
//! there before, in reverse order, so a document whose steps are all undone writes the bytes it was read from.
//! A partner's step is a step like any other: it is listed with the partner's name and undone the same way.
const std = @import("std");
const msg = @import("msg.zig");
const kfile = @import("kfile.zig");

const Alloc = kfile.Alloc;
const Refused = msg.Refused;
const Op = kfile.Op;
const Page = kfile.Page;
const Doc = kfile.Doc;

pub const AuthorKind = enum(u8) { person = 0, partner = 1 };

/// How an AI partner's steps are taken. The person chooses once, from all three; nothing is preset, and a
/// partner's step is refused until the choice is made (Daniel Campos Ramos, 11 November 2026).
pub const PartnerMode = enum(u8) {
    not_chosen = 0,
    /// The partner's step is applied and shown; the person undoes it like any other step.
    apply_and_show = 1,
    /// The partner's step is kept as a suggestion: recorded, not applied, until the person takes or drops it.
    suggest_only = 2,
    /// As a suggestion, and the front end asks the person about each one at once.
    ask_each_time = 3,
};

pub const Committed = enum(u32) { nothing = 0, applied = 1, held = 2 };

/// A page's grid: PAGESX and PAGESY in werkkzeug3/winpage.cpp.
pub const grid_columns = 192;
pub const grid_rows = 96;

/// What a step did to an operator, for a front end that marks it on the page.
pub const Touch = enum(u32) { changed = 1, added = 2, removed = 3 };

/// werkkzeug3's own rule for a place (WinPage::CheckDest and MoveDest): inside the page's grid, and no cell
/// shared with another operator of the same list. `skip` is the operator that is being moved.
pub fn checkPlace(d: *const Doc, page: u32, scratch: u32, skip: ?usize, x: i32, y: i32, width: i32) Refused!void {
    if (width < 1) return msg.refuse("an operator is at least one cell wide, not {d}", .{width});
    if (x < 0 or y < 0 or y >= grid_rows or x > grid_columns - width)
        return msg.refuse("the place at column {d}, row {d}, {d} wide, is outside the page: a page has {d} columns and {d} rows", .{ x, y, width, grid_columns, grid_rows });
    for (d.ops.items, 0..) |o, i| {
        if (o.page != page or o.scratch != scratch) continue;
        if (skip) |k| if (k == i) continue;
        const oy: i32 = @bitCast(o.y);
        const ox: i32 = @bitCast(o.x);
        const ow: i32 = @bitCast(o.width);
        if (oy == y and ox < x + width and ox + ow > x) {
            const cls = @import("table.zig").byId(o.class);
            const what = if (o.name.len != 0) o.name.text() else if (cls) |c| c.name else "an operator of an unknown class";
            return msg.refuse("the place at column {d}, row {d}, {d} wide, is taken: {s} stands at column {d}, {d} wide", .{ x, y, width, what, ox, ow });
        }
    }
}

const Change = union(enum) {
    op_insert: struct { index: usize, op: Op, id: u32 },
    op_remove: struct { index: usize, op: Op, id: u32 },
    op_replace: struct { index: usize, before: Op, after: Op, id: u32 },
    page_insert: struct { index: usize, page: Page },
    page_remove: struct { index: usize, page: Page },
    page_replace: struct { index: usize, before: Page, after: Page },
    /// The document's stereo values as a whole, before and after.
    stereo: struct { before: kfile.Stereo, after: kfile.Stereo },
    /// The bits of a channel of the document's pictures, before and after.
    bits: struct { before: u8, after: u8 },

    fn free(c: *Change, a: Alloc) void {
        switch (c.*) {
            .op_insert => |*x| x.op.free(a),
            .op_remove => |*x| x.op.free(a),
            .op_replace => |*x| {
                x.before.free(a);
                x.after.free(a);
            },
            .page_insert => |*x| x.page.free(a),
            .page_remove => |*x| x.page.free(a),
            .page_replace => |*x| {
                x.before.free(a);
                x.after.free(a);
            },
            .stereo => |*x| {
                x.before.free(a);
                x.after.free(a);
            },
            .bits => {},
        }
    }
};

pub const Step = struct {
    kind: AuthorKind,
    author: []u8,
    label: []u8,
    changes: std.ArrayList(Change) = .empty,

    fn free(s: *Step, a: Alloc) void {
        for (s.changes.items) |*c| c.free(a);
        s.changes.deinit(a);
        a.free(s.author);
        a.free(s.label);
    }
};

pub const Session = struct {
    doc: Doc,
    steps: std.ArrayList(Step) = .empty,
    /// How many of the steps are applied; the steps after it were undone and can be done again.
    applied: usize = 0,
    open: ?Step = null,
    partner_mode: PartnerMode = .not_chosen,
    /// A partner's step that waits for the person: the step right after the applied ones.
    held: bool = false,

    pub fn init(doc: Doc) Session {
        return .{ .doc = doc };
    }

    pub fn deinit(s: *Session) void {
        const a = s.doc.a;
        if (s.open) |*o| o.free(a);
        for (s.steps.items) |*st| st.free(a);
        s.steps.deinit(a);
        s.doc.deinit();
    }

    // ---- steps --------------------------------------------------------------------------------------------

    /// Open a step. Every change until `commit` belongs to it. The author's name must not be empty: a change
    /// without a name is refused.
    pub fn begin(s: *Session, kind: AuthorKind, author: []const u8, label: []const u8) Refused!void {
        if (s.open != null) return msg.refuse("a step is already open; commit or cancel it first", .{});
        if (s.held) return msg.refuse("a partner's suggestion waits for the person's answer; take it or drop it first", .{});
        if (kind == .partner and s.partner_mode == .not_chosen)
            return msg.refuse("the person has not yet chosen how partners work here; ask once, offering all three ways (apply and show, suggest only, ask each time), and keep the answer", .{});
        if (author.len == 0) return msg.refuse("a step needs its author's name", .{});
        if (label.len == 0) return msg.refuse("a step needs a label that says what it does", .{});
        const a = s.doc.a;
        const au = a.dupe(u8, author) catch return msg.oom("the journal");
        errdefer a.free(au);
        const la = a.dupe(u8, label) catch return msg.oom("the journal");
        s.open = .{ .kind = kind, .author = au, .label = la };
    }

    /// Close the open step. A step that changed nothing is dropped. A partner's step in the suggesting modes
    /// is taken back out of the document and held for the person (`take` or `drop`).
    pub fn commit(s: *Session) Refused!Committed {
        const a = s.doc.a;
        var st = s.open orelse return msg.refuse("no step is open", .{});
        if (st.changes.items.len == 0) {
            st.free(a);
            s.open = null;
            return .nothing;
        }
        // what was undone before a new change can no longer be done again
        while (s.steps.items.len > s.applied) {
            var dead = s.steps.pop().?;
            dead.free(a);
        }
        s.steps.append(a, st) catch {
            // the step cannot be kept, so its changes are taken back: nothing stays that cannot be undone
            revert(&s.doc, st.changes.items);
            st.free(a);
            s.open = null;
            return msg.oom("the journal; the step was taken back");
        };
        s.open = null;
        s.applied = s.steps.items.len;
        if (st.kind == .partner and s.partner_mode != .apply_and_show) {
            s.applied -= 1;
            revert(&s.doc, s.steps.items[s.applied].changes.items);
            s.held = true;
            return .held;
        }
        return .applied;
    }

    /// The person takes the held suggestion: it becomes an applied step, still under the partner's name.
    pub fn take(s: *Session) Refused!void {
        if (!s.held) return msg.refuse("no suggestion is waiting", .{});
        replay(&s.doc, s.steps.items[s.applied].changes.items);
        s.applied += 1;
        s.held = false;
    }

    /// The person drops the held suggestion: it leaves the journal and the document stays as it is.
    pub fn drop(s: *Session) Refused!void {
        if (!s.held) return msg.refuse("no suggestion is waiting", .{});
        var dead = s.steps.pop().?;
        dead.free(s.doc.a);
        s.held = false;
    }

    /// Take back the open step's changes and drop it.
    pub fn cancel(s: *Session) Refused!void {
        var st = s.open orelse return msg.refuse("no step is open", .{});
        revert(&s.doc, st.changes.items);
        st.free(s.doc.a);
        s.open = null;
    }

    pub fn canUndo(s: *const Session) bool {
        return s.open == null and !s.held and s.applied > 0;
    }
    pub fn canRedo(s: *const Session) bool {
        return s.open == null and !s.held and s.applied < s.steps.items.len;
    }

    pub fn undo(s: *Session) Refused!void {
        if (s.open != null) return msg.refuse("a step is open; commit or cancel it before undoing", .{});
        if (s.held) return msg.refuse("a partner's suggestion waits for the person's answer; take it or drop it first", .{});
        if (s.applied == 0) return msg.refuse("there is nothing to undo", .{});
        s.applied -= 1;
        revert(&s.doc, s.steps.items[s.applied].changes.items);
    }

    pub fn redo(s: *Session) Refused!void {
        if (s.open != null) return msg.refuse("a step is open; commit or cancel it before redoing", .{});
        if (s.held) return msg.refuse("a partner's suggestion waits for the person's answer; take it or drop it first", .{});
        if (s.applied == s.steps.items.len) return msg.refuse("there is nothing to do again", .{});
        replay(&s.doc, s.steps.items[s.applied].changes.items);
        s.applied += 1;
    }

    // ---- the other side of the last step ----------------------------------------------------------------

    /// Which step a comparison is about: a waiting suggestion, else the last applied step.
    pub fn compared(s: *const Session) ?usize {
        if (s.open != null) return null;
        if (s.held) return s.applied;
        return if (s.applied > 0) s.applied - 1 else null;
    }

    /// Put the document on the other side of that step for a look: with a waiting suggestion, as it would be
    /// when taken; otherwise as it was before the last applied step. Nothing is allocated and the journal is
    /// not changed; `acrossEnd` must follow before anything else is done.
    pub fn acrossBegin(s: *Session) Refused!void {
        const i = s.compared() orelse return msg.refuse("there is no step to compare with: the journal has no applied step and no suggestion waits", .{});
        if (s.held) replay(&s.doc, s.steps.items[i].changes.items) else revert(&s.doc, s.steps.items[i].changes.items);
    }
    pub fn acrossEnd(s: *Session) void {
        const i = s.compared().?;
        if (s.held) revert(&s.doc, s.steps.items[i].changes.items) else replay(&s.doc, s.steps.items[i].changes.items);
    }

    /// The operators step `i` touches, each once, with what the step does to it; returns how many there are
    /// and writes the first `ids.len` of them.
    pub fn touched(s: *const Session, i: usize, ids: []u32, kinds: []Touch) usize {
        var n: usize = 0;
        for (s.steps.items[i].changes.items) |ch| {
            const id: u32, const kind: Touch = switch (ch) {
                .op_insert => |c| .{ c.id, .added },
                .op_remove => |c| .{ c.id, .removed },
                .op_replace => |c| .{ c.id, .changed },
                else => continue,
            };
            var seen = false;
            for (ids[0..@min(n, ids.len)], 0..) |x, k| {
                if (x != id) continue;
                seen = true;
                // added and then changed is still added; anything and then removed is removed
                if (kind == .removed) kinds[k] = if (kinds[k] == .added) .added else .removed;
            }
            if (seen) continue;
            if (n < ids.len) {
                ids[n] = id;
                kinds[n] = kind;
            }
            n += 1;
        }
        return n;
    }

    // ---- the changes --------------------------------------------------------------------------------------

    fn record(s: *Session, c: Change) Refused!void {
        s.open.?.changes.append(s.doc.a, c) catch return msg.oom("the journal");
    }

    fn needOpen(s: *Session) Refused!void {
        if (s.open == null) return msg.refuse("a change needs an open step, so that it has an author and can be undone", .{});
    }

    fn opIndex(s: *Session, id: u32) Refused!usize {
        return s.doc.indexOfId(id) orelse msg.refuse("there is no operator {d}", .{id});
    }

    /// Replace an operator by a changed copy; `edit` changes the copy. One recorded change.
    fn replaceOp(s: *Session, id: u32, ctx: anytype, comptime edit: fn (@TypeOf(ctx), *Op, Alloc) Refused!void) Refused!void {
        try s.needOpen();
        const a = s.doc.a;
        const i = try s.opIndex(id);
        var after = try s.doc.ops.items[i].clone(a);
        errdefer after.free(a);
        try edit(ctx, &after, a);
        if (after.eql(s.doc.ops.items[i])) {
            after.free(a);
            return;
        }
        // the journal takes the operator as it was; the document takes the changed one
        try s.record(.{ .op_replace = .{ .index = i, .before = s.doc.ops.items[i], .after = .{}, .id = id } });
        s.doc.ops.items[i] = after;
    }

    pub fn setWords(s: *Session, id: u32, first: usize, values: []const u32) Refused!void {
        const C = struct { first: usize, values: []const u32, id: u32 };
        try s.replaceOp(id, C{ .first = first, .values = values, .id = id }, struct {
            fn f(c: C, o: *Op, _: Alloc) Refused!void {
                if (c.first > o.words.len or c.values.len > o.words.len - c.first)
                    return msg.refuse("operator {d} has {d} parameter words; words {d} to {d} do not exist", .{ c.id, o.words.len, c.first, c.first + c.values.len });
                @memcpy(o.words[c.first .. c.first + c.values.len], c.values);
            }
        }.f);
    }

    pub fn setName(s: *Session, id: u32, name: []const u8) Refused!void {
        try checkName(name, "an operator's name");
        try s.replaceOp(id, name, struct {
            fn f(n: []const u8, o: *Op, a: Alloc) Refused!void {
                const new = try kfile.Str.make(a, n);
                o.name.free(a);
                o.name = new;
            }
        }.f);
    }

    pub fn setLink(s: *Session, id: u32, k: usize, name: []const u8) Refused!void {
        try checkName(name, "a link");
        const C = struct { k: usize, name: []const u8, id: u32 };
        try s.replaceOp(id, C{ .k = k, .name = name, .id = id }, struct {
            fn f(c: C, o: *Op, a: Alloc) Refused!void {
                if (c.k >= o.links.len) return msg.refuse("operator {d} has {d} links; link {d} does not exist", .{ c.id, o.links.len, c.k });
                const new = try kfile.Str.make(a, c.name);
                o.links[c.k].free(a);
                o.links[c.k] = new;
            }
        }.f);
    }

    pub fn setString(s: *Session, id: u32, k: usize, text: []const u8) Refused!void {
        if (text.len > kfile.string_max) return msg.refuse("the string has {d} bytes; werkkzeug3 reads at most {d}", .{ text.len, kfile.string_max });
        if (std.mem.indexOfScalar(u8, text, 0) != null) return msg.refuse("the string holds a zero byte, which would end it in werkkzeug3", .{});
        const C = struct { k: usize, text: []const u8, id: u32 };
        try s.replaceOp(id, C{ .k = k, .text = text, .id = id }, struct {
            fn f(c: C, o: *Op, a: Alloc) Refused!void {
                if (c.k >= o.strings.len) return msg.refuse("operator {d} has {d} strings; string {d} does not exist", .{ c.id, o.strings.len, c.k });
                const new = try kfile.Str.make(a, c.text);
                o.strings[c.k].free(a);
                o.strings[c.k] = new;
            }
        }.f);
    }

    /// Move or resize an operator on its page's grid. A place werkkzeug3's own editor refuses is refused here.
    pub fn place(s: *Session, id: u32, x: i32, y: i32, width: i32) Refused!void {
        try s.needOpen();
        const at = try s.opIndex(id);
        const now = s.doc.ops.items[at];
        if (@as(i32, @bitCast(now.x)) == x and @as(i32, @bitCast(now.y)) == y and @as(i32, @bitCast(now.width)) == width) return;
        try checkPlace(&s.doc, now.page, now.scratch, at, x, y, width);
        const C = struct { x: i32, y: i32, w: i32 };
        try s.replaceOp(id, C{ .x = x, .y = y, .w = width }, struct {
            fn f(c: C, o: *Op, _: Alloc) Refused!void {
                o.x = @bitCast(c.x);
                o.y = @bitCast(c.y);
                o.width = @bitCast(c.w);
            }
        }.f);
    }

    pub fn setBypass(s: *Session, id: u32, on: bool) Refused!void {
        try s.replaceOp(id, on, struct {
            fn f(v: bool, o: *Op, _: Alloc) Refused!void {
                o.bypass = @intFromBool(v);
            }
        }.f);
    }

    pub fn setHide(s: *Session, id: u32, on: bool) Refused!void {
        try s.replaceOp(id, on, struct {
            fn f(v: bool, o: *Op, _: Alloc) Refused!void {
                o.hide = @intFromBool(v);
            }
        }.f);
    }

    /// The bits of each channel of the pictures the document gives: 8 or 16.
    pub fn setBits(s: *Session, bits: u32) Refused!void {
        try s.needOpen();
        if (bits != 8 and bits != 16) return msg.refuse("a document's pictures have 8 or 16 bits a channel, not {d}", .{bits});
        if (s.doc.bits == bits) return;
        try s.record(.{ .bits = .{ .before = s.doc.bits, .after = @intCast(bits) } });
        s.doc.bits = @intCast(bits);
    }

    /// Say what makes the document stereo, or with kind `.none` that it is not. The values are taken as a whole;
    /// an operator they name must be in the document (0 names none yet). One recorded change.
    pub fn setStereo(s: *Session, v: kfile.Stereo) Refused!void {
        try s.needOpen();
        const a = s.doc.a;
        inline for (.{ "first", "second" }) |f| {
            const id = @field(v, f);
            if (id != 0 and s.doc.indexOfId(id) == null) return msg.refuse("there is no operator {d}", .{id});
        }
        try checkDepth(v.depth);
        if (v.source.len > kfile.source_max or std.mem.indexOfScalar(u8, v.source, 0) != null)
            return msg.refuse("the photograph's file name is longer than {d} bytes, or holds a zero byte", .{kfile.source_max});
        var after: kfile.Stereo = if (v.kind == .none) .{} else try v.clone(a);
        errdefer after.free(a);
        // each way keeps only its own values
        switch (after.kind) {
            .none => {},
            .relief => {
                if (after.luma) after.second = 0;
                if (after.source.len != 0) a.free(after.source);
                after.source = &.{};
            },
            .pair, .photograph => {
                after.luma = false;
                after.edge_cut = false;
                after.depth = (kfile.Stereo{}).depth;
                if (after.kind == .pair) {
                    if (after.source.len != 0) a.free(after.source);
                    after.source = &.{};
                } else if (after.source.len == 0) return msg.refuse("a stereo photograph as the source needs the photograph's file name", .{});
            },
        }
        if (after.eql(s.doc.stereo)) {
            after.free(a);
            return;
        }
        try s.record(.{ .stereo = .{ .before = s.doc.stereo, .after = .{} } });
        s.doc.stereo = after;
    }

    pub const NewOp = struct {
        class: u32,
        conv: u32,
        page: u32,
        x: i32,
        y: i32,
        width: i32,
        words: []const u32,
        name: []const u8 = "",
    };

    /// Add an operator; its links, strings and spline names start empty. Returns the new operator's id.
    pub fn addOp(s: *Session, n: NewOp) Refused!u32 {
        try s.needOpen();
        const a = s.doc.a;
        const d = &s.doc;
        if (n.page >= d.pages.items.len) return msg.refuse("there is no page {d}", .{n.page});
        if (n.words.len != kfile.convData(n.conv)) return msg.refuse("the convention 0x{x:0>8} has {d} parameter words, {d} were given", .{ n.conv, kfile.convData(n.conv), n.words.len });
        if (n.conv & 0x00080000 != 0) return msg.refuse("operators with a binary object cannot be added yet", .{});
        if (d.version < 6 and n.conv & 0x000f0000 != 0) return msg.refuse("a version {d} document keeps strings in an old form that cannot be added to", .{d.version});
        try checkName(n.name, "an operator's name");
        const scratch: u32 = if (d.version >= 3 and d.pages.items[n.page].showsScratch()) 1 else 0;
        try checkPlace(d, n.page, scratch, null, n.x, n.y, n.width);
        var o: Op = .{ .id = d.next_id, .class = n.class, .x = @bitCast(n.x), .y = @bitCast(n.y), .width = @bitCast(n.width), .page = n.page, .conv = n.conv, .scratch = scratch };
        errdefer o.free(a);
        o.name = try kfile.Str.make(a, n.name);
        o.words = a.dupe(u32, n.words) catch return msg.oom("an operator");
        o.links = try emptyStrs(a, kfile.convLinks(n.conv));
        if (d.version >= 6) o.strings = try emptyStrs(a, kfile.convStrings(n.conv));
        o.splines = try emptyStrs(a, kfile.convSplines(n.conv, d.version));
        // after the last operator of the same page and list; else where that page's operators would start
        var at: usize = d.ops.items.len;
        var i: usize = d.ops.items.len;
        while (i > 0) : (i -= 1) {
            const p = d.ops.items[i - 1];
            if (p.page < n.page or (p.page == n.page and p.scratch <= scratch)) {
                at = i;
                break;
            }
            at = i - 1;
        }
        d.ops.insert(a, at, o) catch return msg.oom("the operators");
        s.record(.{ .op_insert = .{ .index = at, .op = .{}, .id = o.id } }) catch |e| {
            _ = d.ops.orderedRemove(at); // `o` is freed on the way out
            return e;
        };
        d.next_id += 1;
        return d.ops.items[at].id;
    }

    pub fn removeOp(s: *Session, id: u32) Refused!void {
        try s.needOpen();
        const i = try s.opIndex(id);
        try s.record(.{ .op_remove = .{ .index = i, .op = s.doc.ops.items[i], .id = id } });
        _ = s.doc.ops.orderedRemove(i);
    }

    /// Add an empty page after the last one. Returns its index.
    pub fn addPage(s: *Session, name: []const u8) Refused!u32 {
        try s.needOpen();
        try checkName(name, "a page's name");
        if (name.len == 0) return msg.refuse("a page needs a name", .{});
        const a = s.doc.a;
        var p: Page = .{};
        errdefer p.free(a);
        p.name = try kfile.Str.make(a, name);
        p.owner = try kfile.Str.make(a, "");
        p.next_owner = try kfile.Str.make(a, "");
        const at = s.doc.pages.items.len;
        s.doc.pages.append(a, p) catch return msg.oom("the pages");
        s.record(.{ .page_insert = .{ .index = at, .page = .{} } }) catch |e| {
            _ = s.doc.pages.pop(); // `p` is freed on the way out
            return e;
        };
        return @intCast(at);
    }

    pub fn renamePage(s: *Session, index: u32, name: []const u8) Refused!void {
        try s.needOpen();
        try checkName(name, "a page's name");
        if (name.len == 0) return msg.refuse("a page needs a name", .{});
        const a = s.doc.a;
        if (index >= s.doc.pages.items.len) return msg.refuse("there is no page {d}", .{index});
        var after = try s.doc.pages.items[index].clone(a);
        errdefer after.free(a);
        const new = try kfile.Str.make(a, name);
        after.name.free(a);
        after.name = new;
        if (after.eql(s.doc.pages.items[index])) {
            after.free(a);
            return;
        }
        try s.record(.{ .page_replace = .{ .index = index, .before = s.doc.pages.items[index], .after = .{} } });
        s.doc.pages.items[index] = after;
    }

    /// Remove a page and the operators on it, as one step's changes.
    pub fn removePage(s: *Session, index: u32) Refused!void {
        try s.needOpen();
        const d = &s.doc;
        if (index >= d.pages.items.len) return msg.refuse("there is no page {d}", .{index});
        if (d.pages.items.len == 1) return msg.refuse("a document keeps at least one page", .{});
        var i: usize = d.ops.items.len;
        while (i > 0) : (i -= 1) {
            if (d.ops.items[i - 1].page != index) continue;
            try s.record(.{ .op_remove = .{ .index = i - 1, .op = d.ops.items[i - 1], .id = d.ops.items[i - 1].id } });
            _ = d.ops.orderedRemove(i - 1);
        }
        try s.record(.{ .page_remove = .{ .index = index, .page = d.pages.items[index] } });
        _ = d.pages.orderedRemove(index);
        shiftPages(d, index, false);
    }
};

/// The relief's depth: the stereo texture module's own form (ORDER 503b), without its upper limit of 64 pixels.
pub fn checkDepth(d: [5]f32) Refused!void {
    // the depth is the person's value in a tool: no upper limit. A number that is no depth at all is refused.
    if (!(d[0] >= 0 and d[1] >= 0) or std.math.isInf(d[0]) or std.math.isInf(d[1])) return msg.refuse("the depth behind ({d}) and in front ({d}) are distances: each must be 0 or more, and a number", .{ d[0], d[1] });
    for (d[2..]) |l| {
        if (!(l >= 0 and l <= 255) or l != @floor(l)) return msg.refuse("the heights of the deepest point, the surface and the highest point are whole numbers 0 to 255, not {d}", .{l});
    }
    if (d[0] > 0 and !(d[2] < d[3])) return msg.refuse("the deepest height ({d}) must be below the surface's ({d}) when something lies behind", .{ d[2], d[3] });
    if (d[1] > 0 and !(d[3] < d[4])) return msg.refuse("the surface's height ({d}) must be below the highest ({d}) when something stands in front", .{ d[3], d[4] });
}

fn emptyStrs(a: Alloc, n: usize) Refused![]kfile.Str {
    const out = a.alloc(kfile.Str, n) catch return msg.oom("an operator");
    for (out) |*x| x.* = .{};
    return out;
}

fn checkName(name: []const u8, comptime what: []const u8) Refused!void {
    if (name.len > kfile.name_max) return msg.refuse(what ++ " has at most {d} bytes in werkkzeug3; \"{s}\" has {d}", .{ kfile.name_max, name, name.len });
    if (std.mem.indexOfScalar(u8, name, 0) != null) return msg.refuse(what ++ " holds a zero byte, which would end it in werkkzeug3", .{});
}

/// After a page is put in at `index` (up) or taken out (down), the operators of the later pages follow.
fn shiftPages(d: *Doc, index: usize, up: bool) void {
    for (d.ops.items) |*o| {
        if (up) {
            if (o.page >= index) o.page += 1;
        } else if (o.page > index) o.page -= 1;
    }
}

// Undo and redo move the operators and pages between the document and the journal; nothing is allocated, so
// neither can fail half way. The lists never grow beyond the size they had when the change was first made.
// While a change is applied the journal holds what was there before it; while it is undone, what came after.

fn revert(d: *Doc, changes: []Change) void {
    var i = changes.len;
    while (i > 0) : (i -= 1) switch (changes[i - 1]) {
        .op_insert => |*c| {
            c.op = d.ops.orderedRemove(c.index);
        },
        .op_remove => |*c| {
            d.ops.insertAssumeCapacity(c.index, c.op);
            c.op = .{};
        },
        .op_replace => |*c| {
            c.after = d.ops.items[c.index];
            d.ops.items[c.index] = c.before;
            c.before = .{};
        },
        .page_insert => |*c| {
            c.page = d.pages.orderedRemove(c.index);
            shiftPages(d, c.index, false);
        },
        .page_remove => |*c| {
            shiftPages(d, c.index, true);
            d.pages.insertAssumeCapacity(c.index, c.page);
            c.page = .{};
        },
        .page_replace => |*c| {
            c.after = d.pages.items[c.index];
            d.pages.items[c.index] = c.before;
            c.before = .{};
        },
        .stereo => |*c| {
            c.after = d.stereo;
            d.stereo = c.before;
            c.before = .{};
        },
        .bits => |c| d.bits = c.before,
    };
}

fn replay(d: *Doc, changes: []Change) void {
    for (changes) |*ch| switch (ch.*) {
        .op_insert => |*c| {
            d.ops.insertAssumeCapacity(c.index, c.op);
            c.op = .{};
        },
        .op_remove => |*c| {
            c.op = d.ops.orderedRemove(c.index);
        },
        .op_replace => |*c| {
            c.before = d.ops.items[c.index];
            d.ops.items[c.index] = c.after;
            c.after = .{};
        },
        .page_insert => |*c| {
            shiftPages(d, c.index, true);
            d.pages.insertAssumeCapacity(c.index, c.page);
            c.page = .{};
        },
        .page_remove => |*c| {
            c.page = d.pages.orderedRemove(c.index);
            shiftPages(d, c.index, false);
        },
        .page_replace => |*c| {
            c.before = d.pages.items[c.index];
            d.pages.items[c.index] = c.after;
            c.after = .{};
        },
        .stereo => |*c| {
            c.before = d.stereo;
            d.stereo = c.after;
            c.after = .{};
        },
        .bits => |c| d.bits = c.after,
    };
}
