//! swz-mcp: the partners' server. An AI partner reaches one open werkkzeug3 project through the Model Context
//! Protocol: it reads pages, operators and parameters by the names of Farbrausch's own table, draws textures,
//! and changes the project only by journalled steps signed with its name, under the way of working the person
//! chose. It never types a procedure from a description: it edits the document the person has open.
//!
//!   swz-mcp --project FILE.k [--settings FILE] [--person-socket PATH] [--memory-mb N] [--seconds S]
//!           [--ask-seconds S] [--calls-per-10s N]
//!
//! The server goes through the core's C interface only (include/stereo_werkkzeug.h), like every front end.
//!
//! Protocol, each rule with its clause (MCP 2025-11-25 = "L", MCP 2026-07-28 = "M"):
//!   stdio          one JSON-RPC message per line, nothing else on standard output, the log on standard error,
//!                  the server ends when standard input closes (L basic/transports "stdio"; M basic/transports/stdio
//!                  "Shutdown")
//!   two eras       a request with io.modelcontextprotocol/protocolVersion in params._meta is served statelessly
//!                  (M basic/versioning "Backward Compatibility": "A dual-era server selects its behavior from how
//!                  the client opens"); `initialize` selects the 2025-11-25 behaviour for the process
//!   initialize     L basic/lifecycle "Initialization" and "Version Negotiation": the same version back when it is
//!                  2025-11-25, otherwise 2025-11-25, the one legacy revision served
//!   ping           L basic/utilities/ping: an empty result. Not in M (M changelog: removed), so a modern ping is
//!                  -32601
//!   server/discover  M server/discover: supportedVersions, capabilities, serverInfo in _meta, ttlMs, cacheScope
//!   tools/list     L and M server/tools "Listing Tools"; one page, so a cursor is refused with -32602
//!                  (server/utilities/pagination "Error Handling")
//!   tools/call     L and M server/tools "Calling Tools" and "Error Handling": an unknown tool and a request that
//!                  is not a CallToolRequest are protocol errors (-32602); what a tool refuses, a wrong argument
//!                  included, is a result with isError true and the reason as a sentence
//!   errors         -32700 a line that is not JSON, -32600 not a request object, -32601 a method this server does
//!                  not have, -32602 wrong params, -32603 the server's own failure (JSON-RPC 2.0 section 5.1);
//!                  -32022 a protocol version it does not serve, with data.supported and data.requested, and
//!                  -32602 for a modern request without clientCapabilities (M basic "Per-request protocol fields")
//! Not offered, and so not declared in the capabilities: resources, prompts, completion, logging, tasks,
//! subscriptions, sampling, elicitation, roots, and the HTTP transport. A notification is never answered;
//! notifications/cancelled changes nothing because every request is finished before the next line is read.
//!
//! The person's side is not MCP. How partners work is the person's kept choice, read from the settings file
//! (group [Partners], key Mode) and never written here; the person takes or drops a suggestion, undoes, and
//! saves through the person's socket, which the editor will hold. A partner's tools cannot do any of these.
//!
//! Licence: BSD 2-clause, see LICENSE.txt. The operators are Farbrausch's.
const std = @import("std");
const c = @cImport({
    @cInclude("stereo_werkkzeug.h");
});

const Alloc = std.mem.Allocator;
const gpa = std.heap.c_allocator;
const Value = std.json.Value;

pub const server_name = "stereo-werkkzeug";
pub const server_version = "0.3";
const legacy_revision = "2025-11-25";
const modern_revision = "2026-07-28";
const meta_version = "io.modelcontextprotocol/protocolVersion";
const meta_caps = "io.modelcontextprotocol/clientCapabilities";
const meta_client = "io.modelcontextprotocol/clientInfo";
const meta_server = "io.modelcontextprotocol/serverInfo";
const instructions = "One werkkzeug3 project is open. Read it with project_info, list_pages, list_operators, read_operator and list_textures; draw with draw_texture. Every change is a step in the project's journal under your name, and the person who owns the project chose how your steps are taken: applied and shown, kept as a suggestion, or asked about each time. Until the person has chosen, changes are refused. You cannot save, and you cannot answer your own suggestion.";

// ---- libc ----------------------------------------------------------------------------------------------------------
extern "c" fn read(fd: c_int, buf: [*]u8, n: usize) isize;
extern "c" fn write(fd: c_int, buf: [*]const u8, n: usize) isize;
extern "c" fn close(fd: c_int) c_int;
extern "c" fn poll(fds: [*]pollfd, n: c_ulong, timeout_ms: c_int) c_int;
extern "c" fn socket(domain: c_int, kind: c_int, protocol: c_int) c_int;
extern "c" fn bind(fd: c_int, addr: *const sockaddr_un, len: u32) c_int;
extern "c" fn listen(fd: c_int, backlog: c_int) c_int;
extern "c" fn accept(fd: c_int, addr: ?*anyopaque, len: ?*u32) c_int;
extern "c" fn unlink(path: [*:0]const u8) c_int;
extern "c" fn chmod(path: [*:0]const u8, mode: c_uint) c_int;
extern "c" fn umask(mask: c_uint) c_uint;
extern "c" fn getenv(name: [*:0]const u8) ?[*:0]const u8;
extern "c" fn fopen(path: [*:0]const u8, mode: [*:0]const u8) ?*anyopaque;
extern "c" fn fclose(f: *anyopaque) c_int;
extern "c" fn fread(p: [*]u8, size: usize, n: usize, f: *anyopaque) usize;
extern "c" fn fwrite(p: [*]const u8, size: usize, n: usize, f: *anyopaque) usize;
extern "c" fn signal(sig: c_int, handler: usize) usize;
const timespec = extern struct { sec: i64, nsec: i64 };
extern "c" fn clock_gettime(clock: c_int, ts: *timespec) c_int;
const pollfd = extern struct { fd: c_int, events: c_short, revents: c_short };
const sockaddr_un = extern struct { family: u16, path: [108]u8 };
const POLLIN: c_short = 1;
const POLLHUP: c_short = 16;
const POLLERR: c_short = 8;

fn now() f64 {
    var ts: timespec = .{ .sec = 0, .nsec = 0 };
    _ = clock_gettime(1, &ts);
    return @as(f64, @floatFromInt(ts.sec)) + @as(f64, @floatFromInt(ts.nsec)) / 1e9;
}

fn writeAll(fd: c_int, b: []const u8) bool {
    var done: usize = 0;
    while (done < b.len) {
        const r = write(fd, b.ptr + done, b.len - done);
        if (r <= 0) return false;
        done += @intCast(r);
    }
    return true;
}

fn logLine(comptime fmt: []const u8, args: anytype) void {
    var b: [1024]u8 = undefined;
    const s = std.fmt.bufPrint(&b, "swz-mcp: " ++ fmt ++ "\n", args) catch "swz-mcp: (a log line too long)\n";
    _ = writeAll(2, s);
}

fn readFile(a: Alloc, path: []const u8, limit: usize) ?[]u8 {
    var pb: [4096]u8 = undefined;
    const p = std.fmt.bufPrintZ(&pb, "{s}", .{path}) catch return null;
    const f = fopen(p.ptr, "rb") orelse return null;
    defer _ = fclose(f);
    var list: std.ArrayList(u8) = .empty;
    var chunk: [65536]u8 = undefined;
    while (true) {
        const n = fread(&chunk, 1, chunk.len, f);
        if (n == 0) break;
        if (list.items.len + n > limit) return null;
        list.appendSlice(a, chunk[0..n]) catch return null;
    }
    return list.items;
}

// ---- text out --------------------------------------------------------------------------------------------------------

/// A growing piece of JSON text. When memory runs out the piece is marked, and the request ends as -32603.
const Out = struct {
    a: Alloc,
    b: std.ArrayList(u8) = .empty,
    failed: bool = false,

    fn raw(o: *Out, s: []const u8) void {
        o.b.appendSlice(o.a, s) catch {
            o.failed = true;
        };
    }
    fn print(o: *Out, comptime fmt: []const u8, args: anytype) void {
        o.b.print(o.a, fmt, args) catch {
            o.failed = true;
        };
    }
    fn byteEscaped(o: *Out, ch: u21) void {
        switch (ch) {
            '"' => o.raw("\\\""),
            '\\' => o.raw("\\\\"),
            '\n' => o.raw("\\n"),
            '\r' => o.raw("\\r"),
            '\t' => o.raw("\\t"),
            else => {
                if (ch < 0x20 or ch == 0x7f) {
                    o.print("\\u{x:0>4}", .{@as(u32, ch)});
                } else {
                    var u: [4]u8 = undefined;
                    const n = std.unicode.utf8Encode(ch, &u) catch 0;
                    o.raw(u[0..n]);
                }
            },
        }
    }
    /// A JSON string from UTF-8 text (text this program wrote, or text checked before).
    fn str(o: *Out, s: []const u8) void {
        o.raw("\"");
        var i: usize = 0;
        while (i < s.len) {
            const n = std.unicode.utf8ByteSequenceLength(s[i]) catch 1;
            if (n == 1 or i + n > s.len) {
                o.byteEscaped(if (s[i] < 0x80) s[i] else 0xfffd);
                i += 1;
            } else {
                const cp = std.unicode.utf8Decode(s[i .. i + n]) catch 0xfffd;
                o.byteEscaped(cp);
                i += n;
            }
        }
        o.raw("\"");
    }
    /// A JSON string from the project's own text. werkkzeug3 keeps names as single bytes (Latin-1); JSON is UTF-8.
    fn latin1(o: *Out, s: []const u8) void {
        o.raw("\"");
        for (s) |ch| o.byteEscaped(ch);
        o.raw("\"");
    }
};

/// UTF-8 from a partner to the project's single bytes. A character the project cannot hold is refused by name.
fn toLatin1(cx: *Ctx, what: []const u8, s: []const u8) Refusal![]u8 {
    const buf = cx.a.alloc(u8, s.len) catch return cx.fail("out of memory", .{});
    var n: usize = 0;
    var view = std.unicode.Utf8View.init(s) catch return cx.fail("{s} is not valid UTF-8 text", .{what});
    var it = view.iterator();
    while (it.nextCodepoint()) |cp| {
        if (cp > 0xff) return cx.fail("{s} holds the character U+{X:0>4}; a werkkzeug3 project keeps text as single bytes (Latin-1), which cannot hold it", .{ what, @as(u32, cp) });
        if (cp == 0) return cx.fail("{s} holds a zero byte, which ends a text in a werkkzeug3 project", .{what});
        buf[n] = @intCast(cp);
        n += 1;
    }
    return buf[0..n];
}

// ---- the server's state ----------------------------------------------------------------------------------------------

const Refusal = error{Refused};

const State = struct {
    doc: *c.swz_doc,
    project_path: []const u8,
    settings_path: []const u8,
    limits: c.swz_limits_t = .{ .memory_mb = 256, .seconds = 30, .text_rule = 0, .apart = 1 },
    ask_seconds: f64 = 120,
    calls_per_10s: u32 = 120,
    call_times: [512]f64 = [_]f64{0} ** 512,
    call_count: usize = 0,
    initialized: bool = false,
    legacy_client: [128]u8 = undefined,
    legacy_client_len: usize = 0,
    listen_fd: c_int = -1,
    person_fd: c_int = -1,
    person_buf: [4096]u8 = undefined,
    person_len: usize = 0,
    socket_path: [:0]const u8 = "",
};

var st: State = undefined;

/// One request's working memory and what its tool says.
const Ctx = struct {
    a: Alloc,
    out: Out,
    said: [1024]u8 = undefined,
    said_len: usize = 0,
    image: ?[]const u8 = null, // a PNG, to be sent as image content
    partner: []const u8 = "",

    fn fail(cx: *Ctx, comptime fmt: []const u8, args: anytype) Refusal {
        const s = std.fmt.bufPrint(&cx.said, fmt, args) catch blk: {
            const cut = "(the reason was too long to say in full)";
            @memcpy(cx.said[0..cut.len], cut);
            break :blk cx.said[0..cut.len];
        };
        cx.said_len = s.len;
        return error.Refused;
    }
    /// The core refused: its sentence is the reason.
    fn core(cx: *Ctx) Refusal {
        return cx.fail("{s}", .{std.mem.sliceTo(c.swz_message(), 0)});
    }
};

// ---- the person's choice ----------------------------------------------------------------------------------------------

const mode_names = [_][]const u8{ "not chosen", "apply and show", "suggest only", "ask each time" };
const mode_keys = [_][]const u8{ "", "ApplyAndShow", "SuggestOnly", "AskEachTime" };
const how_to_choose = "The person chooses with `wz partners apply-and-show`, `wz partners suggest-only` or `wz partners ask-each-time` (the editor will ask once, offering all three, and keep the answer). A partner cannot choose for the person.";

const ModeRead = union(enum) { mode: u32, not_chosen, unknown: []const u8 };

/// The person's kept choice, from the settings file: group [Partners], key Mode. Read every time it matters, so
/// that a change of mind applies at once. Never written here.
fn readMode(a: Alloc) ModeRead {
    const text = readFile(a, st.settings_path, 1 << 20) orelse return .not_chosen;
    var in_group = false;
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw_line| {
        const line = std.mem.trim(u8, raw_line, " \t\r");
        if (line.len == 0 or line[0] == '#') continue;
        if (line[0] == '[') {
            in_group = std.mem.eql(u8, line, "[Partners]");
            continue;
        }
        if (!in_group) continue;
        const eq = std.mem.indexOfScalar(u8, line, '=') orelse continue;
        if (!std.mem.eql(u8, std.mem.trim(u8, line[0..eq], " \t"), "Mode")) continue;
        const v = std.mem.trim(u8, line[eq + 1 ..], " \t");
        for (mode_keys[1..], 1..) |k, i| if (std.mem.eql(u8, v, k)) return .{ .mode = @intCast(i) };
        return .{ .unknown = v };
    }
    return .not_chosen;
}

/// Bring the document's partner mode in line with the person's kept choice. Refuses when there is none.
fn applyMode(cx: *Ctx) Refusal!u32 {
    switch (readMode(cx.a)) {
        .not_chosen => return cx.fail("The change was refused: the person has not yet chosen how partners work on this project. All three ways are offered: apply and show, suggest only, ask each time. {s}", .{how_to_choose}),
        .unknown => |v| return cx.fail("The change was refused: the settings file names a way of working this server does not know (\"{s}\"), so nothing is assumed. The three ways are apply and show, suggest only and ask each time. {s}", .{ v, how_to_choose }),
        .mode => |m| {
            if (c.swz_partner_mode(st.doc) != m) {
                if (c.swz_set_partner_mode(st.doc, m) != 0) return cx.core();
            }
            return m;
        },
    }
}

// ---- arguments ---------------------------------------------------------------------------------------------------------

const Args = struct {
    cx: *Ctx,
    obj: ?std.json.ObjectMap,
    tool: []const u8,

    /// Every argument must be one the tool has: a misspelt name is said, never dropped.
    fn only(g: Args, comptime names: []const []const u8) Refusal!void {
        const o = g.obj orelse return;
        var it = o.iterator();
        while (it.next()) |e| {
            var known = false;
            inline for (names) |n| {
                if (std.mem.eql(u8, e.key_ptr.*, n)) known = true;
            }
            if (!known) return g.cx.fail("{s} has no argument \"{s}\"", .{ g.tool, e.key_ptr.* });
        }
    }
    fn get(g: Args, name: []const u8) ?Value {
        const o = g.obj orelse return null;
        return o.get(name);
    }
    fn int(g: Args, name: []const u8, lo: i64, hi: i64) Refusal!i64 {
        const v = g.get(name) orelse return g.cx.fail("{s} needs the argument \"{s}\" (a whole number)", .{ g.tool, name });
        return g.intOf(name, v, lo, hi);
    }
    fn intOf(g: Args, name: []const u8, v: Value, lo: i64, hi: i64) Refusal!i64 {
        const n: i64 = switch (v) {
            .integer => |i| i,
            .float => |f| if (f == @floor(f) and f >= -9.0e15 and f <= 9.0e15) @intFromFloat(f) else return g.cx.fail("\"{s}\" must be a whole number, not {d}", .{ name, f }),
            else => return g.cx.fail("\"{s}\" must be a whole number", .{name}),
        };
        if (n < lo or n > hi) return g.cx.fail("\"{s}\" is {d}; it must be from {d} to {d}", .{ name, n, lo, hi });
        return n;
    }
    fn intOr(g: Args, name: []const u8, lo: i64, hi: i64, default: i64) Refusal!i64 {
        const v = g.get(name) orelse return default;
        return g.intOf(name, v, lo, hi);
    }
    fn text(g: Args, name: []const u8) Refusal![]const u8 {
        const v = g.get(name) orelse return g.cx.fail("{s} needs the argument \"{s}\" (a text)", .{ g.tool, name });
        return switch (v) {
            .string => |s| s,
            else => g.cx.fail("\"{s}\" must be a text", .{name}),
        };
    }
    fn textOr(g: Args, name: []const u8, default: []const u8) Refusal![]const u8 {
        if (g.get(name) == null) return default;
        return g.text(name);
    }
    fn flag(g: Args, name: []const u8) Refusal!bool {
        const v = g.get(name) orelse return g.cx.fail("{s} needs the argument \"{s}\" (true or false)", .{ g.tool, name });
        return switch (v) {
            .bool => |b| b,
            else => g.cx.fail("\"{s}\" must be true or false", .{name}),
        };
    }
    fn flagOr(g: Args, name: []const u8, default: bool) Refusal!bool {
        if (g.get(name) == null) return default;
        return g.flag(name);
    }
};

// ---- the operator table, as the C interface gives it --------------------------------------------------------------------

fn classIndex(class_id: u32) ?u32 {
    var i: u32 = 0;
    const n = c.swz_class_count();
    while (i < n) : (i += 1) {
        var ci: c.swz_class_info_t = undefined;
        if (c.swz_class_at(i, &ci) != 0) return null;
        if (ci.id == class_id) return i;
    }
    return null;
}

fn classByName(name: []const u8) ?u32 {
    var i: u32 = 0;
    const n = c.swz_class_count();
    while (i < n) : (i += 1) {
        var ci: c.swz_class_info_t = undefined;
        if (c.swz_class_at(i, &ci) != 0) return null;
        if (std.mem.eql(u8, std.mem.sliceTo(ci.name, 0), name)) return i;
    }
    return null;
}

const WordKind = enum { int, float, colour };

fn isWordLine(kind: u32) bool {
    return switch (kind) {
        c.SWZ_PARAM_INT, c.SWZ_PARAM_FLOAT, c.SWZ_PARAM_ANGLES, c.SWZ_PARAM_POS2D, c.SWZ_PARAM_RGBA, c.SWZ_PARAM_CYCLE, c.SWZ_PARAM_BOOLEAN, c.SWZ_PARAM_MASK, c.SWZ_PARAM_FLAGS => true,
        else => false,
    };
}

fn lineKind(kind: u32) WordKind {
    return switch (kind) {
        c.SWZ_PARAM_FLOAT, c.SWZ_PARAM_ANGLES, c.SWZ_PARAM_POS2D => .float,
        c.SWZ_PARAM_RGBA => .colour,
        else => .int,
    };
}

/// How a parameter word is stored: the class's packing string has one letter per word (the core's own rule,
/// table.wordKind); where it does not cover the word, the panel line decides.
fn wordKind(ci: *const c.swz_class_info_t, index: usize, word_count: usize, line_kind: u32) WordKind {
    const packing = std.mem.sliceTo(ci.packing, 0);
    if (packing.len == word_count and index < packing.len) {
        return switch (packing[index]) {
            'f', 'e', 'g', 'F', 'E', 'G' => .float,
            'c', 'C' => .colour,
            else => .int,
        };
    }
    return lineKind(line_kind);
}

const kind_names = [_][]const u8{ "whole number", "decimal number", "angles", "position", "colour", "choice", "yes or no", "mask", "flags", "link", "string", "file", "text", "spline", "group", "blob", "button", "defaults" };

/// One line of a class's parameter panel that stands for parameter words, under the name a partner uses for it:
/// the panel's label without werkkzeug3's leading "*" (its mark for "can be animated"); a label the panel uses
/// twice gets the word it stands for added, so that every name is one line.
const Line = struct {
    key: []const u8,
    p: c.swz_param_info_t,
    zones: usize,
    /// How many more lines the panel has for the same words under the same label: werkkzeug3 shows one of
    /// them, depending on the operator's other values (Blur's "Passes" with the old or the new parameters).
    more: u32 = 0,
};

fn bare(label: [*c]const u8) []const u8 {
    const l = std.mem.sliceTo(label, 0);
    return if (l.len > 0 and l[0] == '*') l[1..] else l;
}

fn linesOf(a: Alloc, ci_index: u32) ?[]Line {
    var ci: c.swz_class_info_t = undefined;
    if (c.swz_class_at(ci_index, &ci) != 0) return null;
    var list: std.ArrayList(Line) = .empty;
    var k: u32 = 0;
    while (k < ci.param_count) : (k += 1) {
        var p: c.swz_param_info_t = undefined;
        if (c.swz_class_param(ci_index, k, &p) != 0) return null;
        if (!isWordLine(p.kind) or p.offset < 0) continue;
        const zones: usize = if (p.kind == c.SWZ_PARAM_MASK) 1 else @intCast(@max(p.zones, 1));
        // the same label for the same words is one parameter, however many lines the panel has for it
        const again = for (list.items) |*l| {
            if (l.p.offset == p.offset and l.zones == zones and std.mem.eql(u8, bare(l.p.label), bare(p.label))) break l;
        } else null;
        if (again) |l| {
            l.more += 1;
            continue;
        }
        list.append(a, .{ .key = bare(p.label), .p = p, .zones = zones }) catch return null;
    }
    // a name the panel uses for other words too, or no name at all, gets its word: every name is one line
    for (list.items, 0..) |*l, i| {
        var twice = bare(l.p.label).len == 0;
        for (list.items, 0..) |m, j| {
            if (i != j and std.mem.eql(u8, bare(m.p.label), bare(l.p.label))) twice = true;
        }
        if (twice) l.key = std.fmt.allocPrint(a, "{s}{s}[word {d}]", .{ l.key, if (l.key.len != 0) " " else "", l.p.offset }) catch return null;
    }
    return list.items;
}

fn writeWord(o: *Out, kind: WordKind, w: u32) void {
    switch (kind) {
        .int => o.print("{d}", .{@as(i32, @bitCast(w))}),
        .colour => o.print("\"#{x:0>8}\"", .{w}),
        .float => {
            const f: f32 = @bitCast(w);
            if (std.math.isFinite(f)) o.print("{d}", .{f}) else o.print("\"0x{x:0>8}\"", .{w});
        },
    }
}

/// The panel's own range for a number, where the table gives one: what a person could not type, a partner
/// cannot set.
fn inRange(cx: *Ctx, name: []const u8, kind: WordKind, line: *const Line, w: u32) Refusal!void {
    const numeric = switch (line.p.kind) {
        c.SWZ_PARAM_INT, c.SWZ_PARAM_FLOAT, c.SWZ_PARAM_ANGLES, c.SWZ_PARAM_POS2D => true,
        else => false,
    };
    if (!numeric or kind == .colour) return;
    const x: f64 = if (kind == .float) @as(f32, @bitCast(w)) else @floatFromInt(@as(i32, @bitCast(w)));
    if (std.math.isNan(x)) return cx.fail("\"{s}\": the word 0x{x:0>8} is not a number", .{ name, w });
    if (std.math.isFinite(line.p.min) and x < line.p.min) return cx.fail("\"{s}\" is {d}; werkkzeug3's panel takes {d} to {d}", .{ name, x, line.p.min, line.p.max });
    if (std.math.isFinite(line.p.max) and x > line.p.max) return cx.fail("\"{s}\" is {d}; werkkzeug3's panel takes {d} to {d}", .{ name, x, line.p.min, line.p.max });
}

fn parseWord(cx: *Ctx, name: []const u8, kind: WordKind, v: Value) Refusal!u32 {
    switch (v) {
        .string => |s| {
            if (s.len == 10 and std.mem.startsWith(u8, s, "0x")) {
                return std.fmt.parseInt(u32, s[2..], 16) catch return cx.fail("\"{s}\": \"{s}\" is not a word written as 0x and eight hexadecimal digits", .{ name, s });
            }
            if (kind == .colour) {
                if (s.len == 9 and s[0] == '#') {
                    return std.fmt.parseInt(u32, s[1..], 16) catch return cx.fail("\"{s}\": \"{s}\" is not a colour; write #aarrggbb", .{ name, s });
                }
                return cx.fail("\"{s}\": \"{s}\" is not a colour; write #aarrggbb, alpha first", .{ name, s });
            }
            return cx.fail("\"{s}\" is a {s}; \"{s}\" is a text", .{ name, if (kind == .int) "whole number" else "decimal number", s });
        },
        .bool => |b| {
            if (kind != .int) return cx.fail("\"{s}\" is not a yes-or-no parameter", .{name});
            return @intFromBool(b);
        },
        .integer => |i| switch (kind) {
            .int => {
                if (i < -2147483648 or i > 4294967295) return cx.fail("\"{s}\": {d} does not fit a 32-bit word", .{ name, i });
                return if (i < 0) @bitCast(@as(i32, @intCast(i))) else @intCast(i);
            },
            .float => return @bitCast(@as(f32, @floatFromInt(i))),
            .colour => return cx.fail("\"{s}\" is a colour; write it as \"#aarrggbb\"", .{name}),
        },
        .float => |f| switch (kind) {
            .float => {
                const x: f32 = @floatCast(f);
                if (!std.math.isFinite(x)) return cx.fail("\"{s}\": {d} is outside what a single-precision number holds", .{ name, f });
                return @bitCast(x);
            },
            .int => {
                if (f != @floor(f) or f < -2147483648.0 or f > 4294967295.0) return cx.fail("\"{s}\" is a whole number; {d} is not", .{ name, f });
                const i: i64 = @intFromFloat(f);
                return if (i < 0) @bitCast(@as(i32, @intCast(i))) else @intCast(i);
            },
            .colour => return cx.fail("\"{s}\" is a colour; write it as \"#aarrggbb\"", .{name}),
        },
        else => return cx.fail("\"{s}\" must be a number, a colour or a word written as 0x and eight hexadecimal digits", .{name}),
    }
}

// ---- reading the project ---------------------------------------------------------------------------------------------------

fn opById(cx: *Ctx, id: i64) Refusal!c.swz_op_info_t {
    const index = c.swz_op_index(st.doc, @intCast(id));
    if (index < 0) return cx.fail("no operator has the id {d} (ids come from list_operators and list_textures and hold while the project is open)", .{id});
    var op: c.swz_op_info_t = undefined;
    if (c.swz_op_at(st.doc, @intCast(index), &op) != 0) return cx.core();
    return op;
}

fn sha256Hex(bytes: []const u8) [64]u8 {
    var d: [32]u8 = undefined;
    std.crypto.hash.sha2.Sha256.hash(bytes, &d, .{});
    return std.fmt.bytesToHex(d, .lower);
}

fn projectChecksum(cx: *Ctx) Refusal![64]u8 {
    var bytes: [*c]u8 = null;
    var len: usize = 0;
    if (c.swz_write_k(st.doc, &bytes, &len) != 0) return cx.core();
    defer c.swz_free(bytes);
    return sha256Hex(bytes[0..len]);
}

fn writeJournalState(o: *Out) void {
    var ji: c.swz_journal_info_t = undefined;
    c.swz_journal_info(st.doc, &ji);
    o.print("\"journal\":{{\"steps\":{d},\"applied\":{d},\"suggestion_waiting\":{s}}}", .{ ji.steps, ji.applied, if (ji.held != 0) "true" else "false" });
}

fn toolProjectInfo(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{});
    var di: c.swz_doc_info_t = undefined;
    c.swz_doc_info(st.doc, &di);
    var ids: [*c]u32 = null;
    var count: u32 = 0;
    if (c.swz_textures(st.doc, &ids, &count) != 0) return cx.core();
    c.swz_free(ids);
    const sum = try projectChecksum(cx);
    const o = &cx.out;
    o.raw("{\"file\":");
    o.str(std.fs.path.basename(st.project_path));
    o.print(",\"format_version\":{d},\"outer_form\":\"{s}\",\"pages\":{d},\"operators\":{d},\"events\":{d},\"named_textures\":{d},\"sha256_as_it_would_be_written\":\"{s}\",", .{ di.version, if (di.outer_nova != 0) "nova" else "plain", di.pages, di.ops, di.events, count, &sum });
    writeJournalState(o);
    o.raw(",\"partner_mode\":");
    switch (readMode(cx.a)) {
        .not_chosen => o.raw("\"not chosen\""),
        .unknown => o.raw("\"not chosen (the settings file names a way this server does not know)\""),
        .mode => |m| o.str(mode_names[m]),
    }
    o.raw(",\"partner_mode_note\":");
    o.str(how_to_choose);
    o.raw(",\"core\":");
    o.str(std.mem.sliceTo(c.swz_version(), 0));
    o.raw("}");
}

fn toolListPages(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{});
    var di: c.swz_doc_info_t = undefined;
    c.swz_doc_info(st.doc, &di);
    const o = &cx.out;
    o.raw("{\"pages\":[");
    var i: u32 = 0;
    while (i < di.pages) : (i += 1) {
        var pi: c.swz_page_info_t = undefined;
        if (c.swz_page_info(st.doc, i, &pi) != 0) return cx.core();
        if (i != 0) o.raw(",");
        o.print("{{\"page\":{d},\"name\":", .{i});
        o.latin1(pi.name[0..pi.name_len]);
        o.print(",\"operators\":{d}}}", .{pi.ops});
    }
    o.raw("]}");
}

fn writeOpBrief(cx: *Ctx, op: *const c.swz_op_info_t) void {
    const o = &cx.out;
    o.print("{{\"id\":{d},\"class\":", .{op.id});
    if (classIndex(op.op_class)) |ci_index| {
        var ci: c.swz_class_info_t = undefined;
        _ = c.swz_class_at(ci_index, &ci);
        o.str(std.mem.sliceTo(ci.name, 0));
    } else o.print("null,\"class_id\":{d}", .{op.op_class});
    o.raw(",\"name\":");
    o.latin1(op.name[0..op.name_len]);
    o.print(",\"x\":{d},\"y\":{d},\"width\":{d}", .{ op.x, op.y, op.width });
    if (op.bypass != 0) o.raw(",\"bypass\":true");
    if (op.hide != 0) o.raw(",\"hidden\":true");
    if (op.scratch != 0) o.raw(",\"on_scratch_list\":true");
    o.raw("}");
}

fn toolListOperators(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{ "page", "offset", "limit" });
    var di: c.swz_doc_info_t = undefined;
    c.swz_doc_info(st.doc, &di);
    if (di.pages == 0) return cx.fail("the project has no pages", .{});
    const page = try g.int("page", 0, @as(i64, di.pages) - 1);
    const offset = try g.intOr("offset", 0, 1 << 30, 0);
    const limit = try g.intOr("limit", 1, 1000, 200);
    const o = &cx.out;
    o.print("{{\"page\":{d},\"operators\":[", .{page});
    var seen: i64 = 0;
    var written: i64 = 0;
    var i: u32 = 0;
    while (i < di.ops) : (i += 1) {
        var op: c.swz_op_info_t = undefined;
        if (c.swz_op_at(st.doc, i, &op) != 0) return cx.core();
        if (op.page != page) continue;
        if (seen >= offset and written < limit) {
            if (written != 0) o.raw(",");
            writeOpBrief(cx, &op);
            written += 1;
        }
        seen += 1;
    }
    o.print("],\"on_page\":{d},\"offset\":{d},\"returned\":{d}", .{ seen, offset, written });
    if (offset + written < seen) o.print(",\"next_offset\":{d}", .{offset + written});
    o.raw("}");
}

fn toolReadOperator(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{"id"});
    const op = try opById(cx, try g.int("id", 0, 0xffffffff));
    const index: u32 = @intCast(c.swz_op_index(st.doc, op.id));
    const o = &cx.out;
    o.print("{{\"id\":{d},\"class\":", .{op.id});
    const ci_index = classIndex(op.op_class);
    var ci: c.swz_class_info_t = undefined;
    if (ci_index) |x| {
        _ = c.swz_class_at(x, &ci);
        o.str(std.mem.sliceTo(ci.name, 0));
    } else o.raw("null");
    o.print(",\"class_id\":{d},\"name\":", .{op.op_class});
    o.latin1(op.name[0..op.name_len]);
    var pi: c.swz_page_info_t = undefined;
    if (c.swz_page_info(st.doc, op.page, &pi) != 0) return cx.core();
    o.print(",\"page\":{d},\"page_name\":", .{op.page});
    o.latin1(pi.name[0..pi.name_len]);
    o.print(",\"x\":{d},\"y\":{d},\"width\":{d},\"bypass\":{s},\"hidden\":{s},\"on_scratch_list\":{s}", .{ op.x, op.y, op.width, if (op.bypass != 0) "true" else "false", if (op.hide != 0) "true" else "false", if (op.scratch != 0) "true" else "false" });
    if (op.why != 0) {
        o.raw(",\"not_drawn_because\":");
        o.str(std.mem.sliceTo(c.swz_why_text(op.why), 0));
    }
    // inputs
    var inputs: [256]u32 = undefined;
    const n_in = c.swz_op_inputs(st.doc, index, &inputs, inputs.len);
    o.raw(",\"inputs\":[");
    for (inputs[0..@min(n_in, inputs.len)], 0..) |id, k| {
        if (k != 0) o.raw(",");
        o.print("{d}", .{id});
    }
    o.raw("]");
    // parameters by the table's names
    const words = if (op.word_count != 0) op.words[0..op.word_count] else &[_]u32{};
    const covered = cx.a.alloc(bool, words.len) catch return cx.fail("out of memory", .{});
    @memset(covered, false);
    o.raw(",\"parameters\":{");
    if (ci_index) |x| {
        const lines = linesOf(cx.a, x) orelse return cx.fail("out of memory", .{});
        var first = true;
        for (lines) |l| {
            const off: usize = @intCast(l.p.offset);
            if (off + l.zones > words.len) continue; // an older file's operator may hold fewer words than today's panel
            if (!first) o.raw(",");
            first = false;
            o.str(l.key);
            o.raw(":");
            if (l.zones > 1) o.raw("[");
            for (0..l.zones) |z| {
                if (z != 0) o.raw(",");
                writeWord(o, wordKind(&ci, off + z, words.len, l.p.kind), words[off + z]);
                covered[off + z] = true;
            }
            if (l.zones > 1) o.raw("]");
        }
    }
    o.raw("},\"words_without_a_panel_line\":{");
    var first = true;
    for (words, 0..) |w, i| {
        if (covered[i]) continue;
        if (!first) o.raw(",");
        first = false;
        o.print("\"{d}\":\"0x{x:0>8}\"", .{ i, w });
    }
    o.raw("},\"links\":[");
    var k: u32 = 0;
    while (k < op.link_count) : (k += 1) {
        var t: [*c]const u8 = null;
        var len: u32 = 0;
        if (c.swz_op_link(st.doc, op.id, k, &t, &len) != 0) return cx.core();
        if (k != 0) o.raw(",");
        o.latin1(t[0..len]);
    }
    o.raw("],\"strings\":[");
    k = 0;
    while (k < op.string_count) : (k += 1) {
        var t: [*c]const u8 = null;
        var len: u32 = 0;
        if (c.swz_op_string(st.doc, op.id, k, &t, &len) != 0) return cx.core();
        if (k != 0) o.raw(",");
        o.latin1(t[0..len]);
    }
    o.raw("]}");
}

fn latin1Contains(hay: []const u8, needle_utf8: []const u8) bool {
    // compare on the project's bytes; a needle that is plain ASCII is the common case
    return std.mem.indexOf(u8, hay, needle_utf8) != null;
}

fn toolListTextures(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{ "contains", "offset", "limit" });
    const contains_utf8 = try g.textOr("contains", "");
    const contains = try toLatin1(cx, "\"contains\"", contains_utf8);
    const offset = try g.intOr("offset", 0, 1 << 30, 0);
    const limit = try g.intOr("limit", 1, 1000, 200);
    var ids: [*c]u32 = null;
    var count: u32 = 0;
    if (c.swz_textures(st.doc, &ids, &count) != 0) return cx.core();
    defer c.swz_free(ids);
    const o = &cx.out;
    o.raw("{\"textures\":[");
    var seen: i64 = 0;
    var written: i64 = 0;
    for (ids[0..count]) |id| {
        const op = try opById(cx, id);
        const name = op.name[0..op.name_len];
        if (contains.len != 0 and !latin1Contains(name, contains)) continue;
        if (seen >= offset and written < limit) {
            if (written != 0) o.raw(",");
            o.print("{{\"id\":{d},\"name\":", .{id});
            o.latin1(name);
            o.print(",\"page\":{d},\"operators\":{d}}}", .{ op.page, c.swz_graph_size(st.doc, id) });
            written += 1;
        }
        seen += 1;
    }
    o.print("],\"matching\":{d},\"offset\":{d},\"returned\":{d}", .{ seen, offset, written });
    if (offset + written < seen) o.print(",\"next_offset\":{d}", .{offset + written});
    o.raw("}");
}

fn toolListClasses(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{"only_textures"});
    const only_tex = try g.flagOr("only_textures", false);
    const o = &cx.out;
    o.raw("{\"classes\":[");
    var i: u32 = 0;
    var first = true;
    const n = c.swz_class_count();
    while (i < n) : (i += 1) {
        var ci: c.swz_class_info_t = undefined;
        if (c.swz_class_at(i, &ci) != 0) return cx.core();
        if (only_tex and ci.output != 1) continue;
        if (!first) o.raw(",");
        first = false;
        o.raw("{\"class\":");
        o.str(std.mem.sliceTo(ci.name, 0));
        o.print(",\"class_id\":{d},\"makes_kind\":{d},\"inputs\":[{d},{d}],\"drawn_by_this_build\":{s}}}", .{ ci.id, ci.output, ci.min_inputs, ci.max_inputs, if (ci.draws != 0) "true" else "false" });
    }
    o.raw("],\"note\":\"The table is made from Farbrausch's werkkzeug3 sources (WerkClasses[] and the Edit_ functions). makes_kind 1 is a texture.\"}");
}

fn writeNumberOrNull(o: *Out, v: f64) void {
    if (std.math.isFinite(v)) o.print("{d}", .{v}) else o.raw("null");
}

/// The JSON Schema of one class's parameters, made from the table: what set_parameters accepts as "values".
fn writeClassSchema(o: *Out, ci: *const c.swz_class_info_t, lines: []const Line) void {
    const packing = std.mem.sliceTo(ci.packing, 0);
    o.raw("{\"type\":\"object\",\"additionalProperties\":false,\"properties\":{");
    for (lines, 0..) |l, i| {
        if (i != 0) o.raw(",");
        o.str(l.key);
        o.raw(":");
        if (l.zones > 1) o.print("{{\"type\":\"array\",\"minItems\":{d},\"maxItems\":{d},\"items\":", .{ l.zones, l.zones });
        const off: usize = @intCast(l.p.offset);
        const kind = wordKind(ci, off, packing.len, l.p.kind);
        switch (kind) {
            .colour => o.raw("{\"type\":\"string\",\"pattern\":\"^#[0-9a-fA-F]{8}$\"}"),
            .float => {
                o.raw("{\"type\":\"number\"");
                if (std.math.isFinite(l.p.min)) o.print(",\"minimum\":{d}", .{l.p.min});
                if (std.math.isFinite(l.p.max)) o.print(",\"maximum\":{d}", .{l.p.max});
                o.raw("}");
            },
            .int => {
                if (l.p.kind == c.SWZ_PARAM_BOOLEAN) {
                    o.raw("{\"type\":[\"boolean\",\"integer\"]}");
                } else {
                    o.raw("{\"type\":\"integer\"");
                    if (l.p.kind == c.SWZ_PARAM_INT) {
                        if (std.math.isFinite(l.p.min)) o.print(",\"minimum\":{d}", .{l.p.min});
                        if (std.math.isFinite(l.p.max)) o.print(",\"maximum\":{d}", .{l.p.max});
                    }
                    o.raw("}");
                }
            },
        }
        if (l.zones > 1) o.raw("}");
    }
    o.raw("}}");
}

fn toolDescribeClass(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{"class"});
    const name = try g.text("class");
    const ci_index = classByName(name) orelse return cx.fail("the table has no class named \"{s}\"; list_classes gives the names", .{name});
    var ci: c.swz_class_info_t = undefined;
    _ = c.swz_class_at(ci_index, &ci);
    const lines = linesOf(cx.a, ci_index) orelse return cx.fail("out of memory", .{});
    const packing = std.mem.sliceTo(ci.packing, 0);
    const o = &cx.out;
    o.raw("{\"class\":");
    o.str(name);
    o.print(",\"class_id\":{d},\"makes_kind\":{d},\"inputs\":[{d},{d}],\"drawn_by_this_build\":{s},\"parameter_words\":{d},\"parameters\":[", .{ ci.id, ci.output, ci.min_inputs, ci.max_inputs, if (ci.draws != 0) "true" else "false", ci.conv & 0xff });
    for (lines, 0..) |l, i| {
        if (i != 0) o.raw(",");
        o.raw("{\"name\":");
        o.str(l.key);
        o.raw(",\"panel_label\":");
        o.str(std.mem.sliceTo(l.p.label, 0));
        o.raw(",\"kind\":");
        o.str(kind_names[@min(l.p.kind, kind_names.len - 1)]);
        o.print(",\"first_word\":{d},\"words\":{d},\"stored_as\":\"{s}\",\"default\":", .{ l.p.offset, l.zones, @tagName(wordKind(&ci, @intCast(l.p.offset), packing.len, l.p.kind)) });
        if (std.mem.sliceTo(l.p.def_text, 0).len != 0) o.str(std.mem.sliceTo(l.p.def_text, 0)) else o.raw("null");
        o.raw(",\"minimum\":");
        writeNumberOrNull(o, l.p.min);
        o.raw(",\"maximum\":");
        writeNumberOrNull(o, l.p.max);
        const choices = std.mem.sliceTo(l.p.choices, 0);
        if (choices.len != 0) {
            o.raw(",\"choices_as_werkkzeug3_writes_them\":");
            o.str(choices);
        }
        if (l.more != 0) o.print(",\"further_panel_lines_for_the_same_words\":{d}", .{l.more});
        o.raw("}");
    }
    o.raw("],\"other_panel_lines\":[");
    var k: u32 = 0;
    var first = true;
    while (k < ci.param_count) : (k += 1) {
        var p: c.swz_param_info_t = undefined;
        if (c.swz_class_param(ci_index, k, &p) != 0) return cx.core();
        if (isWordLine(p.kind) and p.offset >= 0) continue;
        if (!first) o.raw(",");
        first = false;
        o.raw("{\"panel_label\":");
        o.str(std.mem.sliceTo(p.label, 0));
        o.raw(",\"kind\":");
        o.str(kind_names[@min(p.kind, kind_names.len - 1)]);
        o.print(",\"index\":{d}}}", .{p.offset});
    }
    o.raw("],\"values_schema\":");
    writeClassSchema(o, &ci, lines);
    o.raw(",\"note\":\"A choice, mask or flags line is the whole word as a whole number; several flags lines can share one word, each owning some of its bits, in werkkzeug3's own choice notation. Where the panel has further lines for the same words, werkkzeug3 shows one of them depending on the operator's other values; the first is given here. A number outside the panel's range is refused, as the panel would not take it. Links and strings are set with set_link and set_string by their index.\"}");
}

// ---- pictures ---------------------------------------------------------------------------------------------------------------

/// A PNG with stored (uncompressed) data: every byte of the picture, readable everywhere.
fn png(a: Alloc, w: u32, h: u32, rgba: []const u8) ?[]u8 {
    const row = @as(usize, w) * 4 + 1;
    const raw_len = row * h;
    var o: std.ArrayList(u8) = .empty;
    const Chunk = struct {
        fn f(list: *std.ArrayList(u8), al: Alloc, kind: *const [4]u8, data: []const u8) bool {
            var b: [4]u8 = undefined;
            std.mem.writeInt(u32, &b, @intCast(data.len), .big);
            list.appendSlice(al, &b) catch return false;
            list.appendSlice(al, kind) catch return false;
            list.appendSlice(al, data) catch return false;
            var crc = std.hash.Crc32.init();
            crc.update(kind);
            crc.update(data);
            std.mem.writeInt(u32, &b, crc.final(), .big);
            list.appendSlice(al, &b) catch return false;
            return true;
        }
    };
    o.appendSlice(a, "\x89PNG\r\n\x1a\n") catch return null;
    var ihdr: [13]u8 = undefined;
    std.mem.writeInt(u32, ihdr[0..4], w, .big);
    std.mem.writeInt(u32, ihdr[4..8], h, .big);
    ihdr[8] = 8;
    ihdr[9] = 6; // red, green, blue, alpha
    ihdr[10] = 0;
    ihdr[11] = 0;
    ihdr[12] = 0;
    if (!Chunk.f(&o, a, "IHDR", &ihdr)) return null;
    var z: std.ArrayList(u8) = .empty;
    z.appendSlice(a, &.{ 0x78, 0x01 }) catch return null;
    var pos: usize = 0;
    var line: usize = 0;
    var raw = a.alloc(u8, raw_len) catch return null;
    while (line < h) : (line += 1) {
        raw[line * row] = 0;
        @memcpy(raw[line * row + 1 ..][0 .. row - 1], rgba[line * (row - 1) ..][0 .. row - 1]);
    }
    while (pos < raw_len) {
        const n = @min(raw_len - pos, 65535);
        const last: u8 = if (pos + n == raw_len) 1 else 0;
        var hd: [5]u8 = undefined;
        hd[0] = last;
        std.mem.writeInt(u16, hd[1..3], @intCast(n), .little);
        std.mem.writeInt(u16, hd[3..5], ~@as(u16, @intCast(n)), .little);
        z.appendSlice(a, &hd) catch return null;
        z.appendSlice(a, raw[pos .. pos + n]) catch return null;
        pos += n;
    }
    var ad: [4]u8 = undefined;
    std.mem.writeInt(u32, &ad, std.hash.Adler32.hash(raw), .big);
    z.appendSlice(a, &ad) catch return null;
    if (!Chunk.f(&o, a, "IDAT", z.items)) return null;
    if (!Chunk.f(&o, a, "IEND", "")) return null;
    return o.items;
}

fn textureId(cx: *Ctx, g: Args) Refusal!u32 {
    const v = g.get("texture") orelse return cx.fail("{s} needs the argument \"texture\": a texture's name, or its id", .{g.tool});
    var ids: [*c]u32 = null;
    var count: u32 = 0;
    if (c.swz_textures(st.doc, &ids, &count) != 0) return cx.core();
    defer c.swz_free(ids);
    switch (v) {
        .string => |s| {
            const name = try toLatin1(cx, "\"texture\"", s);
            for (ids[0..count]) |id| {
                const op = try opById(cx, id);
                if (std.mem.eql(u8, op.name[0..op.name_len], name)) return id;
            }
            return cx.fail("no named texture is called \"{s}\"; list_textures gives the names", .{s});
        },
        else => {
            const id = try g.intOf("texture", v, 0, 0xffffffff);
            for (ids[0..count]) |t| if (t == id) return t;
            return cx.fail("the operator {d} is not a named texture the editor's rules draw; list_textures gives them", .{id});
        },
    }
}

fn toolDrawTexture(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{ "texture", "picture", "text_hands_on" });
    const id = try textureId(cx, g);
    const want = try g.textOr("picture", "png");
    const as_png = std.mem.eql(u8, want, "png");
    if (!as_png and !std.mem.eql(u8, want, "none")) return cx.fail("\"picture\" is \"png\" (the picture is sent) or \"none\" (only its size and checksum)", .{});
    var lim = st.limits;
    lim.text_rule = if (try g.flagOr("text_hands_on", false)) 1 else 0;
    var pic: c.swz_picture_t = undefined;
    if (c.swz_draw(st.doc, id, &lim, &pic) != 0) return cx.core();
    defer c.swz_free(pic.rgba);
    const n = @as(usize, pic.width) * pic.height * 4;
    var h = std.crypto.hash.sha2.Sha256.init(.{});
    var hd: [8]u8 = undefined;
    std.mem.writeInt(i32, hd[0..4], @intCast(pic.width), .little);
    std.mem.writeInt(i32, hd[4..8], @intCast(pic.height), .little);
    h.update(&hd);
    h.update(pic.rgba[0..n]);
    var dig: [32]u8 = undefined;
    h.final(&dig);
    const op = try opById(cx, id);
    const o = &cx.out;
    o.print("{{\"id\":{d},\"name\":", .{id});
    o.latin1(op.name[0..op.name_len]);
    o.print(",\"width\":{d},\"height\":{d},\"operators\":{d},\"text_operators_handed_on\":{d},\"sha256\":\"{s}\",\"sha256_covers\":\"width and height as two 32-bit little-endian numbers, then red, green, blue and alpha of every pixel (what `wz manifest` prints)\",\"seconds\":{d:.3},\"peak_megabytes\":{d}}}", .{ pic.width, pic.height, pic.ops, pic.text_handed_on, &std.fmt.bytesToHex(dig, .lower), pic.seconds, pic.peak_bytes >> 20 });
    if (as_png) cx.image = png(cx.a, pic.width, pic.height, pic.rgba[0..n]) orelse return cx.fail("out of memory for the picture", .{});
}

fn toolExportTexture(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{ "texture", "form" });
    const id = try textureId(cx, g);
    const form = try g.textOr("form", "typed-text");
    const o = &cx.out;
    if (std.mem.eql(u8, form, "typed-text")) {
        var text: [*c]u8 = null;
        var len: usize = 0;
        if (c.swz_graph_text(st.doc, id, &text, &len) != 0) return cx.core();
        defer c.swz_free(text);
        o.print("{{\"id\":{d},\"form\":\"typed-text\",\"graph\":", .{id});
        o.latin1(text[0..len]);
        o.raw("}");
    } else if (std.mem.eql(u8, form, "packed")) {
        var bytes: [*c]u8 = null;
        var len: usize = 0;
        if (c.swz_graph_pack(st.doc, id, &bytes, &len) != 0) return cx.core();
        defer c.swz_free(bytes);
        const enc = std.base64.standard.Encoder;
        const b64 = cx.a.alloc(u8, enc.calcSize(len)) catch return cx.fail("out of memory", .{});
        _ = enc.encode(b64, bytes[0..len]);
        o.print("{{\"id\":{d},\"form\":\"packed\",\"bytes\":{d},\"sha256\":\"{s}\",\"base64\":\"{s}\"}}", .{ id, len, &sha256Hex(bytes[0..len]), b64 });
    } else return cx.fail("\"form\" is \"typed-text\" (one operator per line) or \"packed\" (the packed graph STG2, as base64)", .{});
}

fn toolExportProjectText(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{ "labels", "max_bytes" });
    const labels = try g.flagOr("labels", true);
    const max = try g.intOr("max_bytes", 1, 64 << 20, 1 << 20);
    var text: [*c]u8 = null;
    var len: usize = 0;
    if (c.swz_write_text(st.doc, @intFromBool(labels), &text, &len) != 0) return cx.core();
    defer c.swz_free(text);
    if (len > max) return cx.fail("the project as text is {d} bytes, more than max_bytes ({d}); raise max_bytes (up to 67108864), or read it in parts with list_operators and read_operator", .{ len, max });
    const o = &cx.out;
    o.print("{{\"bytes\":{d},\"labels\":{s},\"text\":", .{ len, if (labels) "true" else "false" });
    o.latin1(text[0..len]);
    o.raw("}");
}

fn toolJournal(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{});
    var ji: c.swz_journal_info_t = undefined;
    c.swz_journal_info(st.doc, &ji);
    const o = &cx.out;
    o.raw("{\"steps\":[");
    var i: u32 = 0;
    while (i < ji.steps) : (i += 1) {
        var si: c.swz_step_info_t = undefined;
        if (c.swz_step_at(st.doc, i, &si) != 0) return cx.core();
        if (i != 0) o.raw(",");
        o.print("{{\"step\":{d},\"by\":\"{s}\",\"author\":", .{ i, if (si.author_kind == c.SWZ_PARTNER) "partner" else "person" });
        o.str(si.author[0..si.author_len]);
        o.raw(",\"label\":");
        o.str(si.label[0..si.label_len]);
        const state: []const u8 = if (si.applied != 0) "applied" else if (ji.held != 0 and i == ji.applied) "a suggestion waiting for the person" else "undone";
        o.print(",\"changes\":{d},\"state\":\"{s}\"}}", .{ si.changes, state });
    }
    o.raw("],");
    writeJournalState(o);
    o.raw("}");
}

// ---- changes -------------------------------------------------------------------------------------------------------------------

fn zt(cx: *Ctx, s: []const u8) Refusal![:0]u8 {
    return cx.a.dupeZ(u8, s) catch cx.fail("out of memory", .{});
}

/// Open a step under the partner's name. The label says what the step does; the partner may add why.
fn begin(cx: *Ctx, g: Args, comptime what: []const u8, args: anytype) Refusal!u32 {
    const mode = try applyMode(cx);
    const why = try g.textOr("why", "");
    var lb: [400]u8 = undefined;
    const base = std.fmt.bufPrint(&lb, what, args) catch return cx.fail("the step's label is too long", .{});
    const label = if (why.len != 0) (std.fmt.allocPrint(cx.a, "{s}: {s}", .{ base, why }) catch return cx.fail("out of memory", .{})) else base;
    if (label.len > 300) return cx.fail("\"why\" is too long: a step's label holds 300 bytes at most", .{});
    if (std.mem.indexOfAny(u8, label, "\n\r") != null) return cx.fail("\"why\" must be one line", .{});
    if (c.swz_begin(st.doc, c.SWZ_PARTNER, (try zt(cx, cx.partner)).ptr, (try zt(cx, label)).ptr) != 0) return cx.core();
    return mode;
}

fn cancelStep() void {
    _ = c.swz_cancel(st.doc);
}

/// Close the step and say what became of it under the person's way of working.
fn finish(cx: *Ctx, mode: u32, extra: []const u8) Refusal!void {
    var result: u32 = 0;
    if (c.swz_commit(st.doc, &result) != 0) return cx.core();
    const o = &cx.out;
    o.raw("{\"partner_mode\":");
    o.str(mode_names[mode]);
    o.raw(",\"author\":");
    o.str(cx.partner);
    switch (result) {
        c.SWZ_COMMIT_NOTHING => o.raw(",\"outcome\":\"nothing changed\",\"said\":\"The values were already these; no step was recorded.\""),
        c.SWZ_COMMIT_APPLIED => o.raw(",\"outcome\":\"applied\",\"said\":\"The step is applied and shown under your name; the person can undo it like any other step.\""),
        else => {
            if (mode == c.SWZ_MODE_ASK_EACH_TIME) {
                switch (askThePerson()) {
                    .took => o.raw(",\"outcome\":\"taken\",\"said\":\"The person was asked and took the step; it is applied under your name.\""),
                    .dropped => o.raw(",\"outcome\":\"dropped\",\"said\":\"The person was asked and dropped the step; the project is unchanged.\""),
                    .nobody => o.raw(",\"outcome\":\"waiting\",\"said\":\"The person is asked about each step, and no editor of the person's is connected to ask: the step is kept as a suggestion and the project is unchanged. No further change is taken until the person has answered.\""),
                    .no_answer => o.raw(",\"outcome\":\"waiting\",\"said\":\"The person was asked and has not answered yet: the step is kept as a suggestion and the project is unchanged. No further change is taken until the person has answered.\""),
                }
            } else {
                announce("event: a suggestion waits");
                o.raw(",\"outcome\":\"held\",\"said\":\"The step is kept as a suggestion: the project is unchanged until the person takes it. No further change is taken until the person has taken or dropped it.\"");
            }
        },
    }
    o.raw(",");
    writeJournalState(o);
    o.raw(extra);
    o.raw("}");
}

fn toolSetParameters(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{ "id", "values", "why" });
    const op = try opById(cx, try g.int("id", 0, 0xffffffff));
    const values = switch (g.get("values") orelse return cx.fail("set_parameters needs the argument \"values\": an object of parameter names and their new values", .{})) {
        .object => |o| o,
        else => return cx.fail("\"values\" must be an object of parameter names and their new values", .{}),
    };
    if (values.count() == 0) return cx.fail("\"values\" is empty: name at least one parameter", .{});
    const ci_index = classIndex(op.op_class) orelse return cx.fail("operator {d} is of a class (id {d}) the table does not have, so its parameters have no names", .{ op.id, op.op_class });
    var ci: c.swz_class_info_t = undefined;
    _ = c.swz_class_at(ci_index, &ci);
    const lines = linesOf(cx.a, ci_index) orelse return cx.fail("out of memory", .{});
    const words = cx.a.dupe(u32, if (op.word_count != 0) op.words[0..op.word_count] else &[_]u32{}) catch return cx.fail("out of memory", .{});
    // every value is checked before anything is changed
    var names: Out = .{ .a = cx.a };
    var it = values.iterator();
    var n_set: usize = 0;
    while (it.next()) |e| {
        const key = e.key_ptr.*;
        const line = for (lines) |l| {
            if (std.mem.eql(u8, l.key, key)) break l;
        } else return cx.fail("{s} has no parameter named \"{s}\"; describe_class gives the names", .{ std.mem.sliceTo(ci.name, 0), key });
        const off: usize = @intCast(line.p.offset);
        if (off + line.zones > words.len) return cx.fail("this operator holds {d} parameter words (it was saved by an older werkkzeug3); \"{s}\" stands for words {d} to {d}, which it does not have", .{ words.len, key, off, off + line.zones - 1 });
        if (line.zones == 1) {
            const kind = wordKind(&ci, off, words.len, line.p.kind);
            words[off] = try parseWord(cx, key, kind, e.value_ptr.*);
            try inRange(cx, key, kind, &line, words[off]);
        } else {
            const arr = switch (e.value_ptr.*) {
                .array => |x| x,
                else => return cx.fail("\"{s}\" stands for {d} words: give a list of {d} values", .{ key, line.zones, line.zones }),
            };
            if (arr.items.len != line.zones) return cx.fail("\"{s}\" stands for {d} words; the list has {d} values", .{ key, line.zones, arr.items.len });
            for (arr.items, 0..) |v, z| {
                const kind = wordKind(&ci, off + z, words.len, line.p.kind);
                words[off + z] = try parseWord(cx, key, kind, v);
                try inRange(cx, key, kind, &line, words[off + z]);
            }
        }
        if (n_set != 0) names.raw(", ");
        if (names.b.items.len < 160) names.raw(key) else if (!std.mem.endsWith(u8, names.b.items, "...")) names.raw("...");
        n_set += 1;
    }
    const mode = try begin(cx, g, "set {s} of {s} {d}", .{ names.b.items, std.mem.sliceTo(ci.name, 0), op.id });
    if (c.swz_set_words(st.doc, op.id, 0, words.ptr, @intCast(words.len)) != 0) {
        const e = cx.core();
        cancelStep();
        return e;
    }
    try finish(cx, mode, "");
}

fn simpleChange(cx: *Ctx, g: Args, mode: u32, rc: c_int) Refusal!void {
    _ = g;
    if (rc != 0) {
        const e = cx.core();
        cancelStep();
        return e;
    }
    try finish(cx, mode, "");
}

fn toolRenameOperator(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{ "id", "name", "why" });
    const op = try opById(cx, try g.int("id", 0, 0xffffffff));
    const name = try toLatin1(cx, "\"name\"", try g.text("name"));
    const mode = try begin(cx, g, "name operator {d}", .{op.id});
    try simpleChange(cx, g, mode, c.swz_set_name(st.doc, op.id, name.ptr, @intCast(name.len)));
}

fn toolSetLink(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{ "id", "index", "name", "why" });
    const op = try opById(cx, try g.int("id", 0, 0xffffffff));
    const k = try g.int("index", 0, 255);
    const name = try toLatin1(cx, "\"name\"", try g.text("name"));
    const mode = try begin(cx, g, "set link {d} of operator {d}", .{ k, op.id });
    try simpleChange(cx, g, mode, c.swz_set_link(st.doc, op.id, @intCast(k), name.ptr, @intCast(name.len)));
}

fn toolSetString(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{ "id", "index", "text", "why" });
    const op = try opById(cx, try g.int("id", 0, 0xffffffff));
    const k = try g.int("index", 0, 255);
    const text = try toLatin1(cx, "\"text\"", try g.text("text"));
    const mode = try begin(cx, g, "set string {d} of operator {d}", .{ k, op.id });
    try simpleChange(cx, g, mode, c.swz_set_string(st.doc, op.id, @intCast(k), text.ptr, @intCast(text.len)));
}

fn toolPlaceOperator(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{ "id", "x", "y", "width", "why" });
    const op = try opById(cx, try g.int("id", 0, 0xffffffff));
    const x = try g.intOr("x", -32768, 32767, op.x);
    const y = try g.intOr("y", -32768, 32767, op.y);
    const w = try g.intOr("width", 1, 32767, op.width);
    const mode = try begin(cx, g, "place operator {d} at {d}, {d}, width {d}", .{ op.id, x, y, w });
    try simpleChange(cx, g, mode, c.swz_place(st.doc, op.id, @intCast(x), @intCast(y), @intCast(w)));
}

fn toolSetBypass(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{ "id", "on", "why" });
    const op = try opById(cx, try g.int("id", 0, 0xffffffff));
    const on = try g.flag("on");
    const mode = try begin(cx, g, "{s} operator {d}", .{ if (on) "bypass" else "stop bypassing", op.id });
    try simpleChange(cx, g, mode, c.swz_set_bypass(st.doc, op.id, @intFromBool(on)));
}

fn toolSetHidden(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{ "id", "on", "why" });
    const op = try opById(cx, try g.int("id", 0, 0xffffffff));
    const on = try g.flag("on");
    const mode = try begin(cx, g, "{s} operator {d}", .{ if (on) "hide" else "show", op.id });
    try simpleChange(cx, g, mode, c.swz_set_hide(st.doc, op.id, @intFromBool(on)));
}

fn toolAddOperator(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{ "class", "page", "x", "y", "width", "name", "why" });
    const class_name = try g.text("class");
    const ci_index = classByName(class_name) orelse return cx.fail("the table has no class named \"{s}\"; list_classes gives the names", .{class_name});
    var ci: c.swz_class_info_t = undefined;
    _ = c.swz_class_at(ci_index, &ci);
    var di: c.swz_doc_info_t = undefined;
    c.swz_doc_info(st.doc, &di);
    if (di.pages == 0) return cx.fail("the project has no pages; add_page first", .{});
    const page = try g.int("page", 0, @as(i64, di.pages) - 1);
    const x = try g.int("x", -32768, 32767);
    const y = try g.int("y", -32768, 32767);
    const w = try g.intOr("width", 1, 32767, 3);
    const name = try toLatin1(cx, "\"name\"", try g.textOr("name", ""));
    const mode = try begin(cx, g, "add {s} on page {d} at {d}, {d}", .{ class_name, page, x, y });
    var id: u32 = 0;
    if (c.swz_add_op(st.doc, ci.id, @intCast(page), @intCast(x), @intCast(y), @intCast(w), name.ptr, @intCast(name.len), &id) != 0) {
        const e = cx.core();
        cancelStep();
        return e;
    }
    var extra: [64]u8 = undefined;
    try finish(cx, mode, std.fmt.bufPrint(&extra, ",\"new_operator_id\":{d}", .{id}) catch "");
}

fn toolRemoveOperator(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{ "id", "why" });
    const op = try opById(cx, try g.int("id", 0, 0xffffffff));
    const mode = try begin(cx, g, "remove operator {d}", .{op.id});
    try simpleChange(cx, g, mode, c.swz_remove_op(st.doc, op.id));
}

fn toolAddPage(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{ "name", "why" });
    const name_utf8 = try g.text("name");
    const name = try toLatin1(cx, "\"name\"", name_utf8);
    const mode = try begin(cx, g, "add the page \"{s}\"", .{name_utf8[0..@min(name_utf8.len, 100)]});
    var index: u32 = 0;
    if (c.swz_add_page(st.doc, name.ptr, @intCast(name.len), &index) != 0) {
        const e = cx.core();
        cancelStep();
        return e;
    }
    var extra: [64]u8 = undefined;
    try finish(cx, mode, std.fmt.bufPrint(&extra, ",\"new_page\":{d}", .{index}) catch "");
}

fn toolRenamePage(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{ "page", "name", "why" });
    const page = try g.int("page", 0, 0x7fffffff);
    const name = try toLatin1(cx, "\"name\"", try g.text("name"));
    const mode = try begin(cx, g, "name page {d}", .{page});
    try simpleChange(cx, g, mode, c.swz_rename_page(st.doc, @intCast(page), name.ptr, @intCast(name.len)));
}

fn toolRemovePage(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{ "page", "why" });
    const page = try g.int("page", 0, 0x7fffffff);
    const mode = try begin(cx, g, "remove page {d}", .{page});
    try simpleChange(cx, g, mode, c.swz_remove_page(st.doc, @intCast(page)));
}

/// A partner takes back its own last step, and only where its steps are applied directly. Everything else in
/// the journal is the person's to undo.
fn toolUndo(cx: *Ctx, g: Args) Refusal!void {
    try g.only(&.{});
    const mode = try applyMode(cx);
    var ji: c.swz_journal_info_t = undefined;
    c.swz_journal_info(st.doc, &ji);
    if (ji.held != 0) return cx.fail("a suggestion of a partner waits for the person's answer; only the person takes or drops it", .{});
    if (mode != c.SWZ_MODE_APPLY_AND_SHOW) return cx.fail("the person chose \"{s}\": every step in the journal is one the person took, so only the person undoes", .{mode_names[mode]});
    if (ji.applied == 0) return cx.fail("there is nothing to undo", .{});
    var si: c.swz_step_info_t = undefined;
    if (c.swz_step_at(st.doc, ji.applied - 1, &si) != 0) return cx.core();
    if (si.author_kind != c.SWZ_PARTNER) return cx.fail("the last step (\"{s}\") is {s}'s, a person's; a partner undoes only a partner's step", .{ si.label[0..@min(si.label_len, 200)], si.author[0..@min(si.author_len, 100)] });
    var label: Out = .{ .a = cx.a };
    label.str(si.label[0..si.label_len]);
    var author: Out = .{ .a = cx.a };
    author.str(si.author[0..si.author_len]);
    if (c.swz_undo(st.doc) != 0) return cx.core();
    const o = &cx.out;
    o.raw("{\"outcome\":\"undone\",\"step_label\":");
    o.raw(label.b.items);
    o.raw(",\"step_author\":");
    o.raw(author.b.items);
    o.raw(",\"said\":\"The step was taken back; the person can do it again.\",");
    writeJournalState(o);
    o.raw("}");
}

// ---- the tools' table ------------------------------------------------------------------------------------------------------------

const Tool = struct {
    name: []const u8,
    title: []const u8,
    description: []const u8,
    /// The properties of the input schema as JSON text, and which are required. "@classes" stands for the list
    /// of class names, written from the operator table when the list is asked for.
    properties: []const u8,
    required: []const u8 = "",
    changes: bool = false,
    call: *const fn (*Ctx, Args) Refusal!void,
};

const why_prop = ",\"why\":{\"type\":\"string\",\"description\":\"One line for the journal: why this change.\"}";
const id_prop = "\"id\":{\"type\":\"integer\",\"minimum\":0,\"description\":\"The operator's id, from list_operators or list_textures.\"}";
const texture_prop = "\"texture\":{\"type\":[\"string\",\"integer\"],\"description\":\"A named texture: its name, or its id.\"}";
const paging_props = "\"offset\":{\"type\":\"integer\",\"minimum\":0},\"limit\":{\"type\":\"integer\",\"minimum\":1,\"maximum\":1000}";

const tools = [_]Tool{
    .{ .name = "project_info", .title = "The open project", .description = "What the open werkkzeug3 project holds, the SHA-256 of the file as it would be written now, the journal's state, and how the person chose that partners work.", .properties = "", .call = toolProjectInfo },
    .{ .name = "list_pages", .title = "Pages", .description = "The project's pages with their names and how many operators each holds.", .properties = "", .call = toolListPages },
    .{ .name = "list_operators", .title = "Operators of a page", .description = "The operators on one page: id, class, name and place on the page's grid. An operator takes as inputs the operators in the row right above it that overlap it sideways.", .properties = "\"page\":{\"type\":\"integer\",\"minimum\":0}," ++ paging_props, .required = "\"page\"", .call = toolListOperators },
    .{ .name = "read_operator", .title = "One operator", .description = "One operator in full: its class, its inputs, and every parameter under the name werkkzeug3's own panel gives it.", .properties = id_prop, .required = "\"id\"", .call = toolReadOperator },
    .{ .name = "list_textures", .title = "Named textures", .description = "The named textures the editor's rules draw, with the number of operators behind each.", .properties = "\"contains\":{\"type\":\"string\",\"description\":\"Only names that hold this text.\"}," ++ paging_props, .call = toolListTextures },
    .{ .name = "list_classes", .title = "Operator classes", .description = "Every operator class of Farbrausch's table: its name, what it makes, how many inputs it takes and whether this build draws it.", .properties = "\"only_textures\":{\"type\":\"boolean\"}", .call = toolListClasses },
    .{ .name = "describe_class", .title = "One operator class", .description = "The parameters of one operator class as the table has them (name, kind, words, default, range, choices), and the JSON Schema of what set_parameters takes for an operator of this class.", .properties = "\"class\":{\"type\":\"string\",\"enum\":@classes}", .required = "\"class\"", .call = toolDescribeClass },
    .{ .name = "draw_texture", .title = "Draw a texture", .description = "Draw one named texture with Farbrausch's operators, inside the server's memory and time limits. Returns the picture as a PNG and its SHA-256, or with picture \"none\" only the checksum, to compare before and after a change.", .properties = texture_prop ++ ",\"picture\":{\"type\":\"string\",\"enum\":[\"png\",\"none\"]},\"text_hands_on\":{\"type\":\"boolean\",\"description\":\"A Text operator is not drawn yet. false (the default): a texture that has one is refused by name. true: Text hands its input on unchanged, and the answer says how many did.\"}", .required = "\"texture\"", .call = toolDrawTexture },
    .{ .name = "export_texture", .title = "Export a texture's operators", .description = "One texture's operators in the edition's portable forms: typed text, one operator per line, or the packed graph (STG2) as base64. Nothing is written to disk.", .properties = texture_prop ++ ",\"form\":{\"type\":\"string\",\"enum\":[\"typed-text\",\"packed\"]}", .required = "\"texture\"", .call = toolExportTexture },
    .{ .name = "export_project_text", .title = "Export the project as text", .description = "The whole project in the core's text form, which reads back to the same bytes. Nothing is written to disk; only the person saves.", .properties = "\"labels\":{\"type\":\"boolean\",\"description\":\"Each parameter as Label=value (the default) or as bare values.\"},\"max_bytes\":{\"type\":\"integer\",\"minimum\":1,\"maximum\":67108864,\"description\":\"Refuse when the text is longer (default 1048576).\"}", .call = toolExportProjectText },
    .{ .name = "journal", .title = "The journal", .description = "Every step of the journal: who made it (a person or a partner, by name), its label, and whether it is applied, undone or a suggestion waiting for the person.", .properties = "", .call = toolJournal },
    .{ .name = "set_parameters", .title = "Change parameters", .description = "Change parameters of one operator, by the names describe_class and read_operator give. One step in the journal under your name, taken the way the person chose.", .properties = id_prop ++ ",\"values\":{\"type\":\"object\",\"minProperties\":1,\"description\":\"Parameter names and their new values; describe_class gives the schema for the operator's class.\"}" ++ why_prop, .required = "\"id\",\"values\"", .changes = true, .call = toolSetParameters },
    .{ .name = "rename_operator", .title = "Name an operator", .description = "Give an operator a name, or with an empty name take it away. One journalled step.", .properties = id_prop ++ ",\"name\":{\"type\":\"string\"}" ++ why_prop, .required = "\"id\",\"name\"", .changes = true, .call = toolRenameOperator },
    .{ .name = "set_link", .title = "Set a link", .description = "Set one of an operator's links (the name of another operator) by its index. One journalled step.", .properties = id_prop ++ ",\"index\":{\"type\":\"integer\",\"minimum\":0},\"name\":{\"type\":\"string\"}" ++ why_prop, .required = "\"id\",\"index\",\"name\"", .changes = true, .call = toolSetLink },
    .{ .name = "set_string", .title = "Set a string", .description = "Set one of an operator's strings by its index. One journalled step.", .properties = id_prop ++ ",\"index\":{\"type\":\"integer\",\"minimum\":0},\"text\":{\"type\":\"string\"}" ++ why_prop, .required = "\"id\",\"index\",\"text\"", .changes = true, .call = toolSetString },
    .{ .name = "place_operator", .title = "Move an operator", .description = "Move or widen an operator on its page's grid; which operators feed which follows from the places. One journalled step.", .properties = id_prop ++ ",\"x\":{\"type\":\"integer\"},\"y\":{\"type\":\"integer\"},\"width\":{\"type\":\"integer\",\"minimum\":1}" ++ why_prop, .required = "\"id\"", .changes = true, .call = toolPlaceOperator },
    .{ .name = "set_bypass", .title = "Bypass an operator", .description = "Switch an operator's bypass on or off: a bypassed operator stands for its first input. One journalled step.", .properties = id_prop ++ ",\"on\":{\"type\":\"boolean\"}" ++ why_prop, .required = "\"id\",\"on\"", .changes = true, .call = toolSetBypass },
    .{ .name = "set_hidden", .title = "Hide an operator", .description = "Switch an operator's hide mark on or off. One journalled step.", .properties = id_prop ++ ",\"on\":{\"type\":\"boolean\"}" ++ why_prop, .required = "\"id\",\"on\"", .changes = true, .call = toolSetHidden },
    .{ .name = "add_operator", .title = "Add an operator", .description = "Put a new operator of a class of the table on a page, with the parameters werkkzeug3's own panel gives a new operator of that class. One journalled step.", .properties = "\"class\":{\"type\":\"string\",\"enum\":@classes},\"page\":{\"type\":\"integer\",\"minimum\":0},\"x\":{\"type\":\"integer\"},\"y\":{\"type\":\"integer\"},\"width\":{\"type\":\"integer\",\"minimum\":1},\"name\":{\"type\":\"string\"}" ++ why_prop, .required = "\"class\",\"page\",\"x\",\"y\"", .changes = true, .call = toolAddOperator },
    .{ .name = "remove_operator", .title = "Remove an operator", .description = "Take an operator out of the project. One journalled step; undo brings it back.", .properties = id_prop ++ why_prop, .required = "\"id\"", .changes = true, .call = toolRemoveOperator },
    .{ .name = "add_page", .title = "Add a page", .description = "Add an empty page. One journalled step.", .properties = "\"name\":{\"type\":\"string\"}" ++ why_prop, .required = "\"name\"", .changes = true, .call = toolAddPage },
    .{ .name = "rename_page", .title = "Name a page", .description = "Give a page another name. One journalled step.", .properties = "\"page\":{\"type\":\"integer\",\"minimum\":0},\"name\":{\"type\":\"string\"}" ++ why_prop, .required = "\"page\",\"name\"", .changes = true, .call = toolRenamePage },
    .{ .name = "remove_page", .title = "Remove a page", .description = "Take a page out of the project. One journalled step; undo brings it back.", .properties = "\"page\":{\"type\":\"integer\",\"minimum\":0}" ++ why_prop, .required = "\"page\"", .changes = true, .call = toolRemovePage },
    .{ .name = "undo", .title = "Take back your last step", .description = "Take back the journal's last step when it is a partner's and the person chose \"apply and show\". In the other ways of working, and for a person's step, only the person undoes.", .properties = "", .changes = true, .call = toolUndo },
};

fn writeClassEnum(o: *Out) void {
    o.raw("[");
    var i: u32 = 0;
    const n = c.swz_class_count();
    while (i < n) : (i += 1) {
        var ci: c.swz_class_info_t = undefined;
        if (c.swz_class_at(i, &ci) != 0) continue;
        if (i != 0) o.raw(",");
        o.str(std.mem.sliceTo(ci.name, 0));
    }
    o.raw("]");
}

fn writeToolList(o: *Out) void {
    o.raw("\"tools\":[");
    for (tools, 0..) |t, i| {
        if (i != 0) o.raw(",");
        o.raw("{\"name\":");
        o.str(t.name);
        o.raw(",\"title\":");
        o.str(t.title);
        o.raw(",\"description\":");
        o.str(t.description);
        o.raw(",\"inputSchema\":{\"type\":\"object\",\"additionalProperties\":false");
        if (t.properties.len != 0) {
            o.raw(",\"properties\":{");
            var rest = t.properties;
            while (std.mem.indexOf(u8, rest, "@classes")) |at| {
                o.raw(rest[0..at]);
                writeClassEnum(o);
                rest = rest[at + "@classes".len ..];
            }
            o.raw(rest);
            o.raw("}");
        }
        if (t.required.len != 0) {
            o.raw(",\"required\":[");
            o.raw(t.required);
            o.raw("]");
        }
        // a change is never destructive (the journal undoes it), never reaches outside the project
        o.print("}},\"annotations\":{{\"readOnlyHint\":{s},\"destructiveHint\":false,\"idempotentHint\":{s},\"openWorldHint\":false}}}}", .{ if (t.changes) "false" else "true", if (t.changes) "false" else "true" });
    }
    o.raw("]");
}

// ---- the person's socket ----------------------------------------------------------------------------------------------------------

fn tellPerson(line: []const u8) void {
    if (st.person_fd < 0) return;
    if (!writeAll(st.person_fd, line)) {
        _ = close(st.person_fd);
        st.person_fd = -1;
    }
}

fn openPersonSocket(path: [:0]const u8) bool {
    var addr: sockaddr_un = .{ .family = 1, .path = [_]u8{0} ** 108 };
    if (path.len >= addr.path.len) {
        logLine("the person's socket path is longer than {d} bytes: {s}", .{ addr.path.len - 1, path });
        return false;
    }
    @memcpy(addr.path[0..path.len], path);
    const fd = socket(1, 1, 0); // AF_UNIX, SOCK_STREAM
    if (fd < 0) {
        logLine("the person's socket could not be made", .{});
        return false;
    }
    // Whatever already has this name is the person's and stays: the server makes a new socket or does not start.
    const old = umask(0o177); // the socket belongs to this user alone
    const rc = bind(fd, &addr, @sizeOf(sockaddr_un));
    _ = umask(old);
    if (rc != 0) {
        logLine("the person's socket could not be made at {s}: the name is taken, or its folder cannot be written. Nothing was removed; name another path, or remove a socket left by a server that was stopped by force.", .{path});
        _ = close(fd);
        return false;
    }
    if (listen(fd, 1) != 0) {
        logLine("the person's socket at {s} could not be listened on", .{path});
        _ = close(fd);
        _ = unlink(path.ptr);
        return false;
    }
    st.listen_fd = fd;
    st.socket_path = path;
    return true;
}

fn personReply(comptime fmt: []const u8, args: anytype) void {
    var b: [1400]u8 = undefined;
    const s = std.fmt.bufPrint(&b, fmt ++ "\n", args) catch "refused: the answer was too long to say\n";
    tellPerson(s);
}

const PersonAnswer = enum { none, took, dropped };

/// One line from the person's front end. The person, and only the person, takes or drops a suggestion,
/// undoes and redoes anything, and saves.
fn personCommand(line: []const u8) PersonAnswer {
    const msg = struct {
        fn f() []const u8 {
            return std.mem.sliceTo(c.swz_message(), 0);
        }
    }.f;
    if (std.mem.eql(u8, line, "take")) {
        if (c.swz_take(st.doc) != 0) {
            personReply("refused: {s}", .{msg()});
            return .none;
        }
        personReply("ok: the suggestion is taken", .{});
        return .took;
    }
    if (std.mem.eql(u8, line, "drop")) {
        if (c.swz_drop(st.doc) != 0) {
            personReply("refused: {s}", .{msg()});
            return .none;
        }
        personReply("ok: the suggestion is dropped", .{});
        return .dropped;
    }
    if (std.mem.eql(u8, line, "undo")) {
        if (c.swz_undo(st.doc) != 0) personReply("refused: {s}", .{msg()}) else personReply("ok: undone", .{});
        return .none;
    }
    if (std.mem.eql(u8, line, "redo")) {
        if (c.swz_redo(st.doc) != 0) personReply("refused: {s}", .{msg()}) else personReply("ok: done again", .{});
        return .none;
    }
    if (std.mem.eql(u8, line, "status")) {
        var ji: c.swz_journal_info_t = undefined;
        c.swz_journal_info(st.doc, &ji);
        if (ji.held != 0) {
            var si: c.swz_step_info_t = undefined;
            if (c.swz_step_at(st.doc, ji.applied, &si) == 0) {
                personReply("ok: {d} steps, {d} applied; a suggestion waits, by {s}: {s}", .{ ji.steps, ji.applied, si.author[0..@min(si.author_len, 200)], si.label[0..@min(si.label_len, 400)] });
                return .none;
            }
        }
        personReply("ok: {d} steps, {d} applied; no suggestion waits", .{ ji.steps, ji.applied });
        return .none;
    }
    if (std.mem.startsWith(u8, line, "save ")) {
        const path = line[5..];
        var bytes: [*c]u8 = null;
        var len: usize = 0;
        if (c.swz_write_k(st.doc, &bytes, &len) != 0) {
            personReply("refused: {s}", .{msg()});
            return .none;
        }
        defer c.swz_free(bytes);
        var pb: [4096]u8 = undefined;
        const p = std.fmt.bufPrintZ(&pb, "{s}", .{path}) catch {
            personReply("refused: the path is too long", .{});
            return .none;
        };
        const f = fopen(p.ptr, "wb") orelse {
            personReply("refused: {s} cannot be written", .{path});
            return .none;
        };
        const good = fwrite(bytes, 1, len, f) == len;
        if (fclose(f) != 0 or !good) {
            personReply("refused: writing {s} failed; the file may be incomplete", .{path});
            return .none;
        }
        personReply("ok: saved {d} bytes to {s}, SHA-256 {s}", .{ len, path, &sha256Hex(bytes[0..len]) });
        return .none;
    }
    personReply("refused: \"{s}\" is not one of take, drop, undo, redo, status, save PATH", .{line[0..@min(line.len, 100)]});
    return .none;
}

/// Read what the person's front end sent; run each whole line. The last take or drop is the answer.
fn servicePerson() PersonAnswer {
    var answer: PersonAnswer = .none;
    const r = read(st.person_fd, st.person_buf[st.person_len..].ptr, st.person_buf.len - st.person_len);
    if (r <= 0) {
        _ = close(st.person_fd);
        st.person_fd = -1;
        st.person_len = 0;
        return .none;
    }
    st.person_len += @intCast(r);
    while (std.mem.indexOfScalar(u8, st.person_buf[0..st.person_len], '\n')) |nl| {
        var line_copy: [4096]u8 = undefined;
        const line = std.mem.trim(u8, st.person_buf[0..nl], " \r\t");
        @memcpy(line_copy[0..line.len], line);
        const rest = st.person_len - (nl + 1);
        std.mem.copyForwards(u8, st.person_buf[0..rest], st.person_buf[nl + 1 .. st.person_len]);
        st.person_len = rest;
        if (line.len != 0) {
            const a = personCommand(line_copy[0..line.len]);
            if (a != .none) answer = a;
        }
        if (st.person_fd < 0) return answer;
    }
    if (st.person_len == st.person_buf.len) { // a line longer than the buffer is no command
        st.person_len = 0;
        personReply("refused: the line is too long", .{});
    }
    return answer;
}

fn acceptPerson() void {
    const fd = accept(st.listen_fd, null, null);
    if (fd < 0) return;
    if (st.person_fd >= 0) { // one front end at a time: the person's editor
        _ = writeAll(fd, "refused: another front end of the person is connected\n");
        _ = close(fd);
        return;
    }
    st.person_fd = fd;
    st.person_len = 0;
    personReply("ok: stereo-werkkzeug, the person's side; take, drop, undo, redo, status, save PATH", .{});
}

const Asked = enum { took, dropped, nobody, no_answer };

/// Tell the person's front end, unasked, that a suggestion waits: who wants what. A line that begins with
/// "ask" or "event" is such a notice; an answer to a command begins with "ok" or "refused".
fn announce(comptime head: []const u8) void {
    var ji: c.swz_journal_info_t = undefined;
    c.swz_journal_info(st.doc, &ji);
    var si: c.swz_step_info_t = undefined;
    if (c.swz_step_at(st.doc, ji.applied, &si) == 0) {
        personReply(head ++ ": {s} wants to: {s} (take or drop)", .{ si.author[0..@min(si.author_len, 200)], si.label[0..@min(si.label_len, 400)] });
    } else personReply(head ++ ": a partner's suggestion waits (take or drop)", .{});
}

/// "Ask each time": the person's front end is told that a suggestion waits, and the partner's call waits for
/// the person's take or drop, up to the asking time.
fn askThePerson() Asked {
    if (st.person_fd < 0) return .nobody;
    announce("ask");
    const deadline = now() + st.ask_seconds;
    while (st.person_fd >= 0) {
        const left = deadline - now();
        if (left <= 0) return .no_answer;
        var p = [1]pollfd{.{ .fd = st.person_fd, .events = POLLIN, .revents = 0 }};
        const pr = poll(&p, 1, @intFromFloat(@min(left * 1000 + 1, 2e9)));
        if (pr == 0) return .no_answer;
        if (pr < 0) continue;
        switch (servicePerson()) {
            .took => return .took,
            .dropped => return .dropped,
            .none => {},
        }
    }
    return .nobody; // the front end left before answering
}

// ---- JSON-RPC ---------------------------------------------------------------------------------------------------------------------

fn sendError(a: Alloc, id_text: []const u8, code: i32, message: []const u8, data: ?[]const u8) void {
    var o: Out = .{ .a = a };
    o.print("{{\"jsonrpc\":\"2.0\",\"id\":{s},\"error\":{{\"code\":{d},\"message\":", .{ id_text, code });
    o.str(message);
    if (data) |d| {
        o.raw(",\"data\":");
        o.raw(d);
    }
    o.raw("}}\n");
    if (o.failed) {
        _ = writeAll(1, "{\"jsonrpc\":\"2.0\",\"id\":null,\"error\":{\"code\":-32603,\"message\":\"Out of memory.\"}}\n");
        return;
    }
    _ = writeAll(1, o.b.items);
}

fn sendResult(a: Alloc, id_text: []const u8, body: []const u8) void {
    var o: Out = .{ .a = a };
    o.print("{{\"jsonrpc\":\"2.0\",\"id\":{s},\"result\":{{", .{id_text});
    o.raw(body);
    o.raw("}}\n");
    if (o.failed) return sendError(a, id_text, -32603, "Out of memory for the answer.", null);
    _ = writeAll(1, o.b.items);
}

fn allowCall() bool {
    const t = now();
    var kept: usize = 0;
    for (st.call_times[0..st.call_count]) |x| {
        if (t - x < 10.0) {
            st.call_times[kept] = x;
            kept += 1;
        }
    }
    st.call_count = kept;
    if (kept >= st.calls_per_10s or kept >= st.call_times.len) return false;
    st.call_times[kept] = t;
    st.call_count = kept + 1;
    return true;
}

fn serverInfoMeta(o: *Out) void {
    o.raw("\"_meta\":{\"" ++ meta_server ++ "\":{\"name\":\"" ++ server_name ++ "\",\"title\":\"Stereo Werkkzeug\",\"version\":\"" ++ server_version ++ "\"}}");
}

const capabilities = "{\"tools\":{\"listChanged\":false}}";

/// One line from standard input: answer it, or for a notification do not.
fn handleLine(a: Alloc, line: []const u8) void {
    const t0 = now();
    const parsed = std.json.parseFromSliceLeaky(Value, a, line, .{}) catch {
        logLine("- -32700", .{});
        return sendError(a, "null", -32700, "Parse error: the line is not valid JSON.", null);
    };
    const obj = switch (parsed) {
        .object => |o| o,
        .array => {
            logLine("- -32600", .{});
            return sendError(a, "null", -32600, "Invalid request: a list of messages (a batch) is not part of MCP since 2025-06-18; send one JSON object per line.", null);
        },
        else => {
            logLine("- -32600", .{});
            return sendError(a, "null", -32600, "Invalid request: a message is one JSON object.", null);
        },
    };
    // the id, as the client wrote it
    var id_text: ?[]const u8 = null;
    var id_bad = false;
    if (obj.get("id")) |idv| switch (idv) {
        .integer => |i| id_text = std.fmt.allocPrint(a, "{d}", .{i}) catch null,
        .string => |s| {
            var o: Out = .{ .a = a };
            o.str(s);
            id_text = if (o.failed) null else o.b.items;
        },
        else => id_bad = true,
    };
    const version_ok = if (obj.get("jsonrpc")) |v| switch (v) {
        .string => |s| std.mem.eql(u8, s, "2.0"),
        else => false,
    } else false;
    const method: ?[]const u8 = if (obj.get("method")) |m| switch (m) {
        .string => |s| s,
        else => null,
    } else null;
    if (method == null and (obj.contains("result") or obj.contains("error")) and version_ok) {
        // a response: this server never asks the client anything, so there is nothing it could answer
        logLine("a response nobody asked for was not used", .{});
        return;
    }
    if (!version_ok) {
        logLine("- -32600", .{});
        return sendError(a, id_text orelse "null", -32600, "Invalid request: \"jsonrpc\" must be \"2.0\".", null);
    }
    if (id_bad) {
        logLine("- -32600", .{});
        return sendError(a, "null", -32600, "Invalid request: the id must be a string or a whole number, and not null.", null);
    }
    const m = method orelse {
        logLine("- -32600", .{});
        return sendError(a, id_text orelse "null", -32600, "Invalid request: no method.", null);
    };
    var params_obj: ?std.json.ObjectMap = null;
    var params_bad = false;
    if (obj.get("params")) |p| switch (p) {
        .object => |o| params_obj = o,
        else => params_bad = true,
    };
    const is = struct {
        fn f(x: []const u8, y: []const u8) bool {
            return std.mem.eql(u8, x, y);
        }
    }.f;
    // notifications are never answered (JSON-RPC 2.0 section 4.1)
    const id = id_text orelse {
        if (is(m, "notifications/initialized")) {
            if (!st.initialized) logLine("notifications/initialized came before initialize; nothing was changed", .{});
        } else if (!std.mem.startsWith(u8, m, "notifications/")) {
            logLine("the notification {s} is not one this server knows; it was not used", .{m[0..@min(m.len, 80)]});
        }
        return;
    };
    if (params_bad) {
        logLine("{s} -32602", .{m[0..@min(m.len, 60)]});
        return sendError(a, id, -32602, "Invalid params: \"params\" must be an object.", null);
    }
    // which era: a request that carries its protocol version is modern, whatever came before
    var meta: ?std.json.ObjectMap = null;
    if (params_obj) |p| {
        if (p.get("_meta")) |mv| switch (mv) {
            .object => |o| meta = o,
            else => {
                logLine("{s} -32602", .{m[0..@min(m.len, 60)]});
                return sendError(a, id, -32602, "Invalid params: \"_meta\" must be an object.", null);
            },
        };
    }
    const modern = if (meta) |mo| mo.contains(meta_version) else false;
    var partner: []const u8 = "";
    if (modern) {
        const mo = meta.?;
        const v: []const u8 = switch (mo.get(meta_version).?) {
            .string => |s| s,
            else => {
                logLine("{s} -32602", .{m[0..@min(m.len, 60)]});
                return sendError(a, id, -32602, "Invalid params: " ++ meta_version ++ " must be a string.", null);
            },
        };
        if (!is(v, modern_revision)) {
            var d: Out = .{ .a = a };
            d.raw("{\"supported\":[\"" ++ modern_revision ++ "\",\"" ++ legacy_revision ++ "\"],\"requested\":");
            d.str(v);
            d.raw("}");
            logLine("{s} -32022", .{m[0..@min(m.len, 60)]});
            return sendError(a, id, -32022, "Unsupported protocol version", if (d.failed) null else d.b.items);
        }
        const caps_ok = if (mo.get(meta_caps)) |cv| cv == .object else false;
        if (!caps_ok) {
            logLine("{s} -32602", .{m[0..@min(m.len, 60)]});
            return sendError(a, id, -32602, "Invalid params: every request carries " ++ meta_caps ++ " (an object) in params._meta.", null);
        }
        if (mo.get(meta_client)) |cv| switch (cv) {
            .object => |co| if (co.get("name")) |nv| switch (nv) {
                .string => |s| partner = s,
                else => {},
            },
            else => {},
        };
    } else {
        if (is(m, "server/discover")) {
            logLine("{s} -32602", .{m});
            return sendError(a, id, -32602, "Invalid params: server/discover needs params._meta with " ++ meta_version ++ " and " ++ meta_caps ++ ".", null);
        }
        if (!st.initialized and !is(m, "initialize") and !is(m, "ping")) {
            logLine("{s} -32602", .{m[0..@min(m.len, 60)]});
            return sendError(a, id, -32602, "Invalid params: this request carries no " ++ meta_version ++ " in params._meta (MCP " ++ modern_revision ++ "), and no initialize was sent before it (MCP " ++ legacy_revision ++ ").", null);
        }
        partner = st.legacy_client[0..st.legacy_client_len];
    }
    const rt: []const u8 = if (modern) "\"resultType\":\"complete\"," else "";

    if (is(m, "initialize")) {
        if (modern) {
            logLine("initialize -32601", .{});
            return sendError(a, id, -32601, "Method not found: initialize is not a method of MCP " ++ modern_revision ++ "; send it without a protocol version in _meta for MCP " ++ legacy_revision ++ ".", null);
        }
        const p = params_obj orelse {
            logLine("initialize -32602", .{});
            return sendError(a, id, -32602, "Invalid params: initialize needs protocolVersion, capabilities and clientInfo.", null);
        };
        const pv_ok = if (p.get("protocolVersion")) |v| v == .string else false;
        const caps_ok = if (p.get("capabilities")) |v| v == .object else false;
        var name: ?[]const u8 = null;
        if (p.get("clientInfo")) |cv| switch (cv) {
            .object => |co| if (co.get("name")) |nv| switch (nv) {
                .string => |s| name = s,
                else => {},
            },
            else => {},
        };
        if (!pv_ok or !caps_ok or name == null) {
            logLine("initialize -32602", .{});
            return sendError(a, id, -32602, "Invalid params: initialize needs protocolVersion (a string), capabilities (an object) and clientInfo with a name.", null);
        }
        st.initialized = true;
        st.legacy_client_len = @min(name.?.len, st.legacy_client.len);
        @memcpy(st.legacy_client[0..st.legacy_client_len], name.?[0..st.legacy_client_len]);
        var o: Out = .{ .a = a };
        // the one legacy revision served is answered whatever was asked: the client decides whether it can speak it
        o.raw("\"protocolVersion\":\"" ++ legacy_revision ++ "\",\"capabilities\":" ++ capabilities ++ ",\"serverInfo\":{\"name\":\"" ++ server_name ++ "\",\"title\":\"Stereo Werkkzeug\",\"version\":\"" ++ server_version ++ "\"},\"instructions\":");
        o.str(instructions);
        logLine("initialize ok {d:.1}ms", .{(now() - t0) * 1000});
        return sendResult(a, id, o.b.items);
    }
    if (is(m, "ping")) {
        if (modern) {
            logLine("ping -32601", .{});
            return sendError(a, id, -32601, "Method not found: ping is not a method of MCP " ++ modern_revision ++ ".", null);
        }
        logLine("ping ok", .{});
        return sendResult(a, id, "");
    }
    if (is(m, "server/discover")) {
        var o: Out = .{ .a = a };
        o.raw(rt);
        o.raw("\"supportedVersions\":[\"" ++ modern_revision ++ "\"],\"capabilities\":" ++ capabilities ++ ",\"instructions\":");
        o.str(instructions);
        // what this process serves does not change while it runs; the answer is this user's own
        o.raw(",\"ttlMs\":3600000,\"cacheScope\":\"private\",");
        serverInfoMeta(&o);
        logLine("server/discover ok", .{});
        return sendResult(a, id, o.b.items);
    }
    if (is(m, "tools/list")) {
        if (params_obj) |p| if (p.get("cursor")) |_| {
            logLine("tools/list -32602", .{});
            return sendError(a, id, -32602, "Invalid params: the tools are one page; there is no cursor to continue from.", null);
        };
        var o: Out = .{ .a = a };
        o.raw(rt);
        writeToolList(&o);
        if (modern) {
            o.raw(",\"ttlMs\":3600000,\"cacheScope\":\"private\",");
            serverInfoMeta(&o);
        }
        logLine("tools/list ok {d:.1}ms", .{(now() - t0) * 1000});
        return sendResult(a, id, o.b.items);
    }
    if (is(m, "tools/call")) {
        const p = params_obj orelse {
            logLine("tools/call -32602", .{});
            return sendError(a, id, -32602, "Invalid params: tools/call needs a name.", null);
        };
        const name: []const u8 = if (p.get("name")) |nv| switch (nv) {
            .string => |s| s,
            else => "",
        } else "";
        if (name.len == 0) {
            logLine("tools/call -32602", .{});
            return sendError(a, id, -32602, "Invalid params: tools/call needs \"name\", a string.", null);
        }
        var args_obj: ?std.json.ObjectMap = null;
        if (p.get("arguments")) |av| switch (av) {
            .object => |o| args_obj = o,
            else => {
                logLine("tools/call -32602", .{});
                return sendError(a, id, -32602, "Invalid params: \"arguments\" must be an object.", null);
            },
        };
        const tool = for (&tools) |*t| {
            if (is(t.name, name)) break t;
        } else {
            var mb: [200]u8 = undefined;
            logLine("tools/call -32602", .{});
            return sendError(a, id, -32602, std.fmt.bufPrint(&mb, "Unknown tool: {s}", .{name[0..@min(name.len, 100)]}) catch "Unknown tool", null);
        };
        var cx: Ctx = .{ .a = a, .out = .{ .a = a } };
        cx.partner = if (partner.len != 0) partner else "an unnamed partner";
        var refused = false;
        if (!allowCall()) {
            _ = cx.fail("Too many calls: this server takes {d} tool calls in ten seconds. Wait a moment and call again.", .{st.calls_per_10s}) catch {};
            refused = true;
        } else {
            tool.call(&cx, .{ .cx = &cx, .obj = args_obj, .tool = tool.name }) catch {
                refused = true;
            };
        }
        var o: Out = .{ .a = a };
        o.raw(rt);
        if (refused) {
            o.raw("\"content\":[{\"type\":\"text\",\"text\":");
            o.str(cx.said[0..cx.said_len]);
            o.raw("}],\"isError\":true");
        } else {
            if (cx.out.failed) {
                logLine("tools/call {s} -32603", .{tool.name});
                return sendError(a, id, -32603, "Out of memory for the answer.", null);
            }
            o.raw("\"content\":[{\"type\":\"text\",\"text\":");
            o.str(cx.out.b.items);
            o.raw("}");
            if (cx.image) |img| {
                const enc = std.base64.standard.Encoder;
                const b64 = a.alloc(u8, enc.calcSize(img.len)) catch {
                    logLine("tools/call {s} -32603", .{tool.name});
                    return sendError(a, id, -32603, "Out of memory for the picture.", null);
                };
                _ = enc.encode(b64, img);
                o.raw(",{\"type\":\"image\",\"mimeType\":\"image/png\",\"data\":\"");
                o.raw(b64);
                o.raw("\"}");
            }
            o.raw("],\"structuredContent\":");
            o.raw(cx.out.b.items);
            o.raw(",\"isError\":false");
        }
        if (modern) {
            o.raw(",");
            serverInfoMeta(&o);
        }
        logLine("tools/call {s} {s} {d:.1}ms", .{ tool.name, if (refused) "refused" else "ok", (now() - t0) * 1000 });
        return sendResult(a, id, o.b.items);
    }
    logLine("{s} -32601", .{m[0..@min(m.len, 60)]});
    var mb: [200]u8 = undefined;
    return sendError(a, id, -32601, std.fmt.bufPrint(&mb, "Method not found: {s}. This server has initialize, ping, server/discover, tools/list and tools/call.", .{m[0..@min(m.len, 80)]}) catch "Method not found", null);
}

// ---- main -------------------------------------------------------------------------------------------------------------------------

fn usage() u8 {
    logLine("usage: swz-mcp --project FILE.k [--settings FILE] [--person-socket PATH] [--memory-mb N] [--seconds S] [--ask-seconds S] [--calls-per-10s N]", .{});
    return 2;
}

fn defaultSettingsPath(a: Alloc) ?[]const u8 {
    if (getenv("XDG_CONFIG_HOME")) |x| {
        const s = std.mem.sliceTo(x, 0);
        if (s.len != 0) return std.fmt.allocPrint(a, "{s}/stereowerkkzeugrc", .{s}) catch null;
    }
    if (getenv("HOME")) |h| {
        const s = std.mem.sliceTo(h, 0);
        if (s.len != 0) return std.fmt.allocPrint(a, "{s}/.config/stereowerkkzeugrc", .{s}) catch null;
    }
    return null;
}

pub fn main(init: std.process.Init.Minimal) u8 {
    const argv = init.args.vector;
    var project: ?[]const u8 = null;
    var settings: ?[]const u8 = null;
    var person_socket: ?[:0]const u8 = null;
    var limits: c.swz_limits_t = .{ .memory_mb = 256, .seconds = 30, .text_rule = 0, .apart = 1 };
    var ask_seconds: f64 = 120;
    var calls: u32 = 120;
    var i: usize = 1;
    while (i < argv.len) : (i += 1) {
        const arg = std.mem.sliceTo(argv[i], 0);
        const has_value = i + 1 < argv.len;
        const value: [:0]const u8 = if (has_value) std.mem.sliceTo(argv[i + 1], 0) else "";
        const eq = std.mem.eql;
        if (!has_value) {
            logLine("{s} needs a value, or is not an option", .{arg});
            return usage();
        }
        if (eq(u8, arg, "--project")) {
            project = value;
        } else if (eq(u8, arg, "--settings")) {
            settings = value;
        } else if (eq(u8, arg, "--person-socket")) {
            person_socket = value;
        } else if (eq(u8, arg, "--memory-mb")) {
            limits.memory_mb = std.fmt.parseInt(u32, value, 10) catch 0;
            if (limits.memory_mb < 1 or limits.memory_mb > 65536) {
                logLine("--memory-mb is {s}; it must be 1 to 65536", .{value});
                return 2;
            }
        } else if (eq(u8, arg, "--seconds")) {
            limits.seconds = std.fmt.parseFloat(f64, value) catch 0;
            if (!(limits.seconds > 0 and limits.seconds <= 86400)) {
                logLine("--seconds is {s}; it must be above 0 and at most 86400", .{value});
                return 2;
            }
        } else if (eq(u8, arg, "--ask-seconds")) {
            ask_seconds = std.fmt.parseFloat(f64, value) catch -1;
            if (!(ask_seconds >= 0 and ask_seconds <= 86400)) {
                logLine("--ask-seconds is {s}; it must be 0 to 86400", .{value});
                return 2;
            }
        } else if (eq(u8, arg, "--calls-per-10s")) {
            calls = std.fmt.parseInt(u32, value, 10) catch 0;
            if (calls < 1 or calls > 512) {
                logLine("--calls-per-10s is {s}; it must be 1 to 512", .{value});
                return 2;
            }
        } else {
            logLine("{s} is not an option", .{arg});
            return usage();
        }
        i += 1;
    }
    const path = project orelse {
        logLine("no project: --project FILE.k names the werkkzeug3 project to open", .{});
        return usage();
    };
    const bytes = readFile(gpa, path, 1 << 30) orelse {
        logLine("cannot read {s}", .{path});
        return 1;
    };
    const doc = c.swz_open_k(bytes.ptr, bytes.len) orelse {
        logLine("{s}: {s}", .{ path, std.mem.sliceTo(c.swz_message(), 0) });
        return 1;
    };
    gpa.free(bytes);
    const settings_path = settings orelse defaultSettingsPath(gpa) orelse {
        logLine("no settings file can be named: neither XDG_CONFIG_HOME nor HOME is set, and --settings was not given. Nothing is assumed about the person's choice, so the server does not start.", .{});
        return 1;
    };
    st = .{ .doc = doc, .project_path = path, .settings_path = settings_path, .limits = limits, .ask_seconds = ask_seconds, .calls_per_10s = calls };
    _ = signal(13, 1); // SIGPIPE ignored: a front end that left is noticed by the failed write
    if (person_socket) |ps| {
        if (!openPersonSocket(ps)) return 1;
    }
    defer {
        if (st.listen_fd >= 0) {
            _ = close(st.listen_fd);
            _ = unlink(st.socket_path.ptr);
        }
    }
    logLine("serving {s} (MCP {s} and {s}); the person's choice is read from {s}", .{ path, legacy_revision, modern_revision, settings_path });

    const max_line = 16 << 20;
    var line: std.ArrayList(u8) = .empty;
    var skipping = false; // inside a line that was too long
    var buf: [65536]u8 = undefined;
    var arena_state = std.heap.ArenaAllocator.init(gpa);
    while (true) {
        var fds: [3]pollfd = undefined;
        var n: usize = 0;
        fds[n] = .{ .fd = 0, .events = POLLIN, .revents = 0 };
        n += 1;
        var listen_at: ?usize = null;
        var person_at: ?usize = null;
        if (st.listen_fd >= 0) {
            listen_at = n;
            fds[n] = .{ .fd = st.listen_fd, .events = POLLIN, .revents = 0 };
            n += 1;
        }
        if (st.person_fd >= 0) {
            person_at = n;
            fds[n] = .{ .fd = st.person_fd, .events = POLLIN, .revents = 0 };
            n += 1;
        }
        const pr = poll(&fds, n, -1);
        if (pr < 0) continue;
        if (person_at) |k| if (fds[k].revents != 0) {
            _ = servicePerson();
        };
        if (listen_at) |k| if (fds[k].revents != 0) acceptPerson();
        if (fds[0].revents == 0) continue;
        const r = read(0, &buf, buf.len);
        if (r <= 0) break; // standard input closed: the client is done
        var rest: []const u8 = buf[0..@intCast(r)];
        while (rest.len != 0) {
            const nl = std.mem.indexOfScalar(u8, rest, '\n');
            const part = if (nl) |k| rest[0..k] else rest;
            if (!skipping) {
                if (line.items.len + part.len > max_line) {
                    skipping = true;
                    line.clearRetainingCapacity();
                    sendError(gpa, "null", -32600, "Invalid request: the line is longer than 16 MiB.", null);
                } else line.appendSlice(gpa, part) catch {
                    skipping = true;
                    line.clearRetainingCapacity();
                    sendError(gpa, "null", -32603, "Out of memory for the line.", null);
                };
            }
            if (nl) |k| {
                if (!skipping) {
                    const trimmed = std.mem.trim(u8, line.items, " \t\r");
                    if (trimmed.len != 0) {
                        handleLine(arena_state.allocator(), trimmed);
                        _ = arena_state.reset(.retain_capacity);
                    }
                }
                skipping = false;
                line.clearRetainingCapacity();
                rest = rest[k + 1 ..];
            } else rest = rest[rest.len..];
        }
    }
    c.swz_close(st.doc);
    return 0;
}
