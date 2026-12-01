//! swz-fit: the fitter as one component with a narrow interface.
//!
//!   swz-fit [--fitter PROGRAM] [--full FULL.ppm] [--procedures COUNT] [--layers COUNT,COUNT...]
//!           [--seam cut|mix|keep|smooth] [--band PARTS] [--overlap PARTS] [--tile-tone own|join] [--join-tone tiles|photograph] [--mask alpha|height|dark|light] [--amount A] [--lo L] [--hi H]
//!           [--jobs N] [--glyphs none|fitter] [--font-index FILE] [--glyph-index FILE] [--kind none|bark|brick] [--option NAME=VALUE]...
//!           PICTURE.ppm OUTDIR
//!
//! PICTURE.ppm is the picture the fitter reads whole: a square binary PPM (P6) whose side is a power of two.
//! FULL.ppm is the same picture at its full size, when that is larger: the fitter reads its close-up marks there.
//!
//! COUNT is how many procedures the picture gets: 1 (one procedure for the whole picture, the default), 4 (one for
//! each quarter, laid together by a Quad), 4x2 and 2x4 (eight: four across and two down, or two across and four
//! down), 16 or 4x4, and 32, 8x4 or 4x8 (eight across and four down, or four across and eight down; row 1022,
//! continuation 4), laid together by a Grid. A tile that is not square is fitted with its own mirror image
//! beside or below it, as the fitter's own recipe does (fitter/pixels/m2e_tiles.py's rule), so the procedure sees
//! only the tile's pixels. --seam and --band are the Quad's and the Grid's (smooth and 0.03 when not given).
//! --overlap (row 508, milestone 4; 0.125 when not given): each tile is fitted together with a margin of its
//! neighbours' own pixels on every side (that part of a tile's longer side; the picture repeats at its edges), so
//! the procedures that the band mixes where two tiles meet were both fitted to the band's pixels (Daniel: a tile's
//! procedure from its own pixels "and its neighbours for the seams"); the Quad or Grid (version 2) draws each tile's
//! procedure with the tile at its inner part. --overlap 0 fits each tile on its own pixels alone, as before.
//! --layers lays whole results over each other, the bottom one first, by a Stack: each is a COUNT, and 1@K takes
//! kept step K of the one-procedure fit (--layers 1,4 lays the four procedures over the one). --mask, --amount,
//! --lo and --hi say how every upper layer is laid (alpha, 0.5, 0.4 and 0.6 when not given).
//! --option hands NAME=VALUE to the fitter itself (bands=7, jointwarp=keep, on=bevel,shadow ...).
//! The tone between tiles (row 1022, continuation 4), two choices of the person that can be taken alone or together:
//! --tile-tone join: each tile's procedure leaves the tone at the tile's size and above to the join (its
//! noise's first octave has 4 cells or more, and the fitter does not read the two coarsest bands), and the join lays
//! that tone as one field across the borders (the smooth seam's field through the tiles' means); own, the default, is
//! the fit as it was (the join's tone evens plaster and rusted metal, and turns bark's long furrows into even pits).
//! --join-tone photograph (the default): the join lays the photograph's own tile means (the mean of each tile's
//! own pixels of the picture): each tile's colour is moved by its photograph mean less the mean its procedure draws,
//! and the smooth seam's field passes through the photograph's means (a Quad or Grid of version 3); tiles lays the
//! means the procedures draw, as before. Both defaults were chosen by eye from the tone sheets; --join-tone tiles is
//! the fit as it was. One procedure for the whole picture has no tiles: either option given there
//! is refused.
//! --kind (row 1022) says what the picture shows, so its procedure's height is that kind's relief: bark (fissures
//! sunk as deep as they are dark, knots popped, ordinary bark at the surface) or brick (the brick popped, its edge
//! rounded over into the mortar, the mortar a u whose bottom alone is sunk). none, the default, is the fit as it was.
//! The person says it; the fitter never guesses it from the pixels. In tiles and in layers every procedure draws its
//! kind's relief from its own pixels by the same readings, and the join mixes the heights across a seam as it mixes
//! the colour. A brick wall's tiles keep the whole picture's layout of bricks (the whole picture is fitted first, and
//! each tile takes its layout, struct=WHOLE), so its joints and its relief run on across the tiles; that takes square
//! tiles (4 or 16) and no margin (--overlap 0, the default for a brick wall in tiles; another margin is refused).
//! --glyphs says whether the fitter may place glyph seeds by itself. none (the default): no glyph is looked for,
//! the fit is what it was before this option existed. fitter: for the picture, or for each of its tiles, the fitter
//! also lays the tile's ink over the glyphs of the fonts in the font index (--font-index, the file `wz fontindex`
//! writes) and, where a glyph lies over it, makes a second procedure for that tile with the glyph as its seed;
//! the tile keeps whichever of its two procedures draws closer to its own pixels. So a glyph seed is one more kind
//! of procedure inside the same count, never a pass of its own. The glyphs' shapes are kept in the glyph index
//! (--glyph-index); it is made from the font index when it is not there or older than it, which takes a while once.
//! With no font in the index the fit is refused: nothing is fitted without the seeds that were asked for.
//! The answer is always one procedure for the whole picture; a Quad, a Grid or a Stack is its last operator.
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
//!   glyphs index FACES                      glyph seeds were asked for and the glyphs' shapes of FACES fonts are
//!                                           being read into the glyph index first (once; it takes minutes)
//!   glyphs placed N OF                      at the end of a fit with glyph seeds: N of the picture's OF procedures
//!                                           carry glyph seeds the fitter placed
//!   relief BLACK SURFACE WHITE              with --kind: the relief's three levels (brightness 0 to 255): the
//!                                           deepest point, the surface (no parallax) and the highest point; in
//!                                           tiles or layers, when every procedure joined drew its relief
//!   done SECONDS                            the fit ended; exit status 0
//!   refused-record NUMBER[\tVALUE...]       the catalogue number and values of a refusal
//!   refused SENTENCE                        the fit could not be made; exit status 1
//!
//! Front ends requesting `SWZ_FIT_RECORDS` also get `note-record NUMBER[\tVALUE...]` and
//! `step-label K NUMBER[\tVALUE...]`. Within a record, a value beginning with 0x1C names a catalogue word.
//! Its arguments, if any, use 0x1B in place of tabs so they stay within that value.
//! A record may carry its context after 0x1E and the record for its last value after 0x1D.
//!
//! The fitter runs as a child; ending this program (SIGTERM, SIGINT) ends the fitter with it.
//! Licence: BSD 2-clause, see LICENSE.txt.
const std = @import("std");
const msg = @import("msg.zig");
const fit_messages = @import("fit_messages.zig");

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
extern "c" fn rename(from: [*:0]const u8, to: [*:0]const u8) c_int;
extern "c" fn unlink(path: [*:0]const u8) c_int;

const timespec = extern struct { sec: i64, nsec: i64 };
extern "c" fn clock_gettime(clock: c_int, ts: *timespec) c_int;
const pollfd = extern struct { fd: c_int, events: c_short, revents: c_short };
extern "c" fn poll(fds: [*]pollfd, n: c_ulong, timeout_ms: c_int) c_int;
const FILE = opaque {};
extern "c" fn fopen(path: [*:0]const u8, mode: [*:0]const u8) ?*FILE;
extern "c" fn fclose(f: *FILE) c_int;
extern "c" fn fread(p: [*]u8, size: usize, n: usize, f: *FILE) usize;
extern "c" fn fwrite(p: [*]const u8, size: usize, n: usize, f: *FILE) usize;

const gpa = std.heap.c_allocator;
var children: [max_jobs]c_int = [_]c_int{0} ** max_jobs;
const max_jobs = 16;

fn now() f64 {
    var ts: timespec = .{ .sec = 0, .nsec = 0 };
    _ = clock_gettime(1, &ts);
    return @as(f64, @floatFromInt(ts.sec)) + @as(f64, @floatFromInt(ts.nsec)) / 1e9;
}

fn out(comptime fmt: []const u8, args: anytype) void {
    var buf: [2400]u8 = undefined;
    const s = std.fmt.bufPrint(&buf, fmt ++ "\n", args) catch return;
    outBytes(s);
}

fn outBytes(s: []const u8) void {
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

fn sendRecord(comptime kind: []const u8, comptime fmt: []const u8, args: anytype) void {
    const record = msg.recordText(gpa, fmt, args) catch {
        out(kind ++ " {d}", .{msg.number(fit_messages.memory)});
        return;
    };
    defer gpa.free(record);
    outBytes(kind ++ " ");
    outBytes(record);
    outBytes("\n");
}

fn refusedWithRecord(comptime fmt: []const u8, args: anytype) u8 {
    sendRecord("refused-record", fmt, args);
    return refused(fmt, args);
}

fn noteWithRecord(comptime fmt: []const u8, args: anytype) void {
    if (getenv("SWZ_FIT_RECORDS") != null) {
        sendRecord("note-record", fmt, args);
    } else {
        out("note " ++ fmt, args);
    }
}

const Sentence = struct {
    english: []const u8,
    record: []const u8,

    fn make(comptime fmt: []const u8, args: anytype) Sentence {
        const memory = comptime std.fmt.comptimePrint("{d}", .{msg.number(fit_messages.memory)});
        return .{
            .english = std.fmt.allocPrint(gpa, fmt, args) catch fit_messages.memory,
            .record = msg.recordText(gpa, fmt, args) catch memory,
        };
    }

    fn withContext(f: Sentence, english: []const u8, record: []const u8) Sentence {
        if (english.len == 0) return f;
        return .{
            .english = std.fmt.allocPrint(gpa, "{s}: {s}", .{ english, f.english }) catch f.english,
            .record = if (record.len != 0) std.mem.concat(gpa, u8, &.{ f.record, "\x1e", record }) catch f.record else f.record,
        };
    }

    fn withDetail(f: Sentence, detail: []const u8) Sentence {
        if (detail.len == 0) return f;
        const boundary = std.mem.indexOfScalar(u8, f.record, 0x1e) orelse f.record.len;
        const last = std.mem.lastIndexOfScalar(u8, f.record[0..boundary], '\t') orelse return f;
        return .{
            .english = f.english,
            .record = std.mem.concat(gpa, u8, &.{ f.record[0 .. last + 1], f.record[boundary..], "\x1d", detail }) catch f.record,
        };
    }

    fn emitNote(sentence: Sentence) void {
        if (getenv("SWZ_FIT_RECORDS") != null) {
            out("note-record {s}", .{sentence.record});
        } else {
            out("note {s}", .{sentence.english});
        }
    }

    fn emitRefusal(f: Sentence) u8 {
        outBytes("refused-record ");
        outBytes(f.record);
        outBytes("\n");
        return refused("{s}", .{f.english});
    }
};

fn onSignal(_: c_int) callconv(.c) void {
    for (children) |ch| {
        if (ch > 0) _ = kill(ch, 9);
    }
    _exit(130);
}

const Rung = struct { ops: u32, bytes: u32, label: []const u8 };

fn labelNumber(label: []const u8) ?u32 {
    for (fit_messages.step_labels) |known| {
        if (std.mem.eql(u8, known, label)) return msg.numberOf(known);
    }
    return null;
}

fn emitRung(k: u32, rung: Rung, tag: []const u8, tag_record: []const u8) bool {
    if (getenv("SWZ_FIT_RECORDS") == null) return false;
    _ = labelNumber(rung.label) orelse return false;
    const note = Sentence.make(fit_messages.rung_readout, .{ k, rung.ops, rung.bytes, msg.Word{ .english = rung.label } })
        .withContext(tag, tag_record);
    out("note-record {s}", .{note.record});
    return true;
}

fn emitStep(k: usize, ops: u32, bytes: u32, file: []const u8, label: Sentence) void {
    if (getenv("SWZ_FIT_RECORDS") != null and label.record.len != 0) {
        out("step-label {d} {s}", .{ k, label.record });
    }
    out("step 0 {d} {d} {d} {s} {s}", .{ k, ops, bytes, file, label.english });
}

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

const usage = "swz-fit [--fitter PROGRAM] [--full FULL.ppm] [--procedures 1|4|4x2|2x4|16|8x4|4x8|32] [--layers COUNT,COUNT...] [--seam cut|mix|keep|smooth] [--band PARTS] [--overlap PARTS] [--tile-tone own|join] [--join-tone tiles|photograph] [--mask alpha|height|dark|light] [--amount A] [--lo L] [--hi H] [--jobs N] [--glyphs none|fitter] [--font-index FILE] [--glyph-index FILE] [--kind none|bark|brick] [--option NAME=VALUE]... PICTURE.ppm OUTDIR";

/// How many procedures a result holds: cols by rows tiles, and for one procedure the kept step taken (null: the last).
const Count = struct {
    cols: u8 = 1,
    rows: u8 = 1,
    rung: ?u32 = null,

    fn parse(t: []const u8) ?Count {
        if (std.mem.eql(u8, t, "1")) return .{};
        if (std.mem.startsWith(u8, t, "1@")) return .{ .rung = std.fmt.parseInt(u32, t[2..], 10) catch return null };
        if (std.mem.eql(u8, t, "4") or std.mem.eql(u8, t, "2x2")) return .{ .cols = 2, .rows = 2 };
        if (std.mem.eql(u8, t, "8") or std.mem.eql(u8, t, "4x2")) return .{ .cols = 4, .rows = 2 };
        if (std.mem.eql(u8, t, "2x4")) return .{ .cols = 2, .rows = 4 };
        if (std.mem.eql(u8, t, "16") or std.mem.eql(u8, t, "4x4")) return .{ .cols = 4, .rows = 4 };
        // row 1022, continuation 4: the next doubling, 32 tiles, as 8 is (eight across and four down by default)
        if (std.mem.eql(u8, t, "32") or std.mem.eql(u8, t, "8x4")) return .{ .cols = 8, .rows = 4 };
        if (std.mem.eql(u8, t, "4x8")) return .{ .cols = 4, .rows = 8 };
        return null;
    }
    fn one(c: Count) bool {
        return c.cols == 1 and c.rows == 1;
    }
    fn same(a: Count, b: Count) bool {
        return a.cols == b.cols and a.rows == b.rows and a.rung == b.rung;
    }
};

const Ppm = struct { w: usize, h: usize, px: []u8 };

fn readPpm(path: []const u8) ?Ppm {
    const pz = gpa.dupeZ(u8, path) catch return null;
    const f = fopen(pz, "rb") orelse return null;
    defer _ = fclose(f);
    var hdr: [64]u8 = undefined;
    var n: usize = 0;
    var fields: [3]usize = .{ 0, 0, 0 };
    var nf: usize = 0;
    var tok: usize = 0;
    var in_tok = false;
    var magic = false;
    // "P6" then width, height and the highest value, each ended by one white-space character
    while (nf < 3 and n < hdr.len) {
        if (fread(hdr[n..].ptr, 1, 1, f) != 1) return null;
        const ch = hdr[n];
        n += 1;
        if (!magic) {
            if (n == 2) {
                if (hdr[0] != 'P' or hdr[1] != '6') return null;
                magic = true;
            }
            continue;
        }
        if (ch >= '0' and ch <= '9') {
            tok = tok * 10 + (ch - '0');
            in_tok = true;
        } else if (in_tok) {
            fields[nf] = tok;
            nf += 1;
            tok = 0;
            in_tok = false;
        }
    }
    if (nf != 3 or fields[2] != 255 or fields[0] == 0 or fields[1] == 0 or fields[0] > 16384 or fields[1] > 16384) return null;
    const px = gpa.alloc(u8, fields[0] * fields[1] * 3) catch return null;
    if (fread(px.ptr, 1, px.len, f) != px.len) return null;
    return .{ .w = fields[0], .h = fields[1], .px = px };
}

fn writePpm(path: []const u8, w: usize, h: usize, px: []const u8) bool {
    const pz = gpa.dupeZ(u8, path) catch return false;
    const f = fopen(pz, "wb") orelse return false;
    var hdr: [48]u8 = undefined;
    const hs = std.fmt.bufPrint(&hdr, "P6\n{d} {d}\n255\n", .{ w, h }) catch return false;
    const ok = fwrite(hs.ptr, 1, hs.len, f) == hs.len and fwrite(px.ptr, 1, px.len, f) == px.len;
    return fclose(f) == 0 and ok;
}

/// One tile of the picture as the square the fitter reads: the tile, with its mirror image beside it (a tall
/// tile) or below it (a wide one) until the square of its longer side is full.
/// Row 508 milestone 4: the tile and a margin of m pixels of its neighbours' own pixels on every side (the picture
/// repeating at its edges), then, like tileSquare, its mirror image beside or below it until the square of its longer
/// side is full. With m = 0 this is tileSquare's square, pixel for pixel.
fn tileSquareWithMargin(src: Ppm, cols: usize, rows: usize, col: usize, row: usize, m: usize) ?Ppm {
    const tw = src.w / cols + 2 * m;
    const th = src.h / rows + 2 * m;
    const x0 = col * (src.w / cols) + src.w - m;
    const y0 = row * (src.h / rows) + src.h - m;
    const side = @max(tw, th);
    const px = gpa.alloc(u8, side * side * 3) catch return null;
    for (0..side) |y| {
        const ky = y / th;
        const ty = if (ky % 2 == 1) th - 1 - (y % th) else y % th;
        for (0..side) |x| {
            const kx = x / tw;
            const tx = if (kx % 2 == 1) tw - 1 - (x % tw) else x % tw;
            const from = (((y0 + ty) % src.h) * src.w + (x0 + tx) % src.w) * 3;
            @memcpy(px[(y * side + x) * 3 ..][0..3], src.px[from..][0..3]);
        }
    }
    return .{ .w = side, .h = side, .px = px };
}

/// The picture at a smaller side: each new pixel the mean of its box of old ones.
fn boxReduce(src: Ppm, side: usize) ?Ppm {
    const k = src.w / side;
    const px = gpa.alloc(u8, side * side * 3) catch return null;
    for (0..side) |y| {
        for (0..side) |x| {
            var sum = [3]u32{ 0, 0, 0 };
            for (0..k) |j| {
                for (0..k) |i| {
                    const from = ((y * k + j) * src.w + x * k + i) * 3;
                    inline for (0..3) |c| sum[c] += src.px[from + c];
                }
            }
            inline for (0..3) |c| px[(y * side + x) * 3 + c] = @intCast((sum[c] + (k * k) / 2) / (k * k));
        }
    }
    return .{ .w = side, .h = side, .px = px };
}

/// The picture at a larger side (a small tile with its margin, row 508 milestone 4): each new pixel the bilinear mean
/// of the four old pixels about its centre, the edges held.
fn bilinearUp(src: Ppm, side: usize) ?Ppm {
    const px = gpa.alloc(u8, side * side * 3) catch return null;
    const s: f32 = @as(f32, @floatFromInt(src.w)) / @as(f32, @floatFromInt(side));
    for (0..side) |y| {
        const fy: f32 = @max(0.0, (@as(f32, @floatFromInt(y)) + 0.5) * s - 0.5);
        const y0: usize = @min(src.h - 1, @as(usize, @intFromFloat(@floor(fy))));
        const y1: usize = @min(src.h - 1, y0 + 1);
        const ty: f32 = fy - @as(f32, @floatFromInt(y0));
        for (0..side) |x| {
            const fx: f32 = @max(0.0, (@as(f32, @floatFromInt(x)) + 0.5) * s - 0.5);
            const x0: usize = @min(src.w - 1, @as(usize, @intFromFloat(@floor(fx))));
            const x1: usize = @min(src.w - 1, x0 + 1);
            const tx: f32 = fx - @as(f32, @floatFromInt(x0));
            inline for (0..3) |c| {
                const a: f32 = @floatFromInt(src.px[(y0 * src.w + x0) * 3 + c]);
                const b: f32 = @floatFromInt(src.px[(y0 * src.w + x1) * 3 + c]);
                const d: f32 = @floatFromInt(src.px[(y1 * src.w + x0) * 3 + c]);
                const e: f32 = @floatFromInt(src.px[(y1 * src.w + x1) * 3 + c]);
                const v = (a * (1 - tx) + b * tx) * (1 - ty) + (d * (1 - tx) + e * tx) * ty;
                px[(y * side + x) * 3 + c] = @intFromFloat(@min(255.0, @max(0.0, @round(v))));
            }
        }
    }
    return .{ .w = side, .h = side, .px = px };
}

/// The picture at a smaller side when the old side is no whole multiple of it (a tile with its margin): each new
/// pixel the mean of the old pixels its square covers, a pixel cut by the square's edge counted by the share it lies
/// inside.
fn areaReduce(src: Ppm, side: usize) ?Ppm {
    if (src.w % side == 0) return boxReduce(src, side);
    const r: f64 = @as(f64, @floatFromInt(src.w)) / @as(f64, @floatFromInt(side));
    // across first: side by src.h values per channel
    const mid = gpa.alloc(f64, side * src.h * 3) catch return null;
    defer gpa.free(mid);
    for (0..src.h) |y| {
        for (0..side) |x| {
            const a = @as(f64, @floatFromInt(x)) * r;
            const b = a + r;
            var sum = [3]f64{ 0, 0, 0 };
            var i: usize = @intFromFloat(@floor(a));
            while (@as(f64, @floatFromInt(i)) < b and i < src.w) : (i += 1) {
                const lo = @max(a, @as(f64, @floatFromInt(i)));
                const hi = @min(b, @as(f64, @floatFromInt(i + 1)));
                const wgt = hi - lo;
                if (wgt <= 0) continue;
                inline for (0..3) |c| sum[c] += wgt * @as(f64, @floatFromInt(src.px[(y * src.w + i) * 3 + c]));
            }
            inline for (0..3) |c| mid[(y * side + x) * 3 + c] = sum[c] / r;
        }
    }
    const px = gpa.alloc(u8, side * side * 3) catch return null;
    for (0..side) |y| {
        const a = @as(f64, @floatFromInt(y)) * r;
        const b = a + r;
        for (0..side) |x| {
            var sum = [3]f64{ 0, 0, 0 };
            var j: usize = @intFromFloat(@floor(a));
            while (@as(f64, @floatFromInt(j)) < b and j < src.h) : (j += 1) {
                const lo = @max(a, @as(f64, @floatFromInt(j)));
                const hi = @min(b, @as(f64, @floatFromInt(j + 1)));
                const wgt = hi - lo;
                if (wgt <= 0) continue;
                inline for (0..3) |c| sum[c] += wgt * mid[(j * side + x) * 3 + c];
            }
            inline for (0..3) |c| px[(y * side + x) * 3 + c] = @intFromFloat(@min(255.0, @floor(sum[c] / r + 0.5)));
        }
    }
    return .{ .w = side, .h = side, .px = px };
}

fn powerOfTwo(n: usize) bool {
    return n != 0 and (n & (n - 1)) == 0;
}

/// One run of the fitter program: its command, its output read line by line.
const Job = struct {
    // a Grid of 32 tiles is joined by one command of 42 words (row 1022, continuation 4)
    args: [48]?[*:0]const u8 = [_]?[*:0]const u8{null} ** 48,
    na: usize = 0,
    tag: []const u8 = "", // put in front of its notes
    quiet: bool = false, // its lines are not handed on as notes
    next_line_has_record: bool = false,
    tag_record: []const u8 = "",
    refusal_record: []const u8 = "",
    pid: c_int = 0,
    fd: c_int = -1,
    line: std.ArrayList(u8) = .empty,
    last_line: [400]u8 = undefined,
    last_len: usize = 0,
    rungs: [64]?Rung = [_]?Rung{null} ** 64,
    status: c_int = 0,
    ended: bool = false,
    slot: usize = 0,
    /// this run reads the glyph index (a fit that looks for glyph seeds, or the making of the index)
    glyphs: bool = false,

    fn add(j: *Job, text: []const u8) bool {
        if (j.na + 1 >= j.args.len) return false;
        j.args[j.na] = gpa.dupeZ(u8, text) catch return false;
        j.na += 1;
        return true;
    }

    fn setTag(j: *Job, comptime fmt: []const u8, args: anytype) void {
        const tag = Sentence.make(fmt, args);
        j.tag = tag.english;
        j.tag_record = tag.record;
    }

    fn start(j: *Job, slot: usize) bool {
        var fds: [2]c_int = undefined;
        if (pipe(&fds) != 0) return false;
        const pid = fork();
        if (pid < 0) return false;
        if (pid == 0) {
            _ = prctl(1, 9, 0, 0, 0); // PR_SET_PDEATHSIG, SIGKILL: the fitter never outlives this program
            _ = setrlimit(4, &.{ .cur = 0, .max = 0 }); // no core file
            _ = close(fds[0]);
            _ = dup2(fds[1], 1);
            _ = dup2(fds[1], 2);
            _ = close(fds[1]);
            if (getenv("SWZ_FIT_RECORDS") != null) _ = setenv("SWZ_RECORDED_FITTER_NOTES", "1", 1);
            if (j.glyphs) {
                _ = setenv("WZ_FONTINDEX", font_index_z, 1);
                _ = setenv("WZ_GLYPHINDEX", glyph_index_z, 1);
            }
            _ = execv(j.args[0].?, @ptrCast(&j.args));
            _exit(127);
        }
        _ = close(fds[1]);
        j.pid = pid;
        j.fd = fds[0];
        j.slot = slot;
        children[slot] = pid;
        return true;
    }

    /// Reads what the program wrote; false when it has closed its output.
    fn pump(j: *Job) bool {
        var chunk: [4096]u8 = undefined;
        const r = read(j.fd, &chunk, chunk.len);
        if (r <= 0) return false;
        for (chunk[0..@intCast(r)]) |ch| {
            if (ch != '\n') {
                j.line.append(gpa, ch) catch {};
                continue;
            }
            const text = std.mem.trimEnd(u8, j.line.items, " \r");
            if (text.len != 0) {
                if (std.mem.startsWith(u8, text, "p2p-note-record ") or std.mem.startsWith(u8, text, "p2p-refused-record ")) {
                    const is_note = text[4] == 'n';
                    const payload = if (is_note) text[16..] else text[19..];
                    if (!j.quiet and is_note) {
                        outBytes("note-record ");
                        outBytes(payload);
                        if (j.tag_record.len != 0) {
                            outBytes("\x1e");
                            outBytes(j.tag_record);
                        }
                        outBytes("\n");
                    }
                    if (!is_note) j.refusal_record = gpa.dupe(u8, payload) catch "";
                    j.next_line_has_record = true;
                    j.line.clearRetainingCapacity();
                    continue;
                }
                const rung = rungOf(text);
                const recorded = !j.quiet and !j.next_line_has_record and (if (rung) |x| emitRung(x.k, x.r, j.tag, j.tag_record) else false);
                if (!j.quiet and !j.next_line_has_record and !recorded) {
                    if (j.tag.len != 0) out("note {s}: {s}", .{ j.tag, text }) else out("note {s}", .{text});
                }
                j.next_line_has_record = false;
                j.last_len = @min(text.len, j.last_line.len);
                @memcpy(j.last_line[0..j.last_len], text[0..j.last_len]);
                if (rung) |x| {
                    if (x.k < j.rungs.len) j.rungs[x.k] = .{ .ops = x.r.ops, .bytes = x.r.bytes, .label = gpa.dupe(u8, x.r.label) catch "" };
                }
            }
            j.line.clearRetainingCapacity();
        }
        return true;
    }

    fn finish(j: *Job) void {
        _ = close(j.fd);
        _ = waitpid(j.pid, &j.status, 0);
        children[j.slot] = 0;
        j.ended = true;
    }

    /// null when it ended well; else its numbered refusal with the fitter's detail when available.
    fn fault(j: *const Job, program: []const u8) ?Sentence {
        const sig = j.status & 0x7f;
        const code = (j.status >> 8) & 0xff;
        if (sig != 0) return Sentence.make(fit_messages.child_signal, .{sig}).withContext(j.tag, j.tag_record);
        if (code == 127) return Sentence.make(fit_messages.child_exec, .{program});
        if (code != 0) {
            const detail = j.last_line[0..j.last_len];
            return Sentence.make(fit_messages.child_failed, .{detail}).withContext(j.tag, j.tag_record).withDetail(j.refusal_record);
        }
        return null;
    }
};

/// Runs the jobs, at most `par` at a time. The first fault's sentence, or null.
fn runAll(jobs: []Job, par: usize, program: []const u8) ?Sentence {
    var next: usize = 0;
    var running: [max_jobs]?*Job = [_]?*Job{null} ** max_jobs;
    var live: usize = 0;
    var bad: ?Sentence = null;
    while (true) {
        while (bad == null and next < jobs.len and live < par) {
            var slot: usize = 0;
            while (running[slot] != null) slot += 1;
            if (!jobs[next].start(slot)) return Sentence.make(fit_messages.child_pipe, .{});
            running[slot] = &jobs[next];
            next += 1;
            live += 1;
        }
        if (live == 0) break;
        var fds: [max_jobs]pollfd = undefined;
        var who: [max_jobs]usize = undefined;
        var nf: usize = 0;
        for (running, 0..) |r, slot| {
            if (r) |j| {
                fds[nf] = .{ .fd = j.fd, .events = 1, .revents = 0 };
                who[nf] = slot;
                nf += 1;
            }
        }
        if (poll(&fds, nf, -1) < 0) continue;
        for (fds[0..nf], 0..) |p, i| {
            if (p.revents == 0) continue;
            const j = running[who[i]].?;
            if (j.pump()) continue;
            j.finish();
            running[who[i]] = null;
            live -= 1;
            if (bad == null) {
                if (j.fault(program)) |sentence| {
                    bad = sentence;
                    // the others are of no use now
                    for (running) |r| {
                        if (r) |o| _ = kill(o.pid, 9);
                    }
                }
            }
        }
    }
    return bad;
}

/// The two indexes a fit with glyph seeds reads; only a run marked `glyphs` gets them in its environment.
var font_index_z: [*:0]const u8 = "";
var glyph_index_z: [*:0]const u8 = "";

const Setup = struct {
    program: []const u8,
    program_z: [*:0]const u8,
    picture: []const u8,
    full: ?[]const u8,
    dir: []const u8,
    options: []const []const u8,
    seam: []const u8 = "smooth",
    band: []const u8 = "0.03",
    /// the margin of the neighbours' pixels each tile is fitted with, in parts of a tile's longer side
    overlap: f32 = 0.125,
    par: usize = 4,
    /// the fitter may place glyph seeds by itself
    glyphs: bool = false,
    /// --kind brick in tiles: the whole picture's procedure, whose layout of bricks every tile keeps (struct=)
    struct_whole: ?[]const u8 = null,
    /// --tile-tone join (row 1022, continuation 4): each tile's procedure leaves the tone at the tile's size and above
    /// to the join (the fitter's tiletone=join), which lays it as one field across the borders
    tile_tone_join: bool = tile_tone_join_default,
    /// --join-tone photograph (row 1022, continuation 4): the join lays the photograph's own tile means, each tile's
    /// colour moved by its photograph mean less the mean its procedure draws (a Quad or Grid of version 3)
    join_tone_photo: bool = join_tone_photo_default,
};

/// A tile's own part of the square the fitter reads, in shares of its side: from its top left corner (a tile laid
/// beside its mirror image) or from x0, y0 (a tile in the middle of its neighbours' margin, row 508 milestone 4).
/// The fitter's glyph seeds are looked for only there, and the procedures with and without them compared there.
const Part = struct {
    rx: f32 = 1,
    ry: f32 = 1,
    x0: f32 = 0,
    y0: f32 = 0,
    fn option(p: Part) ?[]const u8 {
        if (p.x0 == 0 and p.y0 == 0) return std.fmt.allocPrint(gpa, "region={d:.6},{d:.6}", .{ p.rx, p.ry }) catch null;
        return std.fmt.allocPrint(gpa, "region={d:.6},{d:.6},{d:.6},{d:.6}", .{ p.rx, p.ry, p.x0, p.y0 }) catch null;
    }
};

/// How far a procedure's drawing lies from a picture's own part (the fitter's `err`): the mean difference of a
/// colour value, 0 to 255. null when the fitter could not say.
fn errorOf(su: *const Setup, script: []const u8, picture: []const u8, part: Part) ?f32 {
    var j: Job = .{};
    const ok = j.add(su.program) and j.add("err") and j.add(script) and j.add(picture) and j.add(part.option() orelse return null);
    if (!ok) return null;
    j.quiet = true;
    j.glyphs = true; // a procedure with glyph seeds is drawn with the fonts of the font index
    var one = [1]Job{j};
    if (runAll(&one, 1, su.program) != null) return null;
    const t = one[0].last_line[0..one[0].last_len];
    if (!std.mem.startsWith(u8, t, "error ")) return null;
    return std.fmt.parseFloat(f32, std.mem.trim(u8, t[6..], " ")) catch null;
}

/// Of a tile's two procedures, the one without glyph seeds and the one the fitter made with them, the one that
/// draws closer to the tile's own pixels. Says which and by how much. `with` may not exist (no glyph was found).
fn closerOf(su: *const Setup, what: Sentence, without: []const u8, with: []const u8, picture: []const u8, part: Part) []const u8 {
    fitted_tiles += 1;
    if (!exists(with)) {
        Sentence.make(fit_messages.no_glyph_seed, .{}).withContext(what.english, what.record).emitNote();
        return without;
    }
    const ea = errorOf(su, without, picture, part);
    const eb = errorOf(su, with, picture, part);
    if (ea == null or eb == null) {
        Sentence.make(fit_messages.glyph_compare_failed, .{}).withContext(what.english, what.record).emitNote();
        return without;
    }
    // closer by a quarter or more: a glyph over a texture's blobs often draws a little closer by this plain
    // measure without being a better procedure (a brick wall's quarter: 20.13 against 21.74), while a picture made
    // of glyphs draws closer by two thirds and more (8.18 against 29.20)
    if (eb.? <= 0.75 * ea.?) {
        seeded_tiles += 1;
        Sentence.make(fit_messages.glyph_compare_kept, .{ eb.?, ea.? }).withContext(what.english, what.record).emitNote();
        return with;
    }
    Sentence.make(fit_messages.glyph_compare_rejected, .{ eb.?, ea.? }).withContext(what.english, what.record).emitNote();
    return without;
}

var seeded_tiles: u32 = 0;
/// how many procedures were fitted with the question asked (the picture as one, or each tile)
var fitted_tiles: u32 = 0;

fn exists(path: []const u8) bool {
    const z = gpa.dupeZ(u8, path) catch return false;
    return access(z, 4) == 0;
}

/// The one-procedure fit of the whole picture, as milestone 7 ran it. Its job is returned for its kept steps.
fn fitWhole(su: *const Setup, job: *Job) ?Sentence {
    job.* = .{};
    const prefix = std.fmt.allocPrint(gpa, "{s}/fit", .{su.dir}) catch return Sentence.make(fit_messages.memory, .{});
    var ok = job.add(su.program) and job.add("mfit") and job.add(su.picture) and job.add(prefix);
    if (su.full) |f| ok = ok and job.add(std.fmt.allocPrint(gpa, "full={s}", .{f}) catch return Sentence.make(fit_messages.memory, .{}));
    for (su.options) |o| ok = ok and job.add(o);
    if (!ok) return Sentence.make(fit_messages.child_options, .{});
    if (!su.glyphs) {
        var one = [1]Job{job.*};
        const bad = runAll(&one, 1, su.program);
        job.* = one[0];
        return bad;
    }
    // beside it, the same fit where the fitter looks for glyph seeds; the picture keeps the closer of the two
    var gj: Job = .{};
    gj.setTag(fit_messages.seeded_tag, .{});
    gj.glyphs = true;
    const gprefix = std.fmt.allocPrint(gpa, "{s}/fitg", .{su.dir}) catch return Sentence.make(fit_messages.memory, .{});
    var gok = gj.add(su.program) and gj.add("mfit") and gj.add(su.picture) and gj.add(gprefix) and gj.add("seeds=auto");
    if (su.full) |f| gok = gok and gj.add(std.fmt.allocPrint(gpa, "full={s}", .{f}) catch return Sentence.make(fit_messages.memory, .{}));
    for (su.options) |o| gok = gok and gj.add(o);
    if (!gok) return Sentence.make(fit_messages.child_options, .{});
    var two = [2]Job{ job.*, gj };
    const bad = runAll(&two, su.par, su.program);
    job.* = two[0];
    if (bad != null) return bad;
    const a = std.fmt.allocPrint(gpa, "{s}.script", .{prefix}) catch return Sentence.make(fit_messages.memory, .{});
    const b = std.fmt.allocPrint(gpa, "{s}.script", .{gprefix}) catch return Sentence.make(fit_messages.memory, .{});
    const kept = closerOf(su, Sentence.make(fit_messages.whole_tag, .{}), a, b, su.picture, .{});
    if (kept.ptr == b.ptr) {
        // the steps are the seeded fit's
        job.* = two[1];
        whole_prefix = gprefix;
    }
    return null;
}

/// the prefix of the one-procedure fit's files that was kept ("DIR/fit", or "DIR/fitg" with glyph seeds)
var whole_prefix: []const u8 = "";

/// The tone between tiles as a fit starts (row 1022, continuation 4), chosen by eye from the tone sheets of plaster in 4
/// tiles, rusted metal in 16 and 32, a photographed brick wall in 16 and bark in 4 (the lane's record): each tile's mean
/// colour is the photograph's (every sheet looked better for it, and no relief changes: the join moves the colour after
/// each tile's relief is read); a tile's tone is drawn by its own procedure, since the join's tone, which evens plaster
/// and rusted metal, turns bark's long furrows into even pits. --join-tone tiles is the fit as it was before.
const tile_tone_join_default = false;
const join_tone_photo_default = true;

/// photo=RRGGBB,...: the mean colour of each tile's own pixels of the picture, row by row from the top left, rounded
/// to whole levels as the fitter rounds the means its procedures draw (row 1022, continuation 4)
fn photoMeans(src: Ppm, cols: usize, rows: usize) ?[]const u8 {
    var list: std.ArrayList(u8) = .empty;
    list.appendSlice(gpa, "photo=") catch return null;
    const tw = src.w / cols;
    const th = src.h / rows;
    for (0..rows) |r| {
        for (0..cols) |c| {
            var sum = [3]u64{ 0, 0, 0 };
            for (r * th..(r + 1) * th) |y| {
                for (c * tw..(c + 1) * tw) |x| {
                    inline for (0..3) |ch| sum[ch] += src.px[3 * (y * src.w + x) + ch];
                }
            }
            const n: f64 = @floatFromInt(tw * th);
            var v = [3]u32{ 0, 0, 0 };
            inline for (0..3) |ch| v[ch] = @min(255, @as(u32, @intFromFloat(@floor(@as(f64, @floatFromInt(sum[ch])) / n + 0.5))));
            const sep: []const u8 = if (r == 0 and c == 0) "" else ",";
            list.print(gpa, "{s}{x:0>2}{x:0>2}{x:0>2}", .{ sep, v[0], v[1], v[2] }) catch return null;
        }
    }
    return list.items;
}

/// Fits the picture as cols by rows procedures and joins them: the script's path, or null with the sentence in `why`.
fn fitTiles(su: *const Setup, c: Count, why: *Sentence) ?[]const u8 {
    const cols: usize = c.cols;
    const rows: usize = c.rows;
    const src_path = su.full orelse su.picture;
    const src = readPpm(src_path) orelse {
        why.* = Sentence.make(fit_messages.source_ppm, .{src_path});
        return null;
    };
    if (src.w != src.h or !powerOfTwo(src.w) or src.w / @max(cols, rows) < 16) {
        why.* = Sentence.make(fit_messages.tile_size, .{ cols, rows, 16 * @max(cols, rows), src.w, src.h });
        return null;
    }
    const quad = cols == 2 and rows == 2;
    const nt = cols * rows;
    const jobs = gpa.alloc(Job, if (su.glyphs) 2 * nt else nt) catch {
        why.* = Sentence.make(fit_messages.memory, .{});
        return null;
    };
    const tile_w = src.w / cols;
    const tile_h = src.h / rows;
    const tag: []const u8 = if (quad) "q" else std.fmt.allocPrint(gpa, "t{d}x{d}-", .{ cols, rows }) catch "t";
    // the margin in whole pixels, and the overlap the Quad or Grid is told: exactly the share those pixels are
    const long = @max(tile_w, tile_h);
    const mpx: usize = @intFromFloat(@floor(su.overlap * @as(f32, @floatFromInt(long)) + 0.5));
    const overlap: f32 = @as(f32, @floatFromInt(mpx)) / @as(f32, @floatFromInt(long));
    // the tile's own part of the square the fitter reads: from its top left corner, the rest its mirror image;
    // with a margin, the middle of the square, the tile's neighbours' pixels around it. Glyph seeds are looked for
    // only there (a neighbour's glyph cut by the margin's edge is not this tile's), and the two procedures, with
    // and without seeds, compared there
    const tile_side: f32 = @floatFromInt(long + 2 * mpx);
    const own: Part = .{
        .rx = @as(f32, @floatFromInt(tile_w)) / tile_side,
        .ry = @as(f32, @floatFromInt(tile_h)) / tile_side,
        .x0 = @as(f32, @floatFromInt(mpx)) / tile_side,
        .y0 = @as(f32, @floatFromInt(mpx)) / tile_side,
    };
    for (0..rows) |r| {
        for (0..cols) |col| {
            const q = r * cols + col;
            const sq = tileSquareWithMargin(src, cols, rows, col, r, mpx) orelse {
                why.* = Sentence.make(fit_messages.memory, .{});
                return null;
            };
            const base = std.fmt.allocPrint(gpa, "{s}/{s}{d}-{d}", .{ su.dir, tag, r, col }) catch "";
            // a relief's levels left by an earlier fit in this folder are never said for this one
            if (std.fmt.allocPrintSentinel(gpa, "{s}.relief", .{base}, 0)) |old| {
                _ = unlink(old);
            } else |_| {}
            const full_path = std.fmt.allocPrint(gpa, "{s}.full.ppm", .{base}) catch "";
            const fit_path = std.fmt.allocPrint(gpa, "{s}.ppm", .{base}) catch "";
            // the square the fitter reads: 512, or a smaller tile's own side; the fitter takes only a side that is a
            // power of two, and a tile with its margin is not one (160 for a tile of 128): a larger square is reduced
            // by area to 512, a smaller one enlarged to the next power of two (256), so the tile's own pixels are
            // never read smaller than without a margin (read at four fifths, a bell's clapper in fit-seeds was lost);
            // without a margin every square already is one and is left as it was
            var small_side: usize = 512;
            if (sq.w < 512) {
                small_side = 1;
                while (small_side < sq.w) small_side *= 2;
            }
            const resized = if (sq.w > small_side) areaReduce(sq, small_side) else if (sq.w < small_side) bilinearUp(sq, small_side) else sq;
            const small = resized orelse {
                why.* = Sentence.make(fit_messages.memory, .{});
                return null;
            };
            // the full-size square the fitter reads at 1:1 is a power of two: with a margin, the largest one
            // below the square's own side
            var fside: usize = 512;
            while (fside * 2 <= sq.w) fside *= 2;
            const fsq = if (fside == sq.w or sq.w <= 512) sq else (areaReduce(sq, fside) orelse {
                why.* = Sentence.make(fit_messages.memory, .{});
                return null;
            });
            if (!writePpm(full_path, fsq.w, fsq.h, fsq.px) or !writePpm(fit_path, small.w, small.h, small.px)) {
                why.* = Sentence.make(fit_messages.tile_write, .{su.dir});
                return null;
            }
            var j: Job = .{};
            j.setTag(fit_messages.tile_tag, .{ q + 1, nt, r + 1, col + 1 });
            var ok = j.add(su.program) and j.add("mfit") and j.add(fit_path) and j.add(base);
            if (fsq.w > 512) ok = ok and j.add(std.fmt.allocPrint(gpa, "full={s}", .{full_path}) catch "");
            // the fitter's own recipe for tiles: simple procedures, each with seeds of its own; a tile laid beside its
            // mirror image would read the mirror as a repeat, so no structure is read there; nor on a tile with its
            // margin, whose square holds its neighbours' pixels (rust_coarse_01's first quarter read a 1 by 2 repeat
            // there that the tile alone does not have, and drew it as a dark block with straight joints)
            ok = ok and j.add("close=0") and j.add(std.fmt.allocPrint(gpa, "seed={d}", .{1000 * q}) catch "");
            // a brick wall's tiles keep the whole picture's layout of bricks, so the joints run on across the tiles
            // and so does the relief drawn from them (row 1022): struct=WHOLE,COLS,ROWS,COL,ROW, milestone 2e's
            if (su.struct_whole) |w| {
                ok = ok and j.add(std.fmt.allocPrint(gpa, "struct={s},{d},{d},{d},{d}", .{ w, cols, rows, col, r }) catch "");
            } else if (!quad or mpx > 0) ok = ok and j.add("struct=none");
            if (su.tile_tone_join) ok = ok and j.add("tiletone=join");
            for (su.options) |o| ok = ok and j.add(o);
            if (!ok) {
                why.* = Sentence.make(fit_messages.child_options, .{});
                return null;
            }
            jobs[q] = j;
            if (su.glyphs) {
                // the same tile once more, where the fitter looks for glyph seeds in the tile's own pixels
                var gj: Job = .{};
                gj.setTag(fit_messages.seeded_tile_tag, .{ q + 1, nt, r + 1, col + 1 });
                gj.glyphs = true;
                var gok = gj.add(su.program) and gj.add("mfit") and gj.add(fit_path) and gj.add(std.fmt.allocPrint(gpa, "{s}g", .{base}) catch "") and gj.add("seeds=auto") and
                    gj.add(own.option() orelse "");
                if (fsq.w > 512) gok = gok and gj.add(std.fmt.allocPrint(gpa, "full={s}", .{full_path}) catch "");
                gok = gok and gj.add("close=0") and gj.add(std.fmt.allocPrint(gpa, "seed={d}", .{1000 * q}) catch "");
                if (su.struct_whole) |w| {
                    gok = gok and gj.add(std.fmt.allocPrint(gpa, "struct={s},{d},{d},{d},{d}", .{ w, cols, rows, col, r }) catch "");
                } else if (!quad or mpx > 0) gok = gok and gj.add("struct=none");
                if (su.tile_tone_join) gok = gok and gj.add("tiletone=join");
                for (su.options) |o| gok = gok and gj.add(o);
                if (!gok) {
                    why.* = Sentence.make(fit_messages.child_options, .{});
                    return null;
                }
                jobs[nt + q] = gj;
            }
        }
    }
    if (mpx > 0) noteWithRecord(fit_messages.tile_progress_overlap, .{ nt, cols, rows, mpx, @min(su.par, nt) }) else noteWithRecord(fit_messages.tile_progress, .{ nt, cols, rows, @min(su.par, nt) });
    if (runAll(jobs, su.par, su.program)) |bad| {
        why.* = bad;
        return null;
    }
    // join them: p2p quad OUT TL TR BL BR, or p2p grid OUT COLS ROWS TILE...
    const joined = std.fmt.allocPrint(gpa, "{s}/{s}joined.script", .{ su.dir, tag }) catch "";
    var jj: Job = .{};
    jj.tag = if (quad) "Quad" else "Grid";
    jj.glyphs = su.glyphs; // a tile's procedure with glyph seeds is drawn with the fonts of the font index
    var ok = jj.add(su.program) and jj.add(if (quad) "quad" else "grid") and jj.add(joined);
    if (!quad) ok = ok and jj.add(std.fmt.allocPrint(gpa, "{d}", .{cols}) catch "") and jj.add(std.fmt.allocPrint(gpa, "{d}", .{rows}) catch "");
    for (0..rows) |r| {
        for (0..cols) |col| {
            var part: []const u8 = std.fmt.allocPrint(gpa, "{s}/{s}{d}-{d}.{s}script", .{ su.dir, tag, r, col, if (quad) "whole." else "" }) catch "";
            if (!exists(part)) {
                why.* = Sentence.make(fit_messages.tile_missing, .{ r * cols + col + 1, nt });
                return null;
            }
            if (su.glyphs) {
                const with = std.fmt.allocPrint(gpa, "{s}/{s}{d}-{d}g.{s}script", .{ su.dir, tag, r, col, if (quad) "whole." else "" }) catch "";
                const pic = std.fmt.allocPrint(gpa, "{s}/{s}{d}-{d}.ppm", .{ su.dir, tag, r, col }) catch "";
                const what = Sentence.make(fit_messages.short_tile_tag, .{ r * cols + col + 1, nt });
                part = closerOf(su, what, part, with, pic, own);
            }
            ok = ok and jj.add(part);
        }
    }
    ok = ok and jj.add(std.fmt.allocPrint(gpa, "seam={s}", .{su.seam}) catch "") and jj.add(std.fmt.allocPrint(gpa, "band={s}", .{su.band}) catch "");
    if (mpx > 0) ok = ok and jj.add(std.fmt.allocPrint(gpa, "overlap={d}", .{overlap}) catch "");
    if (su.join_tone_photo) ok = ok and jj.add(photoMeans(src, cols, rows) orelse "");
    if (!ok) {
        why.* = Sentence.make(fit_messages.tile_options, .{});
        return null;
    }
    var one = [1]Job{jj};
    if (runAll(&one, 1, su.program)) |bad| {
        why.* = bad;
        return null;
    }
    if (!exists(joined)) {
        why.* = Sentence.make(fit_messages.tile_join_missing, .{});
        return null;
    }
    const t = tally(&one[0]);
    last_join = .{ .ops = t.ops, .bytes = t.bytes };
    return joined;
}

var last_join: struct { ops: u32 = 0, bytes: u32 = 0 } = .{};

/// "... N operators, B bytes" at the end of the last line a joining run wrote
fn tally(j: *const Job) struct { ops: u32, bytes: u32 } {
    const t = j.last_line[0..j.last_len];
    var ops: u32 = 0;
    var bytes: u32 = 0;
    var it = std.mem.tokenizeAny(u8, t, " ,:()");
    var prev: []const u8 = "";
    while (it.next()) |w| {
        if (std.mem.eql(u8, w, "operators")) ops = std.fmt.parseInt(u32, prev, 10) catch ops;
        if (std.mem.eql(u8, w, "bytes")) bytes = std.fmt.parseInt(u32, prev, 10) catch bytes;
        prev = w;
    }
    return .{ .ops = ops, .bytes = bytes };
}

/// A file's checksum (FNV-1a, 64 bits); null when it cannot be read.
fn checksumOf(path: []const u8) ?u64 {
    const z = gpa.dupeZ(u8, path) catch return null;
    const f = fopen(z, "rb") orelse return null;
    defer _ = fclose(f);
    var h: u64 = 0xcbf29ce484222325;
    var buf: [65536]u8 = undefined;
    while (true) {
        const r = fread(&buf, 1, buf.len, f);
        if (r == 0) break;
        for (buf[0..r]) |ch| {
            h ^= ch;
            h *%= 0x100000001b3;
        }
    }
    return h;
}

fn sameText(path: []const u8, text: []const u8) bool {
    const z = gpa.dupeZ(u8, path) catch return false;
    const f = fopen(z, "rb") orelse return false;
    defer _ = fclose(f);
    var buf: [64]u8 = undefined;
    const r = fread(&buf, 1, buf.len, f);
    return std.mem.eql(u8, buf[0..r], text);
}

fn writeText(path: []const u8, text: []const u8) bool {
    const z = gpa.dupeZ(u8, path) catch return false;
    const f = fopen(z, "wb") orelse return false;
    const ok = fwrite(text.ptr, 1, text.len, f) == text.len;
    return fclose(f) == 0 and ok;
}

/// How many faces a font index names (its lines that are not the heading and not empty); null when it cannot be read.
fn indexFaces(path: []const u8) ?u32 {
    const z = gpa.dupeZ(u8, path) catch return null;
    const f = fopen(z, "rb") orelse return null;
    defer _ = fclose(f);
    var n: u32 = 0;
    var buf: [4096]u8 = undefined;
    var at_start = true;
    var first: [4]u8 = .{ 0, 0, 0, 0 };
    var nfirst: usize = 0;
    while (true) {
        const r = fread(&buf, 1, buf.len, f);
        if (r == 0) break;
        for (buf[0..r]) |ch| {
            if (at_start) {
                nfirst = 0;
                at_start = false;
            }
            if (nfirst < 4) {
                first[nfirst] = ch;
                nfirst += 1;
            }
            if (ch == '\n') {
                // a line with text that is not the heading "key<TAB>..."
                if (nfirst > 1 and !(nfirst == 4 and std.mem.eql(u8, &first, "key\t"))) n += 1;
                at_start = true;
            }
        }
    }
    return n;
}

/// Counts a script's operators (its lines that are not `out` or empty) and takes its bytes as the fitter said them
/// when it can; a front end shows both beside a step.
fn scriptOps(path: []const u8) u32 {
    const z = gpa.dupeZ(u8, path) catch return 0;
    const f = fopen(z, "rb") orelse return 0;
    defer _ = fclose(f);
    var n: u32 = 0;
    var buf: [4096]u8 = undefined;
    var at_start = true;
    var skip = false;
    while (true) {
        const r = fread(&buf, 1, buf.len, f);
        if (r == 0) break;
        for (buf[0..r]) |ch| {
            if (at_start) {
                skip = (ch == '#' or ch == '\n' or ch == 'o' or ch == 'r'); // "out NAME", "relief NAME" (operator names start with v)
                if (!skip) n += 1;
                at_start = false;
            }
            if (ch == '\n') at_start = true;
        }
    }
    return n;
}

pub fn main(init: std.process.Init.Minimal) u8 {
    const argv = init.args.vector;
    var fitter: ?[]const u8 = null;
    var full: ?[]const u8 = null;
    var options: [16][]const u8 = undefined;
    var nopt: usize = 0;
    var rest: [2][]const u8 = undefined;
    var nrest: usize = 0;
    var layers: [4]Count = undefined;
    var nlayers: usize = 0;
    var count: Count = .{};
    var seam: []const u8 = "smooth";
    var band: []const u8 = "0.03";
    var overlap: f32 = 0.125;
    var mask: []const u8 = "alpha";
    var amount: []const u8 = "0.5";
    var lo: []const u8 = "0.4";
    var hi: []const u8 = "0.6";
    var par: usize = 4;
    var i: usize = 1;
    var glyphs = false;
    var font_index: ?[]const u8 = null;
    var glyph_index: ?[]const u8 = null;
    var kind: []const u8 = "none";
    var overlap_given = false;
    var tile_tone_join = tile_tone_join_default;
    var join_tone_photo = join_tone_photo_default;
    var tone_given = false;
    const valued = [_][]const u8{ "--fitter", "--full", "--option", "--procedures", "--layers", "--seam", "--band", "--mask", "--amount", "--lo", "--hi", "--jobs", "--glyphs", "--font-index", "--glyph-index", "--overlap", "--kind", "--tile-tone", "--join-tone" };
    while (i < argv.len) : (i += 1) {
        const a = std.mem.sliceTo(argv[i], 0);
        var which: ?usize = null;
        for (valued, 0..) |v, k| {
            if (std.mem.eql(u8, a, v)) which = k;
        }
        if (which != null and i + 1 < argv.len) {
            i += 1;
            const v = std.mem.sliceTo(argv[i], 0);
            switch (which.?) {
                0 => fitter = v,
                1 => full = v,
                2 => if (nopt < options.len) {
                    options[nopt] = v;
                    nopt += 1;
                } else return refusedWithRecord(fit_messages.option_count, .{options.len}),
                3 => count = Count.parse(v) orelse return refusedWithRecord(fit_messages.procedures, .{v}),
                4 => {
                    var it = std.mem.splitScalar(u8, v, ',');
                    while (it.next()) |t| {
                        if (nlayers == layers.len) return refusedWithRecord(fit_messages.layer_count, .{v});
                        layers[nlayers] = Count.parse(t) orelse return refusedWithRecord(fit_messages.layer_kind, .{v});
                        nlayers += 1;
                    }
                    if (nlayers < 2) return refusedWithRecord(fit_messages.layer_count, .{v});
                },
                5 => {
                    if (!(std.mem.eql(u8, v, "cut") or std.mem.eql(u8, v, "mix") or std.mem.eql(u8, v, "keep") or std.mem.eql(u8, v, "smooth")))
                        return refusedWithRecord(fit_messages.seam, .{v});
                    seam = v;
                },
                6 => {
                    const b = std.fmt.parseFloat(f32, v) catch return refusedWithRecord(fit_messages.band, .{v});
                    if (!(b >= 0 and b <= 0.25)) return refusedWithRecord(fit_messages.band, .{v});
                    band = v;
                },
                7 => {
                    if (!(std.mem.eql(u8, v, "alpha") or std.mem.eql(u8, v, "height") or std.mem.eql(u8, v, "dark") or std.mem.eql(u8, v, "light")))
                        return refusedWithRecord(fit_messages.mask, .{v});
                    mask = v;
                },
                8, 9, 10 => {
                    _ = std.fmt.parseFloat(f32, v) catch return refusedWithRecord(fit_messages.number_expected, .{ a, v });
                    if (which.? == 8) amount = v else if (which.? == 9) lo = v else hi = v;
                },
                11 => {
                    par = std.fmt.parseInt(usize, v, 10) catch 0;
                    if (par < 1 or par > max_jobs) return refusedWithRecord(fit_messages.jobs, .{ v, max_jobs });
                },
                12 => {
                    if (std.mem.eql(u8, v, "fitter")) glyphs = true else if (std.mem.eql(u8, v, "none")) glyphs = false else return refusedWithRecord(fit_messages.glyphs, .{v});
                },
                13 => font_index = v,
                14 => glyph_index = v,
                16 => {
                    if (!(std.mem.eql(u8, v, "none") or std.mem.eql(u8, v, "bark") or std.mem.eql(u8, v, "brick")))
                        return refusedWithRecord(fit_messages.kind, .{v});
                    kind = v;
                },
                17 => {
                    if (std.mem.eql(u8, v, "join")) tile_tone_join = true else if (std.mem.eql(u8, v, "own")) tile_tone_join = false else return refusedWithRecord(fit_messages.tile_tone, .{v});
                    tone_given = true;
                },
                18 => {
                    if (std.mem.eql(u8, v, "photograph")) join_tone_photo = true else if (std.mem.eql(u8, v, "tiles")) join_tone_photo = false else return refusedWithRecord(fit_messages.join_tone, .{v});
                    tone_given = true;
                },
                else => {
                    const o = std.fmt.parseFloat(f32, v) catch return refusedWithRecord(fit_messages.overlap, .{v});
                    if (!(o >= 0 and o <= 0.5)) return refusedWithRecord(fit_messages.overlap, .{v});
                    overlap = o;
                    overlap_given = true;
                },
            }
        } else if (std.mem.startsWith(u8, a, "--") or nrest == 2) {
            return refusedWithRecord(fit_messages.usage, .{usage});
        } else {
            rest[nrest] = a;
            nrest += 1;
        }
    }
    if (nrest != 2) return refusedWithRecord(fit_messages.usage, .{usage});
    if (nlayers != 0 and !count.one()) return refusedWithRecord(fit_messages.two_counts, .{});
    // the tone between tiles is a choice about tiles: one procedure for the whole picture has none
    if (tone_given and nlayers == 0 and count.one()) return refusedWithRecord(fit_messages.tone_one_procedure, .{});
    const has_kind = !std.mem.eql(u8, kind, "none");
    // a kind in tiles (row 1022): every tile's relief from its own pixels by the same readings, joined as its colour
    // is; a brick wall's tiles keep the whole picture's layout of bricks, which takes square tiles and no margin
    const brick = std.mem.eql(u8, kind, "brick");
    var brick_tiles = false;
    if (brick) {
        const counts = if (nlayers != 0) layers[0..nlayers] else (&count)[0..1];
        for (counts) |c| {
            if (c.one()) continue;
            if (c.cols != c.rows) return refusedWithRecord(fit_messages.kind_brick_square, .{ c.cols, c.rows });
            brick_tiles = true;
        }
        if (brick_tiles) {
            if (overlap_given and overlap > 0) return refusedWithRecord(fit_messages.kind_brick_margin, .{overlap});
            overlap = 0;
        }
    }
    if (has_kind) {
        if (nopt >= options.len) return refusedWithRecord(fit_messages.option_count, .{options.len});
        options[nopt] = std.fmt.allocPrint(gpa, "kind={s}", .{kind}) catch return refusedWithRecord(fit_messages.memory, .{});
        nopt += 1;
    }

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
        if (n <= 0) return refusedWithRecord(fit_messages.unnamed_fitter, .{});
        const self = self_buf[0..@intCast(n)];
        const dir = self[0 .. std.mem.lastIndexOfScalar(u8, self, '/') orelse 0];
        program = std.fmt.bufPrint(&path_buf, "{s}/swz-p2p", .{dir}) catch return refusedWithRecord(fit_messages.fitter_path, .{});
    }
    const program_z = gpa.dupeZ(u8, program) catch return refusedWithRecord(fit_messages.memory, .{});
    if (access(program_z, 1) != 0)
        return refusedWithRecord(fit_messages.missing_fitter, .{program});

    // the fitter's environment is this program's, without a font map or a glyph index (a fit without seeds needs
    // neither, and the fitter looks for them when they are named)
    _ = setenv("WZ_FONTMAP", "", 1);
    _ = setenv("WZ_FONTINDEX", "", 1);
    _ = setenv("WZ_GLYPHINDEX", "", 1);
    _ = signal(15, onSignal);
    _ = signal(2, onSignal);
    const t0 = now();
    const su: Setup = .{ .program = program, .program_z = program_z, .picture = rest[0], .full = full, .dir = rest[1], .options = options[0..nopt], .seam = seam, .band = band, .overlap = overlap, .par = par, .glyphs = glyphs, .tile_tone_join = tile_tone_join, .join_tone_photo = join_tone_photo };
    var prefix: []const u8 = std.fmt.allocPrint(gpa, "{s}/fit", .{rest[1]}) catch return refusedWithRecord(fit_messages.memory, .{});
    whole_prefix = prefix;
    if (glyphs) {
        // the fonts whose glyphs may be placed, and their shapes; without them the fit that was asked for cannot
        // be made, and it is not made without the seeds instead
        const fi = font_index orelse return refusedWithRecord(fit_messages.missing_font_index, .{});
        const gi = glyph_index orelse return refusedWithRecord(fit_messages.missing_glyph_index, .{});
        const faces = indexFaces(fi) orelse return refusedWithRecord(fit_messages.unreadable_font_index, .{fi});
        if (faces == 0) return refusedWithRecord(fit_messages.empty_font_index, .{fi});
        font_index_z = gpa.dupeZ(u8, fi) catch return refusedWithRecord(fit_messages.memory, .{});
        glyph_index_z = gpa.dupeZ(u8, gi) catch return refusedWithRecord(fit_messages.memory, .{});
        // the glyph index belongs to one font index: beside it lies that index's checksum
        const stamp = std.fmt.allocPrint(gpa, "{s}.of", .{gi}) catch return refusedWithRecord(fit_messages.memory, .{});
        const want = std.fmt.allocPrint(gpa, "{x:0>16}\n", .{checksumOf(fi) orelse 0}) catch return refusedWithRecord(fit_messages.memory, .{});
        const have = exists(gi) and sameText(stamp, want);
        if (!have) {
            out("glyphs index {d}", .{faces});
            noteWithRecord(fit_messages.glyph_index, .{ faces, gi });
            const tmp = std.fmt.allocPrintSentinel(gpa, "{s}.making", .{gi}, 0) catch return refusedWithRecord(fit_messages.memory, .{});
            var mj: Job = .{};
            mj.setTag(fit_messages.glyph_index_tag, .{});
            mj.glyphs = true;
            if (!(mj.add(program) and mj.add("glyphindex") and mj.add(tmp))) return refusedWithRecord(fit_messages.memory, .{});
            var one = [1]Job{mj};
            if (runAll(&one, 1, program)) |bad| {
                _ = unlink(tmp);
                return Sentence.make(fit_messages.glyph_make_failed, .{ fi, bad.english }).withDetail(bad.record).emitRefusal();
            }
            if (rename(tmp, glyph_index_z) != 0 or !writeText(stamp, want)) return refusedWithRecord(fit_messages.unwritable_glyph_index, .{gi});
        }
        noteWithRecord(fit_messages.glyph_search, .{ faces, fi });
    }

    // one procedure for the whole picture: every kept step is said, the last one is the procedure
    if (nlayers == 0 and count.one()) {
        if (has_kind) {
            // a relief's levels left by an earlier fit in this folder are never said for this one
            const old = std.fmt.allocPrintSentinel(gpa, "{s}.relief", .{prefix}, 0) catch return refusedWithRecord(fit_messages.memory, .{});
            _ = unlink(old);
        }
        var job: Job = .{};
        if (fitWhole(&su, &job)) |bad| return bad.emitRefusal();
        prefix = whole_prefix;
        // the procedure (the last step) carries its relief as an operator of its own, when the kind drew one: added
        // before the steps are said, since a front end reads each step's script as its line comes (continuation 3)
        if (has_kind) {
            var final: ?usize = null;
            for (job.rungs, 0..) |r, k| {
                if (r == null) break;
                final = k;
            }
            const lv = std.fmt.allocPrintSentinel(gpa, "{s}.relief", .{prefix}, 0) catch return refusedWithRecord(fit_messages.memory, .{});
            if (final) |k| {
                if (access(lv, 4) == 0) {
                    const file = std.fmt.allocPrint(gpa, "{s}.r{d:0>2}.script", .{ prefix, k }) catch return refusedWithRecord(fit_messages.memory, .{});
                    _ = addRelief(file);
                }
            }
        }
        var last: ?usize = null;
        for (job.rungs, 0..) |r, k| {
            const rung = r orelse break;
            const file = std.fmt.allocPrintSentinel(gpa, "{s}.r{d:0>2}.script", .{ prefix, k }, 0) catch return refusedWithRecord(fit_messages.memory, .{});
            if (access(file, 4) != 0) return refusedWithRecord(fit_messages.no_step_file, .{ k, file });
            var record: [10]u8 = undefined;
            const label = if (labelNumber(rung.label)) |number| std.fmt.bufPrint(&record, "{d}", .{number}) catch unreachable else "";
            emitStep(k, rung.ops, rung.bytes, file, .{ .english = rung.label, .record = label });
            last = k;
        }
        const k = last orelse return refusedWithRecord(fit_messages.no_procedure, .{});
        if (glyphs) {
            noteWithRecord(fit_messages.glyph_result, .{ seeded_tiles, fitted_tiles });
            out("glyphs placed {d} {d}", .{ seeded_tiles, fitted_tiles });
        }
        out("procedure 0 0 0 1 {s}.r{d:0>2}.script", .{ prefix, k });
        if (has_kind) {
            // the fitter writes the kind's three levels beside the procedure; a kind it could not draw (a brick
            // wall where no bricks were read) writes none, and its note says why
            var lv_buf: [64]u8 = undefined;
            const lv_path = std.fmt.allocPrintSentinel(gpa, "{s}.relief", .{prefix}, 0) catch return refusedWithRecord(fit_messages.memory, .{});
            if (fopen(lv_path, "rb")) |f| {
                const got = fread(&lv_buf, 1, lv_buf.len, f);
                _ = fclose(f);
                out("relief {s}", .{std.mem.trimEnd(u8, lv_buf[0..got], "\n")});
            }
        }
        out("done {d:.1}", .{now() - t0});
        return 0;
    }

    // several procedures, or results laid over each other: each layer's script, then the Stack
    if (nlayers == 0) {
        layers[0] = count;
        nlayers = 1;
    }
    var scripts: [4][]const u8 = undefined;
    var whole_job: ?Job = null;
    // a brick wall in tiles: the whole picture is fitted first, and its layout of bricks is every tile's (row 1022)
    const layers_or_count: []const Count = if (nlayers != 0) layers[0..nlayers] else (&count)[0..1];
    const n_or_one = layers_or_count.len;
    var su_tiles = su;
    if (brick_tiles) {
        const old = std.fmt.allocPrintSentinel(gpa, "{s}.relief", .{whole_prefix}, 0) catch return refusedWithRecord(fit_messages.memory, .{});
        _ = unlink(old);
        var job: Job = .{};
        if (fitWhole(&su, &job)) |bad| return bad.emitRefusal();
        whole_job = job;
        prefix = whole_prefix;
        var last: ?usize = null;
        for (job.rungs, 0..) |r, k| {
            if (r == null) break;
            last = k;
        }
        const k = last orelse return refusedWithRecord(fit_messages.no_procedure, .{});
        const lv = std.fmt.allocPrintSentinel(gpa, "{s}.relief", .{prefix}, 0) catch return refusedWithRecord(fit_messages.memory, .{});
        if (access(lv, 4) != 0) return refusedWithRecord(fit_messages.kind_brick_no_layout, .{});
        su_tiles.struct_whole = std.fmt.allocPrint(gpa, "{s}.r{d:0>2}.script", .{ prefix, k }) catch return refusedWithRecord(fit_messages.memory, .{});
        // a tile draws whole bricks only: the whole picture's count of bricks each way must divide into the tiles
        const nb = bricksOf(su_tiles.struct_whole.?) orelse return refusedWithRecord(fit_messages.kind_brick_no_layout, .{});
        for (layers_or_count[0..n_or_one]) |c| {
            if (c.one()) continue;
            if (nb[0] % c.cols != 0 or nb[1] % c.rows != 0) return refusedWithRecord(fit_messages.kind_brick_divide, .{ nb[0], nb[1], c.cols, c.rows });
        }
        noteWithRecord(fit_messages.kind_brick_tiles, .{});
    }
    for (layers[0..nlayers], 0..) |c, l| {
        var found: ?usize = null;
        for (layers[0..l], 0..) |b, k| {
            if (b.same(c)) found = k;
        }
        if (found) |k| {
            scripts[l] = scripts[k];
            continue;
        }
        if (c.one()) {
            if (whole_job == null) {
                var job: Job = .{};
                if (fitWhole(&su, &job)) |bad| return bad.emitRefusal();
                whole_job = job;
                prefix = whole_prefix;
            }
            var last: ?usize = null;
            for (whole_job.?.rungs, 0..) |r, k| {
                if (r == null) break;
                last = k;
            }
            const have = last orelse return refusedWithRecord(fit_messages.no_procedure, .{});
            const k: usize = c.rung orelse have;
            if (k > have) return refusedWithRecord(fit_messages.layer_step, .{ k, have });
            scripts[l] = std.fmt.allocPrint(gpa, "{s}.r{d:0>2}.script", .{ prefix, k }) catch return refusedWithRecord(fit_messages.memory, .{});
            if (!exists(scripts[l])) return refusedWithRecord(fit_messages.no_step_file, .{ k, scripts[l] });
        } else {
            var why: Sentence = undefined;
            scripts[l] = fitTiles(&su_tiles, c, &why) orelse return why.emitRefusal();
        }
    }
    var result = scripts[0];
    // the joined relief, before the step that says the whole procedure (continuation 3)
    const joined_levels: ?[]const u8 = if (has_kind) joinedRelief(rest[1], whole_prefix, layers[0..nlayers]) else null;
    if (nlayers > 1) {
        result = std.fmt.allocPrint(gpa, "{s}/laid.script", .{rest[1]}) catch return refusedWithRecord(fit_messages.memory, .{});
        var sj: Job = .{};
        sj.tag = "Stack";
        sj.glyphs = glyphs;
        var ok = sj.add(program) and sj.add("stack") and sj.add(result) and sj.add(scripts[0]);
        for (scripts[1..nlayers]) |sc| {
            ok = ok and sj.add(std.fmt.allocPrint(gpa, "mask={s}", .{mask}) catch "") and sj.add(std.fmt.allocPrint(gpa, "amount={s}", .{amount}) catch "") and
                sj.add(std.fmt.allocPrint(gpa, "lo={s}", .{lo}) catch "") and sj.add(std.fmt.allocPrint(gpa, "hi={s}", .{hi}) catch "") and sj.add(sc);
        }
        if (!ok) return refusedWithRecord(fit_messages.too_many_layers, .{});
        var one = [1]Job{sj};
        if (runAll(&one, 1, program)) |bad| return bad.emitRefusal();
        if (!exists(result)) return refusedWithRecord(fit_messages.no_stack_procedure, .{});
        if (joined_levels != null) _ = addRelief(result);
        // each layer alone is a kept step, then the whole
        const labels = [_][]const u8{ fit_messages.step_bottom_alone, fit_messages.step_second_alone, fit_messages.step_third_alone, fit_messages.step_fourth_alone };
        inline for (labels, 0..) |label, l| {
            if (l < nlayers) emitStep(l, scriptOps(scripts[l]), 0, scripts[l], Sentence.make(label, .{}));
        }
        const t = tally(&one[0]);
        const label = Sentence.make(fit_messages.step_stack_results, .{ nlayers, msg.Word{ .english = mask } });
        emitStep(nlayers, if (t.ops != 0) t.ops else scriptOps(result), t.bytes, result, label);
    } else {
        const c = layers[0];
        if (joined_levels != null) _ = addRelief(result);
        const label = Sentence.make(fit_messages.step_tile_results, .{ @as(u32, c.cols) * c.rows, c.cols, c.rows });
        emitStep(0, if (last_join.ops != 0) last_join.ops else scriptOps(result), last_join.bytes, result, label);
    }
    if (glyphs) {
        noteWithRecord(fit_messages.glyph_result, .{ seeded_tiles, fitted_tiles });
        out("glyphs placed {d} {d}", .{ seeded_tiles, fitted_tiles });
    }
    out("procedure 0 0 0 1 {s}", .{result});
    if (joined_levels) |lv| out("relief {s}", .{lv});
    out("done {d:.1}", .{now() - t0});
    return 0;
}

/// the pieces across and down of the first Tiles in a fitter's script (its words 2 and 3, written in hex)
/// Row 1022, continuation 3: the procedure's relief as an operator of its own, so the Stereo page (and `wz place
/// --relief`) can name it beside the procedure and the pair comes from the fit alone. The modern operators carry the
/// height in alpha; a Swizzle gives it as a grey picture (every channel the alpha). A Quad, a Grid or a Stack must
/// stay its procedure's last operator, so a joined procedure's relief is a second one of the same words over its
/// parts' reliefs: its seam a mix, as the colour's join mixes the height linearly across the band for mix, keep and
/// smooth (quad.zig, grid.zig), or a cut where the colour's is a cut; a Stack keeps its masks, which weigh by alpha or
/// height alike, and a Stack laid by dark or light (which weigh the colour) has no relief apart, said in a note.
/// The lines go before the script's `out` line, and `relief NAME` after it.
fn addRelief(path: []const u8) bool {
    const z = gpa.dupeZ(u8, path) catch return false;
    const f = fopen(z, "rb") orelse return false;
    const buf = gpa.alloc(u8, 1 << 22) catch {
        _ = fclose(f);
        return false;
    };
    const n = fread(buf.ptr, 1, buf.len, f);
    _ = fclose(f);
    const text = buf[0..n];
    const Line = struct { name: []const u8, op: []const u8, ins: []const u8, words: []const u8 };
    var lines: std.ArrayList(Line) = .empty;
    var root: ?[]const u8 = null;
    var it = std.mem.splitScalar(u8, text, '\n');
    while (it.next()) |raw| {
        const l = std.mem.trim(u8, raw, " \t\r");
        if (l.len == 0 or l[0] == '#') continue;
        var t = std.mem.tokenizeAny(u8, l, " \t");
        const a = t.next().?;
        const b = t.next() orelse continue;
        if (std.mem.eql(u8, a, "out")) {
            root = b;
            continue;
        }
        if (std.mem.eql(u8, a, "relief") and t.peek() == null) return true; // the script says its relief already
        const c = t.next() orelse continue;
        lines.append(gpa, .{ .name = a, .op = b, .ins = c, .words = t.rest() }) catch return false;
    }
    const top = root orelse return false;
    const Ctx = struct {
        lines: []const Line,
        out: std.ArrayList(u8) = .empty,
        made: std.StringHashMapUnmanaged([]const u8) = .empty,
        swz: std.StringHashMapUnmanaged([]const u8) = .empty,
        next: usize = 0,
        masked: bool = false,

        fn find(cx: *@This(), name: []const u8) ?usize {
            for (cx.lines, 0..) |l, i| if (std.mem.eql(u8, l.name, name)) return i;
            return null;
        }
        fn fresh(cx: *@This()) ?[]const u8 {
            while (true) {
                const nm = std.fmt.allocPrint(gpa, "vh{d}", .{cx.next}) catch return null;
                cx.next += 1;
                if (cx.find(nm) == null) return nm;
            }
        }
        fn joins(op: []const u8) bool {
            return std.mem.eql(u8, op, "Quad") or std.mem.eql(u8, op, "Grid") or std.mem.eql(u8, op, "Stack");
        }
        fn swizzle(cx: *@This(), name: []const u8) ?[]const u8 {
            if (cx.swz.get(name)) |h| return h;
            const h = cx.fresh() orelse return null;
            const line = std.fmt.allocPrint(gpa, "{s} Swizzle {s},{s},{s},{s} 4 4 4 4 0 0 0 3f800000\n", .{ h, name, name, name, name }) catch return null;
            cx.out.appendSlice(gpa, line) catch return null;
            cx.swz.put(gpa, name, h) catch return null;
            return h;
        }
        fn height(cx: *@This(), name: []const u8) ?[]const u8 {
            if (cx.made.get(name)) |h| return h;
            const i = cx.find(name) orelse return null;
            const l = cx.lines[i];
            if (!joins(l.op)) return cx.swizzle(name);
            var words: std.ArrayList([]const u8) = .empty;
            var wt = std.mem.tokenizeAny(u8, l.words, " \t");
            while (wt.next()) |w| words.append(gpa, w) catch return null;
            var nin: usize = 0;
            var ic = std.mem.tokenizeScalar(u8, l.ins, ',');
            while (ic.next() != null) nin += 1;
            if (std.mem.eql(u8, l.op, "Stack")) {
                // the masks of the layers above the bottom one: words 1, 5 and 9 (alpha 0, height 1, dark 2, light 3)
                for (1..nin) |k| {
                    const at = 1 + 4 * (k - 1);
                    const mode = if (at < words.items.len) std.fmt.parseInt(u32, words.items[at], 16) catch 0 else 0;
                    if (mode == 2 or mode == 3) {
                        cx.masked = true;
                        return null;
                    }
                }
            } else {
                // the seam: a cut stays a cut, every other seam mixes the height, so the grey is mixed the same way
                const seam: usize = if (std.mem.eql(u8, l.op, "Quad")) 1 else 3;
                if (seam < words.items.len and !std.mem.eql(u8, words.items[seam], "0")) words.items[seam] = "1";
                // the tone the colour's join lays (version 3, row 1022 continuation 4) moves colours by colour means:
                // the heights are laid as their procedures draw them
                const tone: usize = if (std.mem.eql(u8, l.op, "Quad")) 8 else 22;
                if (words.items.len > tone and std.mem.eql(u8, words.items[0], "3")) words.items[tone] = "0";
            }
            var ins: std.ArrayList(u8) = .empty;
            var ii = std.mem.tokenizeScalar(u8, l.ins, ',');
            while (ii.next()) |in| {
                const j = cx.find(in) orelse return null;
                const h = (if (joins(cx.lines[j].op)) cx.height(in) else cx.swizzle(in)) orelse return null;
                if (ins.items.len != 0) ins.append(gpa, ',') catch return null;
                ins.appendSlice(gpa, h) catch return null;
            }
            const h = cx.fresh() orelse return null;
            const head = std.fmt.allocPrint(gpa, "{s} {s} {s}", .{ h, l.op, ins.items }) catch return null;
            cx.out.appendSlice(gpa, head) catch return null;
            for (words.items) |w| {
                cx.out.append(gpa, ' ') catch return null;
                cx.out.appendSlice(gpa, w) catch return null;
            }
            cx.out.append(gpa, '\n') catch return null;
            cx.made.put(gpa, name, h) catch return null;
            return h;
        }
    };
    var cx: Ctx = .{ .lines = lines.items };
    const h = cx.height(top) orelse {
        if (cx.masked) noteWithRecord(fit_messages.relief_stack_mask, .{});
        return false;
    };
    // the script as it was, without its out line, then the relief's operators, then out and relief
    var all: std.ArrayList(u8) = .empty;
    var it2 = std.mem.splitScalar(u8, text, '\n');
    while (it2.next()) |raw| {
        const l = std.mem.trim(u8, raw, " \t\r");
        if (l.len == 0) continue;
        if (std.mem.startsWith(u8, l, "out ") or std.mem.startsWith(u8, l, "out\t")) continue;
        all.appendSlice(gpa, l) catch return false;
        all.append(gpa, '\n') catch return false;
    }
    all.appendSlice(gpa, cx.out.items) catch return false;
    const tail = std.fmt.allocPrint(gpa, "out {s}\nrelief {s}\n", .{ top, h }) catch return false;
    all.appendSlice(gpa, tail) catch return false;
    if (!writeText(path, all.items)) return false;
    noteWithRecord(fit_messages.relief_operator, .{});
    return true;
}

fn bricksOf(path: []const u8) ?[2]u32 {
    const z = gpa.dupeZ(u8, path) catch return null;
    const f = fopen(z, "rb") orelse return null;
    defer _ = fclose(f);
    const buf = gpa.alloc(u8, 1 << 20) catch return null;
    const n = fread(buf.ptr, 1, buf.len, f);
    var lines = std.mem.splitScalar(u8, buf[0..n], '\n');
    while (lines.next()) |line| {
        var it = std.mem.tokenizeScalar(u8, line, ' ');
        _ = it.next() orelse continue;
        const op = it.next() orelse continue;
        if (!std.mem.eql(u8, op, "Tiles")) continue;
        _ = it.next(); // its inputs
        _ = it.next(); // version
        _ = it.next(); // layout
        const a = std.fmt.parseInt(u32, it.next() orelse return null, 16) catch return null;
        const b = std.fmt.parseInt(u32, it.next() orelse return null, 16) catch return null;
        return .{ a, b };
    }
    return null;
}

/// the relief's three levels of a kind in tiles or in layers: every procedure joined wrote the same levels beside its
/// script (the whole picture's at PREFIX.relief, a tile's at its own name's); a tile that drew none is said, and then
/// there are none to give
fn joinedRelief(dir: []const u8, whole: []const u8, layers: []const Count) ?[]const u8 {
    var first: ?[]const u8 = null;
    var all = true;
    for (layers) |c| {
        const nt: usize = @as(usize, c.cols) * c.rows;
        for (0..nt) |q| {
            const r = q / c.cols;
            const col = q % c.cols;
            const quad = c.cols == 2 and c.rows == 2;
            const tag: []const u8 = if (quad) "q" else std.fmt.allocPrint(gpa, "t{d}x{d}-", .{ c.cols, c.rows }) catch "t";
            const path = if (c.one()) std.fmt.allocPrintSentinel(gpa, "{s}.relief", .{whole}, 0) catch return null else std.fmt.allocPrintSentinel(gpa, "{s}/{s}{d}-{d}.relief", .{ dir, tag, r, col }, 0) catch return null;
            var buf: [64]u8 = undefined;
            const got: ?[]const u8 = blk: {
                const f = fopen(path, "rb") orelse break :blk null;
                const n = fread(&buf, 1, buf.len, f);
                _ = fclose(f);
                break :blk gpa.dupe(u8, std.mem.trimEnd(u8, buf[0..n], "\n")) catch null;
            };
            if (got) |g| {
                if (first) |f| {
                    if (!std.mem.eql(u8, f, g)) all = false;
                } else first = g;
            } else {
                if (!c.one()) noteWithRecord(fit_messages.kind_tile_no_relief, .{ q + 1, nt });
                all = false;
            }
        }
    }
    return if (all) first else null;
}
