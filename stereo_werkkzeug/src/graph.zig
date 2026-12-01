//! graph: which operator feeds which, by werkkzeug3's own rules, and one texture's operators as a list.
//!
//! The rules are WerkPage::Connect1 and Connect2 in werkkzeug3/werkkzeug.cpp: an operator takes the
//! operators of its page's shown list that sit in the row right above it and overlap it sideways, ordered
//! from left to right; a bypassed operator stands for its first input; a named operator is a store, found
//! by name from anywhere; Load takes the store its link names. An operator the editor would mark as an
//! error (red) is not drawn; the reason is said.
const std = @import("std");
const msg = @import("msg.zig");
const kfile = @import("kfile.zig");
const table = @import("table.zig");

const Alloc = kfile.Alloc;
const Refused = msg.Refused;
const Doc = kfile.Doc;

pub const max_inputs = 256; // KK_MAXINPUT
const conv_variable_input: u32 = 0x01000000; // OPC_VARIABLEINPUT

pub const Why = enum(u8) {
    none,
    hidden,
    unknown_class,
    too_many_inputs,
    input_count,
    input_kind,
    input_error,
    bypass_named,
    name_twice,
    link_error,
    link_kind,

    pub fn text(w: Why) []const u8 {
        return switch (w) {
            .none => "nothing is wrong with it",
            .hidden => "it is hidden",
            .unknown_class => "its class is not one of werkkzeug3's",
            .too_many_inputs => "more than 256 operators sit above it",
            .input_count => "the number of operators above it is not what its class takes",
            .input_kind => "an operator above it makes another kind of thing than it takes",
            .input_error => "an operator above it is itself marked as an error",
            .bypass_named => "it is bypassed and has a name",
            .name_twice => "another operator has the same name",
            .link_error => "the operator its link names is marked as an error",
            .link_kind => "the operator its link names makes another kind of thing than the link takes",
        };
    }
};

pub const Net = struct {
    a: Alloc,
    /// For every operator of the document (by its place in the file): where its inputs start in `pool`.
    first: []u32,
    count: []u16,
    pool: []u32,
    why: []Why,
    /// The stores, sorted by name as werkkzeug3 keeps them: the operator's place in the file.
    stores: []u32,

    pub fn deinit(n: *Net) void {
        const a = n.a;
        a.free(n.first);
        a.free(n.count);
        a.free(n.pool);
        a.free(n.why);
        a.free(n.stores);
    }

    pub fn inputs(n: *const Net, op: usize) []const u32 {
        return n.pool[n.first[op] .. n.first[op] + n.count[op]];
    }

    pub fn store(n: *const Net, d: *const Doc, name: []const u8) ?u32 {
        var l: usize = 0;
        var r: usize = n.stores.len;
        while (l < r) {
            const x = (l + r) / 2;
            switch (cmpName(name, d.ops.items[n.stores[x]].name.text())) {
                .eq => return n.stores[x],
                .lt => r = x,
                .gt => l = x + 1,
            }
        }
        return null;
    }
};

/// sCmpString: bytes as signed characters, the shorter string first when one starts the other.
fn cmpName(x: []const u8, y: []const u8) std.math.Order {
    var i: usize = 0;
    while (true) : (i += 1) {
        const p: i32 = if (i < x.len) @as(i8, @bitCast(x[i])) else 0;
        const q: i32 = if (i < y.len) @as(i8, @bitCast(y[i])) else 0;
        if (p != q) return if (p < q) .lt else .gt;
        if (p == 0) return .eq;
    }
}

fn kindOf(list: []const u8, j: usize) u8 {
    return if (j < list.len) list[j] else 0;
}

pub fn connect(d: *const Doc) Refused!Net {
    const a = d.a;
    const n_ops = d.ops.items.len;
    const ops = d.ops.items;
    var net: Net = .{
        .a = a,
        .first = a.alloc(u32, n_ops) catch return msg.oom("the connections"),
        .count = &.{},
        .pool = &.{},
        .why = &.{},
        .stores = &.{},
    };
    errdefer a.free(net.first);
    net.count = a.alloc(u16, n_ops) catch return msg.oom("the connections");
    errdefer a.free(net.count);
    net.why = a.alloc(Why, n_ops) catch return msg.oom("the connections");
    errdefer a.free(net.why);
    @memset(net.first, 0);
    @memset(net.count, 0);
    @memset(net.why, .none);
    var pool: std.ArrayList(u32) = .empty;
    errdefer pool.deinit(a);
    var stores: std.ArrayList(u32) = .empty;
    errdefer stores.deinit(a);

    // each page's shown list, in the file's order, then sorted by row (the editor's bubble sort keeps the
    // order of operators in the same row)
    const order = a.alloc(u32, n_ops) catch return msg.oom("the connections");
    defer a.free(order);
    const page_from = a.alloc(u32, d.pages.items.len + 1) catch return msg.oom("the connections");
    defer a.free(page_from);
    {
        var k: u32 = 0;
        for (d.pages.items, 0..) |p, pi| {
            page_from[pi] = k;
            const want: u32 = if (d.version >= 3 and p.showsScratch()) 1 else 0;
            for (ops, 0..) |o, i| {
                if (o.page == pi and o.scratch == want) {
                    order[k] = @intCast(i);
                    k += 1;
                }
            }
            const part = order[page_from[pi]..k];
            std.sort.insertion(u32, part, ops, struct {
                fn less(all: []const kfile.Op, x: u32, y: u32) bool {
                    return @as(i32, @bitCast(all[x].y)) < @as(i32, @bitCast(all[y].y));
                }
            }.less);
        }
        page_from[d.pages.items.len] = k;
        // operators on a list that is not shown take part in nothing
        var shown = a.alloc(bool, n_ops) catch return msg.oom("the connections");
        defer a.free(shown);
        @memset(shown, false);
        for (order[0..k]) |i| shown[i] = true;
        for (0..n_ops) |i| if (!shown[i]) {
            net.why[i] = .hidden;
        };
    }

    var in: [max_inputs]u32 = undefined;

    // pass 1, page by page: inputs and stores
    for (0..d.pages.items.len) |pi| {
        const part = order[page_from[pi]..page_from[pi + 1]];
        for (part, 0..) |oi, i| {
            const po = &ops[oi];
            if (po.hide != 0) {
                net.why[oi] = .hidden;
                continue;
            }
            var why: Why = .none;
            var inc: usize = 0;
            const py: i32 = @bitCast(po.y);
            const px: i32 = @bitCast(po.x);
            const pw: i32 = @bitCast(po.width);
            var j = i;
            while (j > 0) {
                j -= 1;
                var q: ?u32 = part[j];
                const pp = &ops[q.?];
                const qy: i32 = @bitCast(pp.y);
                if (qy < py - 1) break;
                if (pp.hide != 0) continue;
                const qx: i32 = @bitCast(pp.x);
                const qw: i32 = @bitCast(pp.width);
                if (qy == py - 1 and qx + qw > px and qx < px + pw) {
                    // a bypassed operator stands for its first input
                    while (q != null and ops[q.?].bypass != 0) {
                        if (net.why[q.?] == .none and net.count[q.?] > 0) {
                            q = pool.items[net.first[q.?]];
                        } else q = null;
                    }
                    if (q) |x| {
                        if (inc < max_inputs) {
                            in[inc] = x;
                            inc += 1;
                        } else why = .too_many_inputs;
                    }
                }
            }
            // the editor's own exchange sort by the column of each input
            if (inc > 1) for (0..inc - 1) |x| for (x + 1..inc) |y| {
                if (@as(i32, @bitCast(ops[in[x]].x)) > @as(i32, @bitCast(ops[in[y]].x))) std.mem.swap(u32, &in[x], &in[y]);
            };
            net.first[oi] = @intCast(pool.items.len);
            net.count[oi] = @intCast(inc);
            pool.appendSlice(a, in[0..inc]) catch return msg.oom("the connections");

            if (po.bypass != 0 and po.name.len != 0) why = .bypass_named;
            if (table.byId(po.class)) |cls| {
                const variable = cls.conv & conv_variable_input != 0;
                if (inc < cls.min_inputs or (!variable and inc > cls.max_inputs)) why = .input_count;
                for (in[0..inc], 0..) |x, k| {
                    if (net.why[x] != .none) why = .input_error;
                    const out_kind: u8 = if (table.byId(ops[x].class)) |c| c.output else 0;
                    const want = kindOf(cls.inputs, if (variable) 0 else k);
                    if (out_kind != want and out_kind != table.kc_any and want != table.kc_any) why = .input_kind;
                }
            } else why = .unknown_class;
            net.why[oi] = why;

            if (po.name.len != 0) {
                // werkkzeug3 keeps the stores sorted by name; a name used twice marks both operators
                var l: usize = 0;
                var r: usize = stores.items.len;
                var found: ?usize = null;
                while (l < r) {
                    const x = (l + r) / 2;
                    switch (cmpName(po.name.text(), ops[stores.items[x]].name.text())) {
                        .eq => {
                            found = x;
                            break;
                        },
                        .lt => r = x,
                        .gt => l = x + 1,
                    }
                }
                if (found) |x| {
                    net.why[oi] = .name_twice;
                    net.why[stores.items[x]] = .name_twice;
                } else stores.insert(a, l, oi) catch return msg.oom("the connections");
            }
        }
    }
    net.pool = pool.toOwnedSlice(a) catch return msg.oom("the connections");
    net.stores = stores.toOwnedSlice(a) catch return msg.oom("the connections");

    // pass 2: what the links name
    for (order[0..page_from[d.pages.items.len]]) |oi| {
        const po = &ops[oi];
        const cls = table.byId(po.class) orelse continue;
        for (po.links, 0..) |ln, k| {
            if (ln.len == 0) continue;
            var lo: ?u32 = net.store(d, ln.text());
            // through stores and the like, whose kind is whatever they are handed
            var guard: usize = 0;
            while (lo) |x| : (guard += 1) {
                const c = table.byId(ops[x].class) orelse break;
                if (c.output != table.kc_any or net.count[x] != 1 or guard > n_ops) break;
                lo = net.inputs(x)[0];
            }
            if (lo) |x| {
                if (net.why[x] != .none and net.why[oi] == .none) net.why[oi] = .link_error;
                const out_kind: u8 = if (table.byId(ops[x].class)) |c| c.output else 0;
                const want = kindOf(cls.links, k);
                if (out_kind != want and out_kind != table.kc_any and want != table.kc_any and net.why[oi] == .none) net.why[oi] = .link_kind;
            }
        }
    }
    return net;
}

// ---- one texture as a list ------------------------------------------------------------------------------------

pub const Node = struct {
    class: u32,
    op: u32, // the operator's place in the file, or 0xffffffff for a graph that came from elsewhere
    words: []const u32,
    first_input: u32,
    input_count: u16,
    /// A Text operator's strings: the text, the font's name, and (version 2) the variable font's axis values.
    /// They are the document's own bytes for a graph taken from a .k file, the graph's own copies otherwise.
    strings: [max_strings][]const u8 = [_][]const u8{""} ** max_strings,
};
pub const max_strings = 3;

/// A texture's operators in the order they are drawn: every node comes after its inputs.
pub const Flat = struct {
    a: Alloc,
    nodes: std.ArrayList(Node) = .empty,
    inputs: std.ArrayList(u32) = .empty,
    /// True for a graph that came from text or bytes: its nodes' parameter words are its own copies.
    owns_words: bool = false,
    top: u32 = 0,
    /// The stereo fields of the edition's packed graph (see stg.zig); a graph taken from a .k file has none.
    height: u8 = 0xff,
    depth_set: bool = false,
    edge_cut: bool = false,
    depth: [5]f32 = .{ 10, 0, 0, 255, 255 }, // sunk, pop, black, surface, white
    /// What the document keeps about the fonts its Text operators name (kfile.FontRec): the document's own list
    /// for a graph taken from a .k file, the graph's own copies (`owns_fonts`) for one that came from bytes.
    fonts: []const kfile.FontRec = &.{},
    owns_fonts: bool = false,

    pub fn deinit(f: *Flat) void {
        if (f.owns_words) for (f.nodes.items) |n| {
            if (n.words.len != 0) f.a.free(n.words);
            for (n.strings) |t| if (t.len != 0) f.a.free(t);
        };
        if (f.owns_fonts) {
            for (f.fonts) |r| {
                var x = r;
                x.free(f.a);
            }
            if (f.fonts.len != 0) f.a.free(f.fonts);
        }
        f.nodes.deinit(f.a);
        f.inputs.deinit(f.a);
    }

    pub fn inputsOf(f: *const Flat, i: usize) []const u32 {
        const n = f.nodes.items[i];
        return f.inputs.items[n.first_input .. n.first_input + n.input_count];
    }
};

fn describeOp(d: *const Doc, i: u32, buf: []u8) []const u8 {
    const o = d.ops.items[i];
    const cname: []const u8 = if (table.byId(o.class)) |c| c.name else "?";
    return std.fmt.bufPrint(buf, "{s} on page \"{s}\" at column {d}, row {d}", .{ cname, d.pages.items[o.page].name.text(), @as(i32, @bitCast(o.x)), @as(i32, @bitCast(o.y)) }) catch "an operator";
}

/// The operator that draws for `start`: through Load, stores and the other operators that hand on what they get.
fn resolve(d: *const Doc, net: *const Net, start: u32) Refused!u32 {
    var o = start;
    var steps: usize = 0;
    var b: [200]u8 = undefined;
    while (true) : (steps += 1) {
        if (steps > d.ops.items.len) return msg.refuse("the loads and stores from {s} lead back to themselves", .{describeOp(d, start, &b)});
        if (net.why[o] != .none) return msg.refuse("{s} is not drawn: {s}", .{ describeOp(d, o, &b), net.why[o].text() });
        const op = d.ops.items[o];
        const cls = table.byId(op.class).?;
        if (op.class == table.class_load) {
            const name: []const u8 = if (op.links.len > 0) op.links[0].text() else "";
            if (name.len == 0) return msg.refuse("{s} names nothing to load", .{describeOp(d, o, &b)});
            o = net.store(d, name) orelse return msg.refuse("{s} loads \"{s}\", and no operator has that name", .{ describeOp(d, o, &b), name });
        } else if (cls.output == table.kc_any) {
            if (net.count[o] == 0) return msg.refuse("{s} has nothing above it", .{describeOp(d, o, &b)});
            o = net.inputs(o)[0];
        } else return o;
    }
}

/// The texture that the operator `root` (by its place in the file) stands for.
pub fn collect(d: *const Doc, net: *const Net, root: u32) Refused!Flat {
    var tops: [1]u32 = undefined;
    return collectMany(d, net, &.{root}, &tops);
}

/// The texture `root` stands for; when the document is a picture and its relief and `root` is that picture
/// (row 1022), its relief's operators too and the stereo texture module's lines (the relief as `height`, the
/// depth, the edge), so the typed text and the packed graph of a stereo texture carry their relief.
pub fn collectStereo(d: *const Doc, net: *const Net, root: u32) Refused!Flat {
    const st = d.stereo;
    if (st.kind != .relief or st.luma or st.first == 0 or st.second == 0) return collect(d, net, root);
    const pi = d.indexOfId(st.first) orelse return collect(d, net, root);
    const ri = d.indexOfId(st.second) orelse return collect(d, net, root);
    if ((try resolve(d, net, @intCast(pi))) != (try resolve(d, net, root))) return collect(d, net, root);
    var tops: [2]u32 = undefined;
    var f = try collectMany(d, net, &.{ root, @intCast(ri) }, &tops);
    errdefer f.deinit();
    if (tops[1] >= 0xfe) return msg.refuse("the picture and its relief hold {d} operators; a stereo texture's graph names its relief among the first 254", .{f.nodes.items.len});
    f.top = tops[0];
    f.height = @intCast(tops[1]);
    f.depth = st.depth;
    f.depth_set = true;
    f.edge_cut = st.edge_cut;
    return f;
}

/// The textures the operators `roots` stand for, in one graph: an operator they share is collected once; tops[k] is
/// the node of roots[k], and the graph's top the first.
fn collectMany(d: *const Doc, net: *const Net, roots: []const u32, tops: []u32) Refused!Flat {
    const a = d.a;
    var f: Flat = .{ .a = a };
    errdefer f.deinit();
    const seen = a.alloc(u32, d.ops.items.len) catch return msg.oom("the graph");
    defer a.free(seen);
    @memset(seen, 0xffffffff);
    // depth first without recursion: a frame is an operator and how many of its inputs are done
    const Frame = struct { op: u32, next: u32, from: u32 };
    var stack: std.ArrayList(Frame) = .empty;
    defer stack.deinit(a);
    var done: std.ArrayList(u32) = .empty; // the node numbers of finished inputs, per frame
    defer done.deinit(a);
    const on_stack = a.alloc(bool, d.ops.items.len) catch return msg.oom("the graph");
    defer a.free(on_stack);
    @memset(on_stack, false);
    var b: [200]u8 = undefined;

    for (roots, 0..) |root, ri| {
        const top_op = try resolve(d, net, root);
        if (seen[top_op] != 0xffffffff) {
            tops[ri] = seen[top_op];
            continue;
        }
        stack.append(a, .{ .op = top_op, .next = 0, .from = 0 }) catch return msg.oom("the graph");
        on_stack[top_op] = true;
        var result: u32 = 0;
        while (stack.items.len != 0) {
            const fr = &stack.items[stack.items.len - 1];
            const op = d.ops.items[fr.op];
            const cls = table.byId(op.class).?;
            if (cls.output != table.kc_bitmap) return msg.refuse("{s} does not make a texture", .{describeOp(d, fr.op, &b)});
            const ins = net.inputs(fr.op);
            if (fr.next < ins.len) {
                const want = try resolve(d, net, ins[fr.next]);
                fr.next += 1;
                if (seen[want] != 0xffffffff) {
                    done.append(a, seen[want]) catch return msg.oom("the graph");
                } else {
                    if (on_stack[want]) return msg.refuse("{s} is its own input, through loads and stores", .{describeOp(d, want, &b)});
                    on_stack[want] = true;
                    stack.append(a, .{ .op = want, .next = 0, .from = @intCast(done.items.len) }) catch return msg.oom("the graph");
                }
                continue;
            }
            const node: u32 = @intCast(f.nodes.items.len);
            const from = fr.from;
            var strs = [_][]const u8{""} ** max_strings;
            if (op.class == table.class_text and op.old_string.len != 0)
                return msg.refuse("{s} keeps its text in the form of files older than version 6, which this program does not draw", .{describeOp(d, fr.op, &b)});
            if (op.class == table.class_text) {
                for (op.strings, 0..) |t, k| {
                    if (k < max_strings) strs[k] = t.text();
                }
            }
            f.nodes.append(a, .{ .class = op.class, .op = fr.op, .words = op.words, .first_input = @intCast(f.inputs.items.len), .input_count = @intCast(ins.len), .strings = strs }) catch return msg.oom("the graph");
            f.inputs.appendSlice(a, done.items[from..]) catch return msg.oom("the graph");
            done.shrinkRetainingCapacity(from);
            seen[fr.op] = node;
            on_stack[fr.op] = false;
            _ = stack.pop();
            if (stack.items.len != 0) {
                done.append(a, node) catch return msg.oom("the graph");
            } else result = node;
        }
        tops[ri] = result;
    }
    f.top = tops[0];
    f.fonts = d.fonts.items;
    return f;
}

/// The named operators that stand for a texture this document can hand to the drawing code: the name's
/// operator resolves to a texture operator and nothing on the way is marked as an error.
pub fn isTexture(d: *const Doc, net: *const Net, op: u32) bool {
    const o = resolve(d, net, op) catch return false;
    const cls = table.byId(d.ops.items[o].class) orelse return false;
    return cls.output == table.kc_bitmap;
}
