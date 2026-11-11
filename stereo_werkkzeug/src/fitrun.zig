//! swz-fit: the fitter as one component with a narrow interface.
//!
//!   swz-fit [--fitter PROGRAM] [--full FULL.ppm] [--option NAME=VALUE]... PICTURE.ppm OUTDIR
//!
//! PICTURE.ppm is the picture the fitter reads whole: a square binary PPM (P6) whose side is a power of two.
//! FULL.ppm is the same picture at its full size, when that is larger: the fitter reads its close-up marks there.
//! The fitter is the edition's "procedures from pixels" program (fitter/, built by fitter/pixels/build.sh):
//! --fitter, else the environment's SWZ_FITTER, else the program swz-p2p beside this one.
//!
//! This program is the only place that knows how that fitter is started and what it writes. A front end (the
//! editor's window, the partners' server) reads only the lines below from standard output, so another fitter,
//! or the same one answering with several procedures for one picture, changes this file and nothing else.
//!
//!   note TEXT                               what the fitter says while it reads the picture, line by line
//!   step P K OPERATORS BYTES FILE LABEL     kept step K (from 0) of procedure P: the procedure so far, as a script
//!   procedure P X Y SIDE FILE               procedure P as found: it draws the window of the picture whose top left
//!                                           corner is X, Y and whose side is SIDE, in parts of the picture (0 0 1
//!                                           is the whole picture)
//!   done SECONDS                            the fit ended; exit status 0
//!   refused SENTENCE                        the fit could not be made; exit status 1
//!
//! The fitter runs as a child; ending this program (SIGTERM, SIGINT) ends the fitter with it.
//! Licence: BSD 2-clause, see LICENSE.txt.
const std = @import("std");

extern "c" fn fork() c_int;
extern "c" fn pipe(fds: *[2]c_int) c_int;
extern "c" fn dup2(a: c_int, b: c_int) c_int;
extern "c" fn close(fd: c_int) c_int;
extern "c" fn read(fd: c_int, buf: [*]u8, n: usize) isize;
extern "c" fn write(fd: c_int, buf: [*]const u8, n: usize) isize;
extern "c" fn execv(path: [*:0]const u8, argv: [*:null]const ?[*:0]const u8) c_int;
extern "c" fn setenv(name: [*:0]const u8, value: [*:0]const u8, overwrite: c_int) c_int;
extern "c" fn waitpid(pid: c_int, status: *c_int, options: c_int) c_int;
extern "c" fn kill(pid: c_int, sig: c_int) c_int;
extern "c" fn signal(sig: c_int, handler: *const fn (c_int) callconv(.c) void) ?*anyopaque;
extern "c" fn prctl(option: c_int, a: c_ulong, b: c_ulong, c: c_ulong, d: c_ulong) c_int;
extern "c" fn getenv(name: [*:0]const u8) ?[*:0]const u8;
extern "c" fn readlink(path: [*:0]const u8, buf: [*]u8, n: usize) isize;
extern "c" fn access(path: [*:0]const u8, mode: c_int) c_int;
extern "c" fn _exit(code: c_int) noreturn;
extern "c" fn setrlimit(resource: c_int, lim: *const extern struct { cur: u64, max: u64 }) c_int;
const timespec = extern struct { sec: i64, nsec: i64 };
extern "c" fn clock_gettime(clock: c_int, ts: *timespec) c_int;

const gpa = std.heap.c_allocator;
var child: c_int = 0;

fn now() f64 {
    var ts: timespec = .{ .sec = 0, .nsec = 0 };
    _ = clock_gettime(1, &ts);
    return @as(f64, @floatFromInt(ts.sec)) + @as(f64, @floatFromInt(ts.nsec)) / 1e9;
}

fn out(comptime fmt: []const u8, args: anytype) void {
    var buf: [2400]u8 = undefined;
    const s = std.fmt.bufPrint(&buf, fmt ++ "\n", args) catch return;
    var done: usize = 0;
    while (done < s.len) {
        const r = write(1, s.ptr + done, s.len - done);
        if (r <= 0) return;
        done += @intCast(r);
    }
}

fn refused(comptime fmt: []const u8, args: anytype) u8 {
    out("refused " ++ fmt, args);
    return 1;
}

fn onSignal(_: c_int) callconv(.c) void {
    if (child > 0) _ = kill(child, 9);
    _exit(130);
}

const Rung = struct { ops: u32, bytes: u32, label: []const u8 };

/// "rung K: LABEL: N operators, B bytes"
fn rungOf(line: []const u8) ?struct { k: u32, r: Rung } {
    if (!std.mem.startsWith(u8, line, "rung ")) return null;
    const colon = std.mem.indexOfScalar(u8, line, ':') orelse return null;
    const k = std.fmt.parseInt(u32, line[5..colon], 10) catch return null;
    const last = std.mem.lastIndexOf(u8, line, ": ") orelse return null;
    if (last <= colon) return null;
    var it = std.mem.tokenizeAny(u8, line[last + 2 ..], " ,");
    const n = std.fmt.parseInt(u32, it.next() orelse return null, 10) catch return null;
    _ = it.next();
    const b = std.fmt.parseInt(u32, it.next() orelse return null, 10) catch return null;
    return .{ .k = k, .r = .{ .ops = n, .bytes = b, .label = std.mem.trim(u8, line[colon + 1 .. last], " ") } };
}

pub fn main(init: std.process.Init.Minimal) u8 {
    const argv = init.args.vector;
    var fitter: ?[]const u8 = null;
    var full: ?[]const u8 = null;
    var options: [16][]const u8 = undefined;
    var nopt: usize = 0;
    var rest: [2][]const u8 = undefined;
    var nrest: usize = 0;
    var i: usize = 1;
    while (i < argv.len) : (i += 1) {
        const a = std.mem.sliceTo(argv[i], 0);
        if ((std.mem.eql(u8, a, "--fitter") or std.mem.eql(u8, a, "--full") or std.mem.eql(u8, a, "--option")) and i + 1 < argv.len) {
            i += 1;
            const v = std.mem.sliceTo(argv[i], 0);
            if (a[3] == 'i') fitter = v else if (a[3] == 'u') full = v else if (nopt < options.len) {
                options[nopt] = v;
                nopt += 1;
            } else return refused("more than {d} options", .{options.len});
        } else if (std.mem.startsWith(u8, a, "--") or nrest == 2) {
            return refused("swz-fit is started as: swz-fit [--fitter PROGRAM] [--full FULL.ppm] [--option NAME=VALUE]... PICTURE.ppm OUTDIR", .{});
        } else {
            rest[nrest] = a;
            nrest += 1;
        }
    }
    if (nrest != 2) return refused("swz-fit is started as: swz-fit [--fitter PROGRAM] [--full FULL.ppm] [--option NAME=VALUE]... PICTURE.ppm OUTDIR", .{});

    // the fitter: named, or beside this program
    var self_buf: [4096]u8 = undefined;
    var path_buf: [4200]u8 = undefined;
    var program: []const u8 = undefined;
    if (fitter) |f| {
        program = f;
    } else if (getenv("SWZ_FITTER")) |e| {
        program = std.mem.sliceTo(e, 0);
    } else {
        const n = readlink("/proc/self/exe", &self_buf, self_buf.len);
        if (n <= 0) return refused("the fitter was not named (--fitter, or SWZ_FITTER), and this program cannot find its own place to look beside it", .{});
        const self = self_buf[0..@intCast(n)];
        const dir = self[0 .. std.mem.lastIndexOfScalar(u8, self, '/') orelse 0];
        program = std.fmt.bufPrint(&path_buf, "{s}/swz-p2p", .{dir}) catch return refused("the path to the fitter is too long", .{});
    }
    const program_z = gpa.dupeZ(u8, program) catch return refused("out of memory", .{});
    if (access(program_z, 1) != 0)
        return refused("the fitter program {s} is not there or cannot be run. It is built by fitter/pixels/build.sh and installed as swz-p2p beside swz-fit; SWZ_FITTER names another place.", .{program});

    // its command: mfit WHOLE.ppm OUT-PREFIX [full=FULL.ppm] [name=value ...]
    var args: [24]?[*:0]const u8 = [_]?[*:0]const u8{null} ** 24;
    var na: usize = 0;
    const prefix = std.fmt.allocPrint(gpa, "{s}/fit", .{rest[1]}) catch return refused("out of memory", .{});
    args[na] = program_z;
    na += 1;
    args[na] = "mfit";
    na += 1;
    args[na] = gpa.dupeZ(u8, rest[0]) catch return refused("out of memory", .{});
    na += 1;
    args[na] = gpa.dupeZ(u8, prefix) catch return refused("out of memory", .{});
    na += 1;
    if (full) |f| {
        args[na] = (std.fmt.allocPrintSentinel(gpa, "full={s}", .{f}, 0) catch return refused("out of memory", .{})).ptr;
        na += 1;
    }
    for (options[0..nopt]) |o| {
        args[na] = gpa.dupeZ(u8, o) catch return refused("out of memory", .{});
        na += 1;
    }
    // the fitter's environment is this program's, without a font map or a glyph index (a fit without seeds needs
    // neither, and the fitter looks for them when they are named)
    _ = setenv("WZ_FONTMAP", "", 1);
    _ = setenv("WZ_FONTINDEX", "", 1);
    _ = setenv("WZ_GLYPHINDEX", "", 1);

    var fds: [2]c_int = undefined;
    if (pipe(&fds) != 0) return refused("the fitter could not be started (no pipe)", .{});
    _ = signal(15, onSignal);
    _ = signal(2, onSignal);
    const t0 = now();
    child = fork();
    if (child < 0) return refused("the fitter could not be started (fork failed)", .{});
    if (child == 0) {
        _ = prctl(1, 9, 0, 0, 0); // PR_SET_PDEATHSIG, SIGKILL: the fitter never outlives this program
        _ = setrlimit(4, &.{ .cur = 0, .max = 0 }); // no core file
        _ = close(fds[0]);
        _ = dup2(fds[1], 1);
        _ = dup2(fds[1], 2);
        _ = close(fds[1]);
        _ = execv(program_z, @ptrCast(&args));
        _exit(127);
    }
    _ = close(fds[1]);

    var rungs: [64]?Rung = [_]?Rung{null} ** 64;
    var last_line: [400]u8 = undefined;
    var last_len: usize = 0;
    var line: std.ArrayList(u8) = .empty;
    var chunk: [4096]u8 = undefined;
    while (true) {
        const r = read(fds[0], &chunk, chunk.len);
        if (r <= 0) break;
        for (chunk[0..@intCast(r)]) |ch| {
            if (ch != '\n') {
                line.append(gpa, ch) catch {};
                continue;
            }
            const text = std.mem.trimEnd(u8, line.items, " \r");
            if (text.len != 0) {
                out("note {s}", .{text});
                last_len = @min(text.len, last_line.len);
                @memcpy(last_line[0..last_len], text[0..last_len]);
                if (rungOf(text)) |x| {
                    if (x.k < rungs.len) rungs[x.k] = .{ .ops = x.r.ops, .bytes = x.r.bytes, .label = gpa.dupe(u8, x.r.label) catch "" };
                }
            }
            line.clearRetainingCapacity();
        }
    }
    var status: c_int = 0;
    _ = waitpid(child, &status, 0);
    child = 0;
    const sig = status & 0x7f;
    const code = (status >> 8) & 0xff;
    if (sig != 0) return refused("the fitter ended on its own fault (signal {d}); nothing was placed", .{sig});
    if (code == 127) return refused("the fitter program {s} could not be started", .{program});
    if (code != 0) return refused("the fitter could not fit this picture: {s}", .{last_line[0..last_len]});

    var last: ?usize = null;
    for (rungs, 0..) |r, k| {
        const rung = r orelse break;
        const file = std.fmt.allocPrintSentinel(gpa, "{s}.r{d:0>2}.script", .{ prefix, k }, 0) catch return refused("out of memory", .{});
        if (access(file, 4) != 0) return refused("the fitter named its step {d} and did not write {s}", .{ k, file });
        out("step 0 {d} {d} {d} {s} {s}", .{ k, rung.ops, rung.bytes, file, rung.label });
        last = k;
    }
    const k = last orelse return refused("the fitter ended without a procedure", .{});
    out("procedure 0 0 0 1 {s}.r{d:0>2}.script", .{ prefix, k });
    out("done {d:.1}", .{now() - t0});
    return 0;
}
