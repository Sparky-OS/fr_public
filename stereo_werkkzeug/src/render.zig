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

const timespec = extern struct { sec: i64, nsec: i64 };
extern "c" fn clock_gettime(clock: c_int, ts: *timespec) c_int;

fn now() f64 {
    var ts: timespec = .{ .sec = 0, .nsec = 0 };
    _ = clock_gettime(1, &ts); // CLOCK_MONOTONIC
    return @as(f64, @floatFromInt(ts.sec)) + @as(f64, @floatFromInt(ts.nsec)) / 1e9;
}

pub const TextRule = enum(u8) {
    /// A graph with a Text operator is refused, by name. The default.
    refuse = 0,
    /// A Text operator hands its input on unchanged; the picture's note says how many did.
    hand_on = 1,
};

pub const Limits = struct {
    memory_mb: u32 = 256,
    seconds: f64 = 30,
    text: TextRule = .refuse,
    /// The side, in pixels, of the picture that operators without a size of their own are drawn at (the
    /// modern operators); 0 is 512.
    canvas: u32 = 0,
};

pub const Picture = struct {
    a: Alloc,
    w: u32 = 0,
    h: u32 = 0,
    rgba: []u8 = &.{},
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

pub fn draw(a: Alloc, f: *const graph.Flat, lim: Limits) Refused!Picture {
    if (!initialised) {
        swzb_init();
        initialised = true;
    }
    if (lim.memory_mb == 0 or lim.memory_mb > 65536) return msg.refuse("the memory limit is {d} MB; it must be 1 to 65536", .{lim.memory_mb});
    if (!(lim.seconds > 0 and lim.seconds <= 86400)) return msg.refuse("the time limit is {d} seconds; it must be above 0 and at most a day", .{lim.seconds});
    const n = f.nodes.items.len;
    if (n == 0) return msg.refuse("the graph has no operator", .{});
    swzb_set_limit(@as(usize, lim.memory_mb) << 20);
    swzb_reset_peak();
    const t0 = now();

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
    if (f.top >= n) return msg.refuse("the graph's result is operator {d}; it has {d}", .{ f.top, n });
    for (f.nodes.items, 0..) |node, i| {
        const inputs = f.inputsOf(i);
        for (inputs) |x| if (x >= i) return msg.refuse("operator {d} takes operator {d}, which is not before it", .{ i, x });
        const hand_on = node.class == table.class_nop or (node.class == table.class_text and lim.text == .hand_on);
        if (hand_on and inputs.len != 1) return msg.refuse("operator {d} ({s}) hands on one input and has {d}", .{ i + 1, className(node.class), inputs.len });
        owner[i] = if (hand_on) owner[inputs[0]] else @intCast(i);
        for (inputs) |x| uses[owner[x]] += 1;
    }
    uses[owner[f.top]] += 1;
    defer for (0..n) |i| if (owner[i] == i and maps[i] != null) swzb_free(maps[i]);

    // the modern operators draw at the canvas the drawing is asked for, on a margin their neighbourhoods read
    var margin: usize = 0;
    var has_modern = false;
    for (f.nodes.items) |node| {
        if (modern.isModern(node.class)) has_modern = true;
    }
    if (has_modern) {
        const side: u32 = if (lim.canvas == 0) modern.default_canvas else lim.canvas;
        if (side < modern.min_canvas or side > modern.max_canvas)
            return msg.refuse("the canvas is {d} pixels; operators without a size of their own are drawn at {d} to {d}", .{ side, modern.min_canvas, modern.max_canvas });
        const cls = a.alloc(u32, n) catch return msg.oom("the drawing");
        defer a.free(cls);
        const wds = a.alloc([]const u32, n) catch return msg.oom("the drawing");
        defer a.free(wds);
        for (f.nodes.items, 0..) |node, i| {
            cls[i] = node.class;
            wds[i] = node.words;
        }
        margin = modern.setCanvas(side, cls, wds);
    }

    var pic: Picture = .{ .a = a };
    var err: [320]u8 = undefined;
    var ins: [graph.max_inputs]?*anyopaque = undefined;
    for (f.nodes.items, 0..) |node, i| {
        const elapsed = now() - t0;
        if (elapsed > lim.seconds)
            return msg.refuse("the drawing was stopped after {d:.1} seconds, before operator {d} of {d} ({s}); the limit is {d:.1} seconds", .{ elapsed, i + 1, n, className(node.class), lim.seconds });
        const inputs = f.inputsOf(i);
        if (inputs.len > ins.len) return msg.refuse("operator {d} ({s}) has {d} inputs; an operator takes at most {d}", .{ i + 1, className(node.class), inputs.len, ins.len });
        for (inputs, 0..) |x, k| ins[k] = maps[owner[x]];
        if (owner[i] != i) {
            if (node.class == table.class_text) pic.text_handed_on += 1;
        } else if (modern.isModern(node.class)) {
            var pins: [4]modern.Picture = undefined;
            if (inputs.len > pins.len) return msg.refuse("operator {d} ({s}) has {d} inputs; an operator takes at most {d}", .{ i + 1, className(node.class), inputs.len, pins.len });
            for (inputs, 0..) |_, k| pins[k] = .{ .data = swzb_data(ins[k]), .w = @intCast(swzb_width(ins[k])), .h = @intCast(swzb_height(ins[k])) };
            const side = modern.canvasSide();
            const o = swzb_new(@intCast(side), @intCast(side)) orelse
                return msg.refuse("operator {d} of {d} ({s}): a picture of {d} by {d} pixels does not fit the memory limit of {d} MB", .{ i + 1, n, className(node.class), side, side, lim.memory_mb });
            if (modern.draw(node.class, node.words, pins[0..inputs.len], .{ .data = swzb_data(o), .w = side, .h = side }, &err)) |len| {
                swzb_free(o);
                return msg.refuse("operator {d} of {d} ({s}): {s}", .{ i + 1, n, className(node.class), err[0..len] });
            }
            maps[i] = o;
        } else {
            err[0] = 0;
            const rc = swzb_apply(@intCast(node.class), node.words.ptr, @intCast(@min(node.words.len, 32)), @intCast(inputs.len), &ins, &maps[i], &err, err.len);
            if (rc != 0) {
                maps[i] = null;
                // the bridge's sentence travels with its own template and values, for a front end to translate
                var vals: [4][]const u8 = undefined;
                const nv: usize = @intCast(@min(@max(swzb_said_count(), 0), 4));
                for (0..nv) |k| vals[k] = std.mem.sliceTo(swzb_said_value(@intCast(k)), 0);
                return msg.refuseAround("operator {d} of {d} ({s}): {s}", .{ i + 1, n, className(node.class), std.mem.sliceTo(&err, 0) }, std.mem.sliceTo(swzb_said_template(), 0), vals[0..nv]);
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
    const top = maps[owner[f.top]] orelse return msg.refuse("the graph's result was not drawn", .{});
    pic.w = @intCast(swzb_width(top));
    pic.h = @intCast(swzb_height(top));
    pic.rgba = a.alloc(u8, @as(usize, pic.w) * pic.h * 4) catch return msg.oom("the picture");
    swzb_rgba(top, pic.rgba.ptr);
    if (margin != 0 and pic.w == modern.canvasSide() and pic.h == pic.w) {
        // the margin the neighbourhood operators read is cut away
        const side = pic.w - 2 * @as(u32, @intCast(margin));
        const cut = a.alloc(u8, @as(usize, side) * side * 4) catch return msg.oom("the picture");
        for (0..side) |j| {
            const from = ((j + margin) * pic.w + margin) * 4;
            @memcpy(cut[j * side * 4 .. (j + 1) * side * 4], pic.rgba[from .. from + @as(usize, side) * 4]);
        }
        a.free(pic.rgba);
        pic.rgba = cut;
        pic.w = side;
        pic.h = side;
    }
    pic.ops = @intCast(n);
    pic.seconds = now() - t0;
    pic.peak_bytes = swzb_peak();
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
            _ = writeAll(fds[1], &head) and writeAll(fds[1], pic.rgba);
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
        const bytes = @as(u64, pic.w) * pic.h * 4;
        if (bytes == 0 or bytes > (@as(u64, lim.memory_mb) << 20)) {
            how = 1;
        } else {
            pic.rgba = a.alloc(u8, @intCast(bytes)) catch {
                _ = kill(pid, 9);
                var st: c_int = 0;
                _ = waitpid(pid, &st, 0);
                return msg.oom("the picture");
            };
            how = readAll(fds[0], pic.rgba, deadline);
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
