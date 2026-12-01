//! swz-mcp: the partners' server. An AI partner reaches one open werkkzeug3 project through the Model Context
//! Protocol: it reads pages, operators and parameters by the names of Farbrausch's own table, draws textures,
//! and changes the project only by journalled steps signed with its name, under the way of working the person
//! chose. It never types a procedure from a description: it edits the document the person has open.
//!
//!   swz-mcp --project FILE.k [--settings FILE] [--person-socket PATH] [--memory-mb N] [--seconds S]
//!           [--ask-seconds S] [--calls-per-10s N]
//!   swz-mcp --attach SOCKET [--calls-per-10s N]
//!
//! With --project the server holds the project itself (no window). With --attach the person's editor holds it:
//! the server passes each tool call to the editor's socket, and the editor runs the same tools on the document in
//! its window (see "attached to the person's editor" below). The tools are src/partners.zig in both.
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
const partners = @import("partners.zig");
const note_locale = @import("note_locale.zig");
const help = @import("help.zig");
const c = partners.c;
const Out = partners.Out;
const Ctx = partners.Ctx;
const ModeRead = partners.ModeRead;
const Asked = partners.Asked;
const mode_keys = partners.mode_keys;
const tools = partners.tools;
const writeToolList = partners.writeToolList;
const sha256Hex = partners.sha256Hex;

const Alloc = std.mem.Allocator;
const gpa = std.heap.c_allocator;
const Value = std.json.Value;

pub const server_name = "stereo-werkkzeug";
pub const server_version = "0.4";
const legacy_revision = "2025-11-25";
const modern_revision = "2026-07-28";
const meta_version = "io.modelcontextprotocol/protocolVersion";
const meta_caps = "io.modelcontextprotocol/clientCapabilities";
const meta_client = "io.modelcontextprotocol/clientInfo";
const meta_server = "io.modelcontextprotocol/serverInfo";
const meta_note_language = "sparkylinux.org/noteLanguage";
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

// ---- the server's state ----------------------------------------------------------------------------------------------

const State = struct {
    project_path: []const u8,
    settings_path: []const u8,
    ask_seconds: f64 = 120,
    calls_per_10s: u32 = 120,
    call_times: [512]f64 = [_]f64{0} ** 512,
    call_count: usize = 0,
    initialized: bool = false,
    legacy_client: [128]u8 = undefined,
    legacy_client_len: usize = 0,
    /// Attached to a front end that holds the project (the editor): its socket, and the connection when there is one.
    attach_path: [:0]const u8 = "",
    attach_fd: c_int = -1,
    attach_said_hello: bool = false,
    attach_buf: std.ArrayList(u8) = .empty,
    listen_fd: c_int = -1,
    person_fd: c_int = -1,
    person_buf: [4096]u8 = undefined,
    person_len: usize = 0,
    socket_path: [:0]const u8 = "",
};

var st: State = undefined;

// ---- the person's choice ----------------------------------------------------------------------------------------------

const how_to_choose = "The person chooses with `wz partners apply-and-show`, `wz partners suggest-only` or `wz partners ask-each-time` (the editor will ask once, offering all three, and keep the answer). A partner cannot choose for the person.";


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
        if (c.swz_take(partners.st.doc) != 0) {
            personReply("refused: {s}", .{msg()});
            return .none;
        }
        personReply("ok: the suggestion is taken", .{});
        return .took;
    }
    if (std.mem.eql(u8, line, "drop")) {
        if (c.swz_drop(partners.st.doc) != 0) {
            personReply("refused: {s}", .{msg()});
            return .none;
        }
        personReply("ok: the suggestion is dropped", .{});
        return .dropped;
    }
    if (std.mem.eql(u8, line, "undo")) {
        if (c.swz_undo(partners.st.doc) != 0) personReply("refused: {s}", .{msg()}) else personReply("ok: undone", .{});
        return .none;
    }
    if (std.mem.eql(u8, line, "redo")) {
        if (c.swz_redo(partners.st.doc) != 0) personReply("refused: {s}", .{msg()}) else personReply("ok: done again", .{});
        return .none;
    }
    if (std.mem.eql(u8, line, "status")) {
        var ji: c.swz_journal_info_t = undefined;
        c.swz_journal_info(partners.st.doc, &ji);
        if (ji.held != 0) {
            var si: c.swz_step_info_t = undefined;
            if (c.swz_step_at(partners.st.doc, ji.applied, &si) == 0) {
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
        if (c.swz_write_k(partners.st.doc, &bytes, &len) != 0) {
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


/// Tell the person's front end, unasked, that a suggestion waits: who wants what. A line that begins with
/// "ask" or "event" is such a notice; an answer to a command begins with "ok" or "refused".
fn announce(comptime head: []const u8) void {
    var ji: c.swz_journal_info_t = undefined;
    c.swz_journal_info(partners.st.doc, &ji);
    var si: c.swz_step_info_t = undefined;
    if (c.swz_step_at(partners.st.doc, ji.applied, &si) == 0) {
        personReply(head ++ ": {s} wants to: {s} (take or drop)", .{ si.author[0..@min(si.author_len, 200)], si.label[0..@min(si.label_len, 400)] });
    } else personReply(head ++ ": a partner's suggestion waits (take or drop)", .{});
}

fn suggestionWaits() void {
    announce("event: a suggestion waits");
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

// ---- attached to the person's editor -----------------------------------------------------------------------------------
//
// With --attach PATH the project is not this server's: the person has it open in the editor, which listens on
// PATH (a socket of the person's own, mode 0600). Each tool call goes there as one line of JSON,
//   {"partner":NAME,"tool":NAME,"arguments":{...}}
// and comes back as one line,
//   {"refused":BOOL,"text":TEXT,"png":BASE64 (only with a picture)}
// The editor runs the same tools (src/partners.zig, through the front library) on the document in its window,
// under the way of working the person chose there, and shows what the partner did. No editor at PATH is said
// to the partner as a sentence; nothing is opened behind the person's back.

extern "c" fn connect(fd: c_int, addr: *const sockaddr_un, len: u32) c_int;

fn writeValue(o: *Out, v: Value) void {
    switch (v) {
        .null => o.raw("null"),
        .bool => |b| o.raw(if (b) "true" else "false"),
        .integer => |i| o.print("{d}", .{i}),
        .float => |f| if (std.math.isFinite(f)) o.print("{d}", .{f}) else o.raw("null"),
        .number_string => |t| o.raw(t),
        .string => |t| o.str(t),
        .array => |arr| {
            o.raw("[");
            for (arr.items, 0..) |x, i| {
                if (i != 0) o.raw(",");
                writeValue(o, x);
            }
            o.raw("]");
        },
        .object => |obj| {
            o.raw("{");
            var it = obj.iterator();
            var first = true;
            while (it.next()) |e| {
                if (!first) o.raw(",");
                first = false;
                o.str(e.key_ptr.*);
                o.raw(":");
                writeValue(o, e.value_ptr.*);
            }
            o.raw("}");
        },
    }
}

fn attachConnect() bool {
    if (st.attach_fd >= 0) return true;
    var addr: sockaddr_un = .{ .family = 1, .path = [_]u8{0} ** 108 };
    if (st.attach_path.len >= addr.path.len) return false;
    @memcpy(addr.path[0..st.attach_path.len], st.attach_path);
    const fd = socket(1, 1, 0);
    if (fd < 0) return false;
    if (connect(fd, &addr, @sizeOf(sockaddr_un)) != 0) {
        _ = close(fd);
        return false;
    }
    st.attach_fd = fd;
    st.attach_buf.clearRetainingCapacity();
    return true;
}

/// Tells the editor who this server's client is, so that the person sees which partner connected (and is asked,
/// the first time, how partners work). A line of its own, with no answer.
fn attachHello(a: Alloc, partner: []const u8) void {
    if (!attachConnect() or st.attach_said_hello) return;
    var o: Out = .{ .a = a };
    o.raw("{\"hello\":true,\"partner\":");
    o.str(partner);
    o.raw("}\n");
    if (!o.failed and writeAll(st.attach_fd, o.b.items)) st.attach_said_hello = true else attachDrop();
}

fn attachDrop() void {
    if (st.attach_fd >= 0) _ = close(st.attach_fd);
    st.attach_fd = -1;
    st.attach_said_hello = false;
}

fn relaySays(a: Alloc, comptime fmt: []const u8, args: anytype) partners.Answer {
    return .{ .refused = true, .text = std.fmt.allocPrint(a, fmt, args) catch "The editor could not be reached." };
}

fn relay(a: Alloc, partner: []const u8, tool: []const u8, args_obj: ?std.json.ObjectMap) partners.Answer {
    const no_editor = "No editor of the person's holds a project at {s}. The person opens the project in Stereo Werkkzeug; then call again. Nothing was opened or changed.";
    if (!attachConnect()) return relaySays(a, no_editor, .{st.attach_path});
    attachHello(a, partner);
    if (st.attach_fd < 0) return relaySays(a, no_editor, .{st.attach_path});
    var o: Out = .{ .a = a };
    o.raw("{\"partner\":");
    o.str(partner);
    o.raw(",\"tool\":");
    o.str(tool);
    o.raw(",\"arguments\":");
    if (args_obj) |obj| writeValue(&o, .{ .object = obj }) else o.raw("{}");
    o.raw("}\n");
    if (o.failed) return relaySays(a, "Out of memory for the call.", .{});
    if (!writeAll(st.attach_fd, o.b.items)) {
        attachDrop();
        return relaySays(a, no_editor, .{st.attach_path});
    }
    // the editor's one line; it may wait for the person (ask each time), so there is no hurry here
    st.attach_buf.clearRetainingCapacity();
    var chunk: [65536]u8 = undefined;
    while (std.mem.indexOfScalar(u8, st.attach_buf.items, '\n') == null) {
        const r = read(st.attach_fd, &chunk, chunk.len);
        if (r <= 0) {
            attachDrop();
            return relaySays(a, "The person's editor closed while the call waited for it; whether the step was taken is in the editor's journal. Call project_info once the editor is open again.", .{});
        }
        if (st.attach_buf.items.len + @as(usize, @intCast(r)) > (96 << 20)) {
            attachDrop();
            return relaySays(a, "The editor's answer is longer than this server takes.", .{});
        }
        st.attach_buf.appendSlice(gpa, chunk[0..@intCast(r)]) catch {
            attachDrop();
            return relaySays(a, "Out of memory for the editor's answer.", .{});
        };
    }
    const nl = std.mem.indexOfScalar(u8, st.attach_buf.items, '\n').?;
    const parsed = std.json.parseFromSliceLeaky(Value, a, st.attach_buf.items[0..nl], .{}) catch return relaySays(a, "The editor's answer is not JSON.", .{});
    const obj = switch (parsed) {
        .object => |x| x,
        else => return relaySays(a, "The editor's answer is not an object.", .{}),
    };
    const text: []const u8 = if (obj.get("text")) |t| switch (t) {
        .string => |x| x,
        else => "",
    } else "";
    const was_refused = if (obj.get("refused")) |t| switch (t) {
        .bool => |x| x,
        else => true,
    } else true;
    var answer: partners.Answer = .{ .refused = was_refused, .text = text };
    if (obj.get("png")) |t| switch (t) {
        .string => |x| answer.image_base64 = x,
        else => {},
    };
    if (was_refused) {
        if (obj.get("refusal_catalogue")) |catalogue| {
            if (catalogue == .object) answer.refusal_catalogue = catalogue.object;
        }
    }
    return answer;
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
    // attached to the person's editor: it is told who this server's client is, once per connection
    if (st.attach_path.len != 0 and (is(m, "tools/list") or is(m, "tools/call"))) attachHello(a, partner);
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
        const who = if (partner.len != 0) partner else "an unnamed partner";
        var answer: partners.Answer = undefined;
        if (!allowCall()) {
            var tb: [160]u8 = undefined;
            answer = .{ .refused = true, .text = a.dupe(u8, std.fmt.bufPrint(&tb, "Too many calls: this server takes {d} tool calls in ten seconds. Wait a moment and call again.", .{st.calls_per_10s}) catch "Too many calls.") catch "Too many calls." };
        } else if (st.attach_path.len != 0) {
            answer = relay(a, who, tool.name, args_obj);
        } else {
            partners.st.note_language = 0;
            if (is(name, "draw_texture")) {
                if (meta) |mo| {
                    if (mo.get(meta_note_language)) |v| {
                        if (v != .string) return sendError(a, id, -32602, "Invalid params: " ++ meta_note_language ++ " must be a language code.", null);
                        partners.st.note_language = note_locale.language(v.string) orelse
                            return sendError(a, id, -32602, "Invalid params: " ++ meta_note_language ++ " accepts en, pl, pt_BR, fr, de, es, ja, ko, zh_CN or zh_TW.", null);
                    }
                }
            }
            answer = partners.call(a, who, tool, args_obj);
        }
        const refused = answer.refused;
        var o: Out = .{ .a = a };
        o.raw(rt);
        if (refused) {
            o.raw("\"content\":[{\"type\":\"text\",\"text\":");
            o.str(answer.text);
            o.raw("}],\"isError\":true");
            if (answer.refusal_catalogue) |catalogue| {
                const data = std.json.Stringify.valueAlloc(a, Value{ .object = catalogue }, .{}) catch
                    return sendError(a, id, -32603, "Out of memory for the answer.", null);
                o.raw(",\"structuredContent\":{\"refusal_catalogue\":");
                o.raw(data);
                o.raw("}");
            }
        } else {
            if (answer.failed) {
                logLine("tools/call {s} -32603", .{tool.name});
                return sendError(a, id, -32603, "Out of memory for the answer.", null);
            }
            o.raw("\"content\":[{\"type\":\"text\",\"text\":");
            o.str(answer.text);
            o.raw("}");
            if (answer.image_base64) |b64| {
                o.raw(",{\"type\":\"image\",\"mimeType\":\"image/png\",\"data\":\"");
                o.raw(b64);
                o.raw("\"}");
            }
            o.raw("],\"structuredContent\":");
            o.raw(answer.text);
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

/// A call this server does not take: its two forms on standard error (from src/help.zig, in the person's language).
fn usage() u8 {
    _ = writeAll(2, help.mcpOverview(std.heap.c_allocator, false) catch "swz-mcp: (the usage could not be said)\n");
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
    var attach: ?[:0]const u8 = null;
    var limits: c.swz_limits_t = .{ .memory_mb = 256, .seconds = 30, .text_rule = 0, .apart = 1 };
    var ask_seconds: f64 = 120;
    var calls: u32 = 120;
    var i: usize = 1;
    while (i < argv.len) : (i += 1) {
        const arg = std.mem.sliceTo(argv[i], 0);
        const has_value = i + 1 < argv.len;
        const value: [:0]const u8 = if (has_value) std.mem.sliceTo(argv[i + 1], 0) else "";
        const eq = std.mem.eql;
        if (eq(u8, arg, "--help") or eq(u8, arg, "-h")) {
            // how it is used, on standard output: no protocol session runs
            _ = writeAll(1, help.mcpOverview(std.heap.c_allocator, true) catch return 1);
            return 0;
        }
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
        } else if (eq(u8, arg, "--attach")) {
            attach = value;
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
    _ = signal(13, 1); // SIGPIPE ignored: a front end that left is noticed by the failed write
    if (attach) |ap| {
        if (project != null or person_socket != null or settings != null) {
            logLine("--attach names the editor that holds the project; --project, --settings and --person-socket belong to a server that holds the project itself", .{});
            return usage();
        }
        st = .{ .project_path = "", .settings_path = "", .attach_path = ap, .ask_seconds = ask_seconds, .calls_per_10s = calls };
        logLine("attached to the person's editor at {s} (MCP {s} and {s}); the person's choice is the editor's to ask and keep", .{ ap, legacy_revision, modern_revision });
        if (!attachConnect()) logLine("no editor listens at {s} yet; each call says so until one does", .{ap});
        return serve();
    }
    const path = project orelse {
        logLine("no project: --project FILE.k names the werkkzeug3 project to open, or --attach SOCKET the editor that holds one", .{});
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
    st = .{ .project_path = path, .settings_path = settings_path, .ask_seconds = ask_seconds, .calls_per_10s = calls };
    partners.st = .{ .doc = doc, .project_name = std.fs.path.basename(path), .limits = limits, .how_to_choose = how_to_choose, .read_mode = readMode, .ask = askThePerson, .suggestion_waits = suggestionWaits, .format_notes = note_locale.format };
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
    return serve();
}

fn serve() u8 {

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
    if (st.attach_path.len == 0) c.swz_close(partners.st.doc) else attachDrop();
    return 0;
}
