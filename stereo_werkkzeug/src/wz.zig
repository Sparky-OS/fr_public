//! wz: the core from a command line. Every refusal is a sentence on standard error and exit status 1.
//!
//!   wz info FILE.k                     what the file holds, and how it differs from what werkkzeug3 writes today
//!   wz roundtrip FILE.k...             read and write each file; says IDENTICAL or DIFFERENT
//!   wz text FILE.k [--labels]          the whole project as text (standard output)
//!   wz pack FILE.txt OUT.k             text back to a project file
//!   wz textures FILE.k [--all]         the named textures: operators, name, page (--all: also why others are not drawn)
//!   wz graph FILE.k NAME [OUT.stg]     one texture's operators as typed text; with OUT.stg also as a packed graph;
//!                                      a stereo project's picture with its relief and the stereo lines
//!   wz draw FILE.k NAME OUT [options]  draw one texture
//!   wz drawall FILE.k DIR [options]    draw every named texture into DIR, with DIR/index.tsv
//!   wz drawgraph GRAPH OUT [options]   draw typed text or a packed graph
//!   wz stereo FILE.k OUT [options]     draw a stereo document's two eyes, side by side, the left eye first
//!   wz stereograph GRAPH OUT [options] the same for a graph with the stereo texture module's lines (lit, height, depth, edge)
//!                                      (--eye-width N: the width of the eye the picture is shown in; --png: OUT is a
//!                                      stereo PNG with sTER; otherwise the eye's width and the height, then RGBA)
//!   wz material GRAPH OUT [options]    the texture on a lit sphere, plane or cube with its relief, drawn with two
//!                                      cameras: --shape sphere|plane|cube, --size N (one eye's picture, 512),
//!                                      --yaw T --pitch T (turns), --relief R (parts of the radius, 0.06), --repeats N,
//!                                      --relief-from alpha|brightness (without a height line; a modern operator's is its alpha),
//!                                      --quality 1|2, --flat (one camera), --png (a stereo PNG with sTER)
//!   wz place FILE.k|new OUT.k NAME=SCRIPT... [--pair LEFT,RIGHT] [--photograph FILE] [--relief NAME]
//!                                      lay procedures the fitter found on pages of their own (one step each, the page
//!                                      named like the procedure); --pair names two of them as the left and the right
//!                                      eye's procedures, --photograph the stereo photograph they were fitted from;
//!                                      --relief makes the project a picture and its relief: the procedure NAME and the
//!                                      relief its fit laid beside it (NAME.relief), at the fitted relief's levels, with
//!                                      --depth SUNK,POP (pixels for an eye 1920 wide; 10,0 unless given) and
//!                                      --edge cut|wrap (wrap unless given)
//!   wz pnscheck FILE.pns               read a stereo PNG's chunks back: checksums, the mark in its place, each eye's size
//!   wz convert GRAPH OUT               typed text to a packed graph, or a packed graph to typed text
//!   wz script GRAPH OUT.script         typed text or a packed graph as the fitter's script (hexadecimal words)
//!   wz portable FILE.k                 every named texture through both portable forms and back
//!   wz manifest FILE.k [options]       every named texture's checksum as this build draws it (standard output)
//!   wz verify FILE.k MANIFEST [opts]   draw every texture the manifest names and compare the pictures' SHA-256
//!                                      (--control: one bit of one picture is flipped first, so the check must fail)
//!   wz fontindex [NAME=FOLDER ...]     the font index on standard output: one line for every face of every font
//!                                      file under the folders (the fitter's own indexer). Without a folder: this
//!                                      machine's font folders, as source "machine"
//!   wz fonts [--drawings]              the fonts of the index in use: key, licence class as the font states it, how
//!                                      much of the font is drawings; fonts of drawings first (--drawings: only those)
//!   wz font KEY                        what a document keeps about a font: its PostScript name, its file's SHA-256,
//!                                      its licence class, whose work it is
//!   wz glyphs KEY [--drawings] [--from N] [--count N]
//!                                      the characters a font maps, with the names the font gives their glyphs
//!   wz seed KEY CHARACTER [--fill F] [--form N] [--side N]
//!                                      a glyph as a seed: the typed graph of a Text that draws it centred, white on
//!                                      black, and what it costs in bytes. CHARACTER is U+2744, a number, or the
//!                                      character itself; --fill is the ink's share of the picture's side (0.75)
//!   wz classes                         the operator table
//!   wz messages                        every sentence this program can say: number, tab, template with %1 %2 ...
//!                                      (the catalogue translations are made from; read out of the program itself)
//!   wz partners [CHOICE] [--settings FILE]
//!                                      how AI partners work on the person's projects. Without CHOICE: the kept
//!                                      choice and the three ways offered. CHOICE is apply-and-show, suggest-only,
//!                                      ask-each-time, or forget. Only the person runs this; no partner tool does.
//!   wz edits FILE.k SEED COUNT         COUNT random steps by a person and a partner, written, undone and redone
//!                                      (--control: one change is made behind the journal's back, so the check must fail)
//! options: --mb N (memory limit, 256), --seconds S (time limit, 30), --apart (draw in a process of its own),
//!          --canvas N (the side operators without a size of their own are drawn at, 512),
//!          --bits N (8 or 16 bits a channel in the picture written, 8),
//!          --text-hands-on (a Text operator hands its input on; said in the output), --png (OUT is a PNG;
//!          otherwise width and height as two 32-bit numbers, then RGB bytes),
//!          --fonts FILE (the font index a Text draws with; SWZ_FONTINDEX in the environment says the same)
const std = @import("std");
const msg = @import("msg.zig");
const kfile = @import("kfile.zig");
const ktext = @import("ktext.zig");
const journal = @import("journal.zig");
const graph = @import("graph.zig");
const stg = @import("stg.zig");
const render = @import("render.zig");
const stereo = @import("stereo.zig");
const material = @import("material.zig");
const table = @import("table.zig");
const fit = @import("fit.zig");
const fonts = @import("fonts.zig");
const capi = @import("capi.zig");
const help = @import("help.zig");

const alloc = std.heap.c_allocator;

extern "c" fn fopen(path: [*:0]const u8, mode: [*:0]const u8) ?*anyopaque;
extern "c" fn fclose(f: *anyopaque) c_int;
extern "c" fn fread(p: [*]u8, size: usize, n: usize, f: *anyopaque) usize;
extern "c" fn fwrite(p: [*]const u8, size: usize, n: usize, f: *anyopaque) usize;
extern "c" fn fseek(f: *anyopaque, off: c_long, whence: c_int) c_int;
extern "c" fn ftell(f: *anyopaque) c_long;
extern "c" fn fflush(f: ?*anyopaque) c_int;
extern "c" fn getenv(name: [*:0]const u8) ?[*:0]const u8;
extern "c" fn rename(from: [*:0]const u8, to: [*:0]const u8) c_int;
extern "c" fn mkdir(path: [*:0]const u8, mode: c_uint) c_int;
extern "c" var stderr: *anyopaque;
extern "c" var stdout: *anyopaque;

fn out(comptime fmt: []const u8, args: anytype) void {
    var b: [2048]u8 = undefined;
    const s = std.fmt.bufPrint(&b, fmt ++ "\n", args) catch "(a line too long to print)\n";
    _ = fwrite(s.ptr, 1, s.len, stdout);
}
fn err(comptime fmt: []const u8, args: anytype) void {
    var b: [2048]u8 = undefined;
    const s = std.fmt.bufPrint(&b, "wz: " ++ fmt ++ "\n", args) catch "wz: (a message too long to print)\n";
    _ = fwrite(s.ptr, 1, s.len, stderr);
}
fn refused() u8 {
    err("{s}", .{msg.text()});
    return 1;
}

fn readFile(path: []const u8) ?[]u8 {
    var pb: [4096]u8 = undefined;
    const p = std.fmt.bufPrintZ(&pb, "{s}", .{path}) catch return null;
    const f = fopen(p.ptr, "rb") orelse return null;
    defer _ = fclose(f);
    if (fseek(f, 0, 2) != 0) return null;
    const size = ftell(f);
    if (size < 0) return null;
    const n: usize = @intCast(size);
    _ = fseek(f, 0, 0);
    const buf = alloc.alloc(u8, @max(n, 1)) catch return null;
    if (fread(buf.ptr, 1, n, f) != n) return null;
    return buf[0..n];
}

fn writeFile(path: []const u8, data: []const u8) bool {
    var pb: [4096]u8 = undefined;
    const p = std.fmt.bufPrintZ(&pb, "{s}", .{path}) catch return false;
    const f = fopen(p.ptr, "wb") orelse return false;
    const good = fwrite(data.ptr, 1, data.len, f) == data.len;
    return fclose(f) == 0 and good;
}

fn load(path: []const u8) ?kfile.Doc {
    const bytes = readFile(path) orelse {
        err("cannot read {s}", .{path});
        return null;
    };
    defer alloc.free(bytes);
    return kfile.read(alloc, bytes) catch {
        err("{s}: {s}", .{ path, msg.text() });
        return null;
    };
}

// ---- a PNG without compression (stored blocks), enough to look at a picture ---------------------------------------
fn png(a: std.mem.Allocator, w: u32, h: u32, rgba: []const u8) ?[]u8 {
    const row = @as(usize, w) * 3 + 1;
    const raw_len = row * h;
    var o: std.ArrayList(u8) = .empty;
    const crc = std.hash.Crc32;
    const chunk = struct {
        fn f(list: *std.ArrayList(u8), al: std.mem.Allocator, kind: *const [4]u8, data: []const u8) bool {
            var b: [4]u8 = undefined;
            std.mem.writeInt(u32, &b, @intCast(data.len), .big);
            list.appendSlice(al, &b) catch return false;
            list.appendSlice(al, kind) catch return false;
            list.appendSlice(al, data) catch return false;
            var c = crc.init();
            c.update(kind);
            c.update(data);
            std.mem.writeInt(u32, &b, c.final(), .big);
            list.appendSlice(al, &b) catch return false;
            return true;
        }
    }.f;
    o.appendSlice(a, "\x89PNG\r\n\x1a\n") catch return null;
    var ihdr: [13]u8 = undefined;
    std.mem.writeInt(u32, ihdr[0..4], w, .big);
    std.mem.writeInt(u32, ihdr[4..8], h, .big);
    ihdr[8..13].* = .{ 8, 2, 0, 0, 0 };
    if (!chunk(&o, a, "IHDR", &ihdr)) return null;
    var z: std.ArrayList(u8) = .empty;
    defer z.deinit(a);
    z.appendSlice(a, &.{ 0x78, 0x01 }) catch return null;
    const raw = a.alloc(u8, raw_len) catch return null;
    defer a.free(raw);
    for (0..h) |y| {
        raw[y * row] = 0;
        for (0..w) |x| @memcpy(raw[y * row + 1 + x * 3 ..][0..3], rgba[(y * w + x) * 4 ..][0..3]);
    }
    var at: usize = 0;
    while (at < raw_len) {
        const n = @min(raw_len - at, 65535);
        var hd: [5]u8 = undefined;
        hd[0] = if (at + n == raw_len) 1 else 0;
        std.mem.writeInt(u16, hd[1..3], @intCast(n), .little);
        std.mem.writeInt(u16, hd[3..5], ~@as(u16, @intCast(n)), .little);
        z.appendSlice(a, &hd) catch return null;
        z.appendSlice(a, raw[at .. at + n]) catch return null;
        at += n;
    }
    var ad: [4]u8 = undefined;
    std.mem.writeInt(u32, &ad, std.hash.Adler32.hash(raw), .big);
    z.appendSlice(a, &ad) catch return null;
    if (!chunk(&o, a, "IDAT", z.items)) return null;
    if (!chunk(&o, a, "IEND", "")) return null;
    return o.toOwnedSlice(a) catch null;
}

const Opts = struct {
    lim: render.Limits = .{},
    apart: bool = false,
    as_png: bool = false,
    all: bool = false,
    labels: bool = false,
    control: bool = false,
    eye_width: u32 = 0,
    view: material.View = .{},
    relief_from: u32 = 0,
    pair: []const u8 = "",
    photograph: []const u8 = "",
    relief: []const u8 = "",
    depth: [2]f32 = .{ 10, 0 },
    edge_cut: bool = false,
    drawings: bool = false,
    from: u32 = 0,
    count: u32 = 0,
    fill: f32 = 0.75,
    form: u32 = 1,
    side: u32 = 512,
    rest: [8][]const u8 = undefined,
    n: usize = 0,
};

fn options(args: []const []const u8) ?Opts {
    var o: Opts = .{};
    var i: usize = 0;
    while (i < args.len) : (i += 1) {
        const a = args[i];
        if (std.mem.eql(u8, a, "--mb") or std.mem.eql(u8, a, "--seconds")) {
            if (i + 1 >= args.len) {
                err("{s} needs a number", .{a});
                return null;
            }
            i += 1;
            if (a[2] == 'm') {
                o.lim.memory_mb = std.fmt.parseInt(u32, args[i], 10) catch {
                    err("--mb {s}: not a whole number", .{args[i]});
                    return null;
                };
            } else o.lim.seconds = std.fmt.parseFloat(f64, args[i]) catch {
                err("--seconds {s}: not a number", .{args[i]});
                return null;
            };
        } else if (std.mem.eql(u8, a, "--eye-width")) {
            if (i + 1 >= args.len) {
                err("{s} needs a number", .{a});
                return null;
            }
            i += 1;
            o.eye_width = std.fmt.parseInt(u32, args[i], 10) catch {
                err("--eye-width {s}: not a whole number", .{args[i]});
                return null;
            };
        } else if (std.mem.eql(u8, a, "--canvas")) {
            if (i + 1 >= args.len) {
                err("{s} needs a number", .{a});
                return null;
            }
            i += 1;
            o.lim.canvas = std.fmt.parseInt(u32, args[i], 10) catch {
                err("--canvas {s}: not a whole number", .{args[i]});
                return null;
            };
        } else if (std.mem.eql(u8, a, "--relief")) {
            if (i + 1 >= args.len) {
                err("{s} needs the name of a placed procedure", .{a});
                return null;
            }
            i += 1;
            o.relief = args[i];
        } else if (std.mem.eql(u8, a, "--depth")) {
            if (i + 1 >= args.len) {
                err("{s} needs SUNK,POP", .{a});
                return null;
            }
            i += 1;
            const comma = std.mem.indexOfScalar(u8, args[i], ',') orelse {
                err("--depth {s}: write SUNK,POP (pixels behind and in front of the surface for an eye 1920 wide)", .{args[i]});
                return null;
            };
            for ([2][]const u8{ args[i][0..comma], args[i][comma + 1 ..] }, 0..) |t, k| {
                o.depth[k] = std.fmt.parseFloat(f32, t) catch {
                    err("--depth {s}: {s} is not a number", .{ args[i], t });
                    return null;
                };
                if (o.depth[k] < 0) {
                    err("--depth {s}: pixels behind and in front are not negative", .{args[i]});
                    return null;
                }
            }
        } else if (std.mem.eql(u8, a, "--edge")) {
            if (i + 1 >= args.len) {
                err("{s} needs cut or wrap", .{a});
                return null;
            }
            i += 1;
            if (std.mem.eql(u8, args[i], "cut")) o.edge_cut = true else if (std.mem.eql(u8, args[i], "wrap")) o.edge_cut = false else {
                err("--edge {s}: cut or wrap", .{args[i]});
                return null;
            }
        } else if (std.mem.eql(u8, a, "--pair") or std.mem.eql(u8, a, "--photograph")) {
            if (i + 1 >= args.len) {
                err("{s} needs a value", .{a});
                return null;
            }
            i += 1;
            if (a[3] == 'a') o.pair = args[i] else o.photograph = args[i];
        } else if (std.mem.eql(u8, a, "--fonts")) {
            if (i + 1 >= args.len) {
                err("{s} needs a font index file", .{a});
                return null;
            }
            i += 1;
            fonts.useIndex(args[i]);
        } else if (std.mem.eql(u8, a, "--drawings")) {
            o.drawings = true;
        } else if (std.mem.eql(u8, a, "--from") or std.mem.eql(u8, a, "--count") or std.mem.eql(u8, a, "--form") or std.mem.eql(u8, a, "--side")) {
            if (i + 1 >= args.len) {
                err("{s} needs a number", .{a});
                return null;
            }
            i += 1;
            const v = std.fmt.parseInt(u32, args[i], 10) catch {
                err("{s} {s}: not a whole number", .{ a, args[i] });
                return null;
            };
            if (a[3] == 'r') o.from = v else if (a[2] == 'c') o.count = v else if (a[2] == 's') o.side = v else o.form = v;
        } else if (std.mem.eql(u8, a, "--fill")) {
            if (i + 1 >= args.len) {
                err("{s} needs a number", .{a});
                return null;
            }
            i += 1;
            o.fill = std.fmt.parseFloat(f32, args[i]) catch {
                err("--fill {s}: not a number", .{args[i]});
                return null;
            };
        } else if (std.mem.eql(u8, a, "--apart")) {
            o.apart = true;
        } else if (std.mem.eql(u8, a, "--text-hands-on")) {
            o.lim.text = .hand_on;
        } else if (std.mem.eql(u8, a, "--flat")) {
            o.view.two_cameras = false;
        } else if (std.mem.eql(u8, a, "--shape") or std.mem.eql(u8, a, "--size") or std.mem.eql(u8, a, "--yaw") or std.mem.eql(u8, a, "--pitch") or
            std.mem.eql(u8, a, "--relief") or std.mem.eql(u8, a, "--relief-from") or std.mem.eql(u8, a, "--repeats") or std.mem.eql(u8, a, "--quality"))
        {
            if (i + 1 >= args.len) {
                err("{s} needs a value", .{a});
                return null;
            }
            i += 1;
            const v = args[i];
            var good = true;
            if (std.mem.eql(u8, a, "--shape")) {
                if (std.mem.eql(u8, v, "sphere")) o.view.shape = .sphere else if (std.mem.eql(u8, v, "plane")) o.view.shape = .plane else if (std.mem.eql(u8, v, "cube")) o.view.shape = .cube else good = false;
            } else if (std.mem.eql(u8, a, "--size")) {
                // WIDTH or WIDTHxHEIGHT of one eye's picture
                const x = std.mem.indexOfScalar(u8, v, 'x');
                o.view.eye_w = std.fmt.parseInt(u32, if (x) |k| v[0..k] else v, 10) catch 0;
                o.view.h = if (x) |k| (std.fmt.parseInt(u32, v[k + 1 ..], 10) catch 0) else o.view.eye_w;
                good = o.view.eye_w != 0 and o.view.h != 0;
            } else if (std.mem.eql(u8, a, "--yaw")) {
                o.view.yaw = std.fmt.parseFloat(f32, v) catch std.math.nan(f32);
            } else if (std.mem.eql(u8, a, "--pitch")) {
                o.view.pitch = std.fmt.parseFloat(f32, v) catch std.math.nan(f32);
            } else if (std.mem.eql(u8, a, "--relief")) {
                o.view.relief = std.fmt.parseFloat(f32, v) catch std.math.nan(f32);
            } else if (std.mem.eql(u8, a, "--relief-from")) {
                if (std.mem.eql(u8, v, "alpha")) o.relief_from = 2 else if (std.mem.eql(u8, v, "brightness")) o.relief_from = 1 else good = false;
            } else if (std.mem.eql(u8, a, "--repeats")) {
                o.view.repeats = std.fmt.parseInt(u32, v, 10) catch 0;
            } else o.view.quality = std.fmt.parseInt(u32, v, 10) catch 0;
            if (!good) {
                err("{s} {s}: --shape is sphere, plane or cube; --size is WIDTH or WIDTHxHEIGHT of one eye's picture; --relief-from is alpha or brightness", .{ a, v });
                return null;
            }
        } else if (std.mem.eql(u8, a, "--bits")) {
            i += 1;
            if (i >= args.len) {
                err("--bits needs 8 or 16", .{});
                return null;
            }
            // a number the core does not give comes back as the core's own sentence
            o.lim.bits = std.fmt.parseInt(u8, args[i], 10) catch 255;
        } else if (std.mem.eql(u8, a, "--png")) {
            o.as_png = true;
        } else if (std.mem.eql(u8, a, "--all")) {
            o.all = true;
        } else if (std.mem.eql(u8, a, "--labels")) {
            o.labels = true;
        } else if (std.mem.eql(u8, a, "--control")) {
            o.control = true;
        } else if (std.mem.startsWith(u8, a, "--")) {
            put(stderr, help.notOption(alloc, a, "wz") catch "wz: (an option it does not have)\n");
            return null;
        } else {
            if (o.n == o.rest.len) {
                err("too many arguments", .{});
                return null;
            }
            o.rest[o.n] = a;
            o.n += 1;
        }
    }
    return o;
}

fn savePicture(path: []const u8, pic: *const render.Picture, as_png: bool) bool {
    if (pic.bits == 16) {
        // sixteen bits: a PNG of sixteen bits a channel (sBIT says fifteen are significant), or width and height
        // and then red, green and blue as two bytes each, the low byte first
        const n = @as(usize, pic.w) * pic.h;
        var b: []u8 = undefined;
        if (as_png) {
            b = stereo.pngBits(alloc, pic.w, pic.h, pic.rgba, 16) catch {
                err("out of memory for {s}", .{path});
                return false;
            };
        } else {
            b = alloc.alloc(u8, 8 + n * 6) catch {
                err("out of memory for {s}", .{path});
                return false;
            };
            std.mem.writeInt(i32, b[0..4], @intCast(pic.w), .little);
            std.mem.writeInt(i32, b[4..8], @intCast(pic.h), .little);
            for (0..n) |i| @memcpy(b[8 + i * 6 ..][0..6], pic.rgba[i * 8 ..][0..6]);
        }
        defer alloc.free(b);
        if (!writeFile(path, b)) {
            err("cannot write {s}", .{path});
            return false;
        }
        return true;
    }
    if (as_png) {
        const b = png(alloc, pic.w, pic.h, pic.rgba) orelse {
            err("out of memory for {s}", .{path});
            return false;
        };
        defer alloc.free(b);
        if (!writeFile(path, b)) {
            err("cannot write {s}", .{path});
            return false;
        }
        return true;
    }
    const n = @as(usize, pic.w) * pic.h;
    const b = alloc.alloc(u8, 8 + n * 3) catch {
        err("out of memory for {s}", .{path});
        return false;
    };
    defer alloc.free(b);
    std.mem.writeInt(i32, b[0..4], @intCast(pic.w), .little);
    std.mem.writeInt(i32, b[4..8], @intCast(pic.h), .little);
    for (0..n) |i| @memcpy(b[8 + i * 3 ..][0..3], pic.rgba[i * 4 ..][0..3]);
    if (!writeFile(path, b)) {
        err("cannot write {s}", .{path});
        return false;
    }
    return true;
}

/// SHA-256 of a picture: width and height as two 32-bit little-endian numbers, then every pixel's red, green,
/// blue and, when with_alpha, alpha.
fn pictureHash(pic: *const render.Picture, with_alpha: bool) [64]u8 {
    var h = std.crypto.hash.sha2.Sha256.init(.{});
    var hd: [8]u8 = undefined;
    std.mem.writeInt(i32, hd[0..4], @intCast(pic.w), .little);
    std.mem.writeInt(i32, hd[4..8], @intCast(pic.h), .little);
    h.update(&hd);
    if (with_alpha) {
        h.update(pic.rgba);
    } else {
        var i: usize = 0;
        const px = @as(usize, pic.w) * pic.h;
        while (i < px) : (i += 1) h.update(pic.rgba[i * 4 ..][0..3]);
    }
    var dig: [32]u8 = undefined;
    h.final(&dig);
    return std.fmt.bytesToHex(dig, .lower);
}

fn drawOne(f: *const graph.Flat, o: *const Opts) msg.Refused!render.Picture {
    return if (o.apart) render.drawApart(alloc, f, o.lim) else render.draw(alloc, f, o.lim);
}

fn said(pic: *const render.Picture, what: []const u8) void {
    var note: [120]u8 = undefined;
    const t: []const u8 = if (pic.text_handed_on != 0) (std.fmt.bufPrint(&note, "; {d} Text operator(s) NOT drawn, their input handed on", .{pic.text_handed_on}) catch "") else "";
    out("drew {s}: {d} operators, {d}x{d}, {d:.3} s, at most {d} MB of pictures at once{s}", .{ what, pic.ops, pic.w, pic.h, pic.seconds, (pic.peak_bytes + (1 << 20) - 1) >> 20, t });
    sayNotes();
}

/// What the last drawing said beside its picture (the fonts that drew its texts), one line each.
fn sayNotes() void {
    var it = std.mem.splitScalar(u8, render.notes(), '\n');
    while (it.next()) |line| {
        if (line.len != 0) out("note: {s}", .{line});
    }
    // with SWZ_NOTE_RECORDS in the environment, each note once more without a language: its number in the
    // catalogue (wz messages) and its values, as a front end receives them
    if (getenv("SWZ_NOTE_RECORDS") != null) {
        var recs = std.mem.splitScalar(u8, render.noteRecords(), '\n');
        while (recs.next()) |line| {
            if (line.len != 0) out("record: {s}", .{line});
        }
    }
}

fn findTexture(d: *const kfile.Doc, net: *const graph.Net, name: []const u8) ?u32 {
    return net.store(d, name) orelse {
        err("no operator is named \"{s}\"", .{name});
        return null;
    };
}

// ---- random changes, undone ------------------------------------------------------------------------------------------

const Rng = struct {
    s: u64,
    fn next(r: *Rng) u64 {
        r.s ^= r.s << 13;
        r.s ^= r.s >> 7;
        r.s ^= r.s << 17;
        return r.s;
    }
    fn below(r: *Rng, n: usize) usize {
        return @intCast(r.next() % @as(u64, @intCast(@max(n, 1))));
    }
};

fn edits(path: []const u8, seed: u64, count: usize, control: bool) u8 {
    const original = readFile(path) orelse {
        err("cannot read {s}", .{path});
        return 1;
    };
    const doc = kfile.read(alloc, original) catch return refused();
    var s = journal.Session.init(doc);
    defer s.deinit();
    s.partner_mode = .apply_and_show;
    var r: Rng = .{ .s = seed *% 0x9e3779b97f4a7c15 +% 0x1234567 };
    var kinds = [_]usize{0} ** 12;
    var refusals: usize = 0;
    var by_partner: usize = 0;
    var steps: usize = 0;
    const bitmap_classes = [_]u32{ 0x21, 0x22, 0x23, 0x24, 0x29, 0x2b, 0x2c, 0x32, 0x34, 0x35, 0x39, 0x3d };
    for (0..count) |_| {
        const partner = r.below(3) == 0;
        s.begin(if (partner) .partner else .person, if (partner) "a partner" else "a person", "a random change") catch return refused();
        const in_step = 1 + r.below(3);
        var bad = false;
        for (0..in_step) |_| {
            const d = &s.doc;
            const n = d.ops.items.len;
            const k = r.below(12);
            kinds[k] += 1;
            const pick: ?u32 = if (n != 0) d.ops.items[r.below(n)].id else null;
            const res: msg.Refused!void = switch (k) {
                0, 1 => if (pick) |id| blk: {
                    const o = d.ops.items[d.indexOfId(id).?];
                    if (o.words.len == 0) break :blk {};
                    var v: [4]u32 = undefined;
                    const first = r.below(o.words.len);
                    const cnt = @min(1 + r.below(4), o.words.len - first);
                    for (v[0..cnt]) |*x| x.* = @truncate(r.next());
                    break :blk s.setWords(id, first, v[0..cnt]);
                } else {},
                2 => if (pick) |id| blk: {
                    var nb: [40]u8 = undefined;
                    const nm = std.fmt.bufPrint(&nb, "r{x}", .{r.next() & 0xffffff}) catch unreachable;
                    break :blk s.setName(id, nm);
                } else {},
                3 => if (pick) |id| s.place(id, @intCast(r.below(60)), @intCast(r.below(110)), @intCast(1 + r.below(9))) else {},
                4 => if (pick) |id| s.setBypass(id, r.below(2) == 0) else {},
                5 => if (pick) |id| s.setHide(id, r.below(2) == 0) else {},
                6 => if (pick) |id| s.removeOp(id) else {},
                7, 8 => blk: {
                    const cls = table.byId(bitmap_classes[r.below(bitmap_classes.len)]).?;
                    var w: [64]u32 = undefined;
                    const nw = kfile.convData(cls.conv);
                    table.defaultWords(cls, w[0..nw]);
                    _ = s.addOp(.{ .class = cls.id, .conv = cls.conv, .page = @intCast(r.below(d.pages.items.len)), .x = @intCast(r.below(60)), .y = @intCast(r.below(110)), .width = 3, .words = w[0..nw] }) catch |e| break :blk e;
                },
                9 => blk: {
                    var nb: [40]u8 = undefined;
                    const nm = std.fmt.bufPrint(&nb, "page {x}", .{r.next() & 0xffff}) catch unreachable;
                    _ = s.addPage(nm) catch |e| break :blk e;
                },
                10 => if (r.below(4) == 0) s.removePage(@intCast(r.below(d.pages.items.len))) else s.renamePage(@intCast(r.below(d.pages.items.len)), "renamed"),
                else => if (pick) |id| blk: {
                    const o = d.ops.items[d.indexOfId(id).?];
                    if (o.links.len != 0) break :blk s.setLink(id, r.below(o.links.len), "somewhere");
                    if (o.strings.len != 0) break :blk s.setString(id, r.below(o.strings.len), "some text");
                } else {},
            };
            res catch {
                refusals += 1;
                bad = r.below(2) == 0;
            };
        }
        if (bad) {
            // a refused change in a step: half the time the whole step is taken back
            s.cancel() catch return refused();
            continue;
        }
        const c = s.commit() catch return refused();
        if (c != .nothing) {
            steps += 1;
            if (partner) by_partner += 1;
        }
        // now and then, go back a few steps and forward again, or back and on with something new
        if (r.below(10) == 0 and s.applied > 2) {
            const back = 1 + r.below(@min(s.applied, 5));
            for (0..back) |_| s.undo() catch return refused();
            if (r.below(2) == 0) for (0..back) |_| s.redo() catch return refused();
        }
    }
    if (control and s.doc.ops.items.len != 0) {
        // the control: one change made behind the journal's back, which no undo can take back
        const o = &s.doc.ops.items[r.below(s.doc.ops.items.len)];
        o.x +%= 1;
    }
    const edited = kfile.write(&s.doc) catch return refused();
    // what was written reads back as the same document
    var again = kfile.read(alloc, edited) catch {
        err("the changed document does not read back: {s}", .{msg.text()});
        return 1;
    };
    const edited2 = kfile.write(&again) catch return refused();
    again.deinit();
    const reread_same = std.mem.eql(u8, edited, edited2);
    const kept = s.applied;
    while (s.applied > 0) s.undo() catch return refused();
    const undone = kfile.write(&s.doc) catch return refused();
    const undo_same = std.mem.eql(u8, undone, original);
    for (0..kept) |_| s.redo() catch return refused();
    const redone = kfile.write(&s.doc) catch return refused();
    const redo_same = std.mem.eql(u8, redone, edited);
    var persons: usize = 0;
    var partners: usize = 0;
    for (s.steps.items) |st| {
        if (st.kind == .partner) partners += 1 else persons += 1;
    }
    out("{s}: {d} steps asked{s}, {d} changes refused with a sentence, {d} steps in the journal at the end ({d} by a person, {d} by a partner); changed file {d} bytes ({s} the original)", .{
        path, count, if (control) " and one change made behind the journal's back (the control: all undone must come out DIFFERENT)" else "", refusals, s.steps.items.len, persons, partners, edited.len, if (std.mem.eql(u8, edited, original)) "the same as" else "differs from",
    });
    out("  written and read again: {s}; all undone: {s}; all done again: {s}", .{
        if (reread_same) "IDENTICAL" else "DIFFERENT", if (undo_same) "IDENTICAL to the original" else "DIFFERENT from the original", if (redo_same) "IDENTICAL to the changed file" else "DIFFERENT from the changed file",
    });
    return if (reread_same and undo_same and redo_same) 0 else 1;
}

// ---- the person's choice of how partners work ------------------------------------------------------------------------
// Kept in the settings file the editor will share (KConfig's form: group [Partners], key Mode), so that the
// choice is made once and stays. Nothing here or in the partners' server presets it.

const partner_ways = [_]struct { arg: []const u8, key: []const u8, says: []const u8 }{
    .{ .arg = "apply-and-show", .key = "ApplyAndShow", .says = "a partner's step is applied and shown under its name; you undo it like any other step" },
    .{ .arg = "suggest-only", .key = "SuggestOnly", .says = "a partner's step is kept as a suggestion; the project changes only when you take it" },
    .{ .arg = "ask-each-time", .key = "AskEachTime", .says = "you are asked about each step of a partner when it is made, and take it or drop it" },
};

fn settingsPath(buf: []u8) ?[]const u8 {
    if (getenv("XDG_CONFIG_HOME")) |x| {
        const v = std.mem.sliceTo(x, 0);
        if (v.len != 0) return std.fmt.bufPrint(buf, "{s}/stereowerkkzeugrc", .{v}) catch null;
    }
    if (getenv("HOME")) |h| {
        const v = std.mem.sliceTo(h, 0);
        if (v.len != 0) return std.fmt.bufPrint(buf, "{s}/.config/stereowerkkzeugrc", .{v}) catch null;
    }
    return null;
}

/// The value of Mode in [Partners], or null when the file or the key is not there.
fn keptWay(text: []const u8) ?[]const u8 {
    var in_group = false;
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| {
        const line = std.mem.trim(u8, raw, " \t\r");
        if (line.len == 0 or line[0] == '#') continue;
        if (line[0] == '[') {
            in_group = std.mem.eql(u8, line, "[Partners]");
            continue;
        }
        if (!in_group) continue;
        const eq = std.mem.indexOfScalar(u8, line, '=') orelse continue;
        if (std.mem.eql(u8, std.mem.trim(u8, line[0..eq], " \t"), "Mode")) return std.mem.trim(u8, line[eq + 1 ..], " \t");
    }
    return null;
}

/// The settings text with Mode set to `key`, or with the Mode line gone when key is null. Every other line stays.
fn withWay(a: std.mem.Allocator, text: []const u8, key: ?[]const u8) ?[]u8 {
    var o: std.ArrayList(u8) = .empty;
    var in_group = false;
    var done = false;
    var lines = std.mem.splitScalar(u8, text, '\n');
    var first = true;
    while (lines.next()) |raw| {
        if (lines.peek() == null and raw.len == 0) break; // the text ended with a newline
        const line = std.mem.trim(u8, raw, " \t\r");
        const is_group = line.len != 0 and line[0] == '[';
        if (is_group and in_group and !done) { // leaving [Partners] without having met Mode
            if (key) |k| o.print(a, "Mode={s}\n", .{k}) catch return null;
            done = true;
        }
        if (is_group) in_group = std.mem.eql(u8, line, "[Partners]");
        if (in_group and !is_group) {
            if (std.mem.indexOfScalar(u8, line, '=')) |eq| {
                if (std.mem.eql(u8, std.mem.trim(u8, line[0..eq], " \t"), "Mode")) {
                    if (!done) {
                        if (key) |k| o.print(a, "Mode={s}\n", .{k}) catch return null;
                    }
                    done = true;
                    continue;
                }
            }
        }
        o.appendSlice(a, raw) catch return null;
        o.append(a, '\n') catch return null;
        first = false;
    }
    if (!done) {
        if (key) |k| {
            if (!in_group) {
                if (!first) o.append(a, '\n') catch return null;
                o.appendSlice(a, "[Partners]\n") catch return null;
            }
            o.print(a, "Mode={s}\n", .{k}) catch return null;
        }
    }
    return o.items;
}

fn partnersCommand(args: []const []const u8) u8 {
    var choice: ?[]const u8 = null;
    var path_arg: ?[]const u8 = null;
    var i: usize = 0;
    while (i < args.len) : (i += 1) {
        if (std.mem.eql(u8, args[i], "--settings")) {
            if (i + 1 >= args.len) {
                err("--settings needs a file name", .{});
                return 2;
            }
            path_arg = args[i + 1];
            i += 1;
        } else if (choice == null) {
            choice = args[i];
        } else return usage();
    }
    var pb: [4096]u8 = undefined;
    const path = path_arg orelse settingsPath(&pb) orelse {
        err("no settings file can be named: neither XDG_CONFIG_HOME nor HOME is set; name one with --settings FILE", .{});
        return 1;
    };
    const text: []const u8 = readFile(path) orelse "";
    const kept = keptWay(text);
    if (choice == null) {
        if (kept) |k| {
            var known = false;
            for (partner_ways) |w| {
                if (std.mem.eql(u8, w.key, k)) {
                    known = true;
                    out("AI partners work on your projects this way: {s} ({s}).", .{ w.arg, w.says });
                }
            }
            if (!known) out("The settings file names a way this program does not know (\"{s}\"); nothing is assumed, and partners' changes are refused until you choose.", .{k});
        } else out("You have not chosen yet how AI partners work on your projects. Until you choose, their changes are refused.", .{});
        out("The three ways:", .{});
        for (partner_ways) |w| out("  wz partners {s}\t{s}", .{ w.arg, w.says });
        out("  wz partners forget\ttake the choice back; partners' changes are refused again", .{});
        out("The choice is kept in {s} and can be changed at any time.", .{path});
        return 0;
    }
    var key: ?[]const u8 = null;
    var says: []const u8 = "";
    if (!std.mem.eql(u8, choice.?, "forget")) {
        for (partner_ways) |w| {
            if (std.mem.eql(u8, w.arg, choice.?)) {
                key = w.key;
                says = w.says;
            }
        }
        if (key == null) {
            err("\"{s}\" is not one of apply-and-show, suggest-only, ask-each-time, forget", .{choice.?});
            return 2;
        }
    }
    const new_text = withWay(alloc, text, key) orelse {
        err("out of memory", .{});
        return 1;
    };
    // the folder (one level) when it is not there yet, then the file beside itself and renamed over
    if (std.mem.lastIndexOfScalar(u8, path, '/')) |slash| {
        var db: [4096]u8 = undefined;
        if (slash != 0) {
            if (std.fmt.bufPrintZ(&db, "{s}", .{path[0..slash]})) |d| {
                _ = mkdir(d.ptr, 0o700);
            } else |_| {}
        }
    }
    var tb: [4200]u8 = undefined;
    const tmp = std.fmt.bufPrintZ(&tb, "{s}.new", .{path}) catch {
        err("the settings path is too long", .{});
        return 1;
    };
    var fb: [4200]u8 = undefined;
    const final = std.fmt.bufPrintZ(&fb, "{s}", .{path}) catch {
        err("the settings path is too long", .{});
        return 1;
    };
    if (!writeFile(tmp, new_text) or rename(tmp.ptr, final.ptr) != 0) {
        err("the choice could not be kept: {s} cannot be written", .{path});
        return 1;
    }
    if (key != null) out("Kept in {s}: {s}. From now on {s}.", .{ path, choice.?, says }) else out("The choice is taken back in {s}; partners' changes are refused until you choose again.", .{path});
    return 0;
}

/// wz fontindex: the fitter's own indexer over the folders given, or over this machine's font folders.
fn fontIndexCommand(args: []const []const u8) u8 {
    var srcs: [16][*:0]u8 = undefined;
    var n: usize = 0;
    if (args.len == 0) {
        var dirs: [8][512]u8 = undefined;
        const nd = fonts.machineFolders(&dirs);
        for (0..nd) |k| {
            const d = std.mem.sliceTo(&dirs[k], 0);
            srcs[n] = (std.fmt.allocPrintSentinel(alloc, "machine={s}", .{d}, 0) catch return 1).ptr;
            n += 1;
        }
    } else for (args) |a| {
        if (n == srcs.len) {
            err("fontindex takes at most {d} folders", .{srcs.len});
            return 2;
        }
        if (std.mem.indexOfScalar(u8, a, '=') == null) {
            err("fontindex: a source is NAME=FOLDER (machine=/usr/share/fonts), not {s}", .{a});
            return 2;
        }
        srcs[n] = (alloc.dupeZ(u8, a) catch return 1).ptr;
        n += 1;
    }
    return if (fonts.writeIndex(srcs[0..n]) == 0) 0 else 1;
}

fn codePoint(t: []const u8) ?u32 {
    if (t.len > 2 and (t[0] == 'U' or t[0] == 'u') and t[1] == '+') return std.fmt.parseInt(u32, t[2..], 16) catch null;
    if (t.len > 2 and t[0] == '0' and (t[1] == 'x' or t[1] == 'X')) return std.fmt.parseInt(u32, t[2..], 16) catch null;
    const len = std.unicode.utf8ByteSequenceLength(t[0]) catch return null;
    if (len == t.len) return std.unicode.utf8Decode(t) catch null;
    return std.fmt.parseInt(u32, t, 10) catch null;
}

/// wz fonts, wz glyphs, wz seed.
fn fontCommand(cmd: []const u8, a: []const []const u8, o: *const Opts) u8 {
    const is = struct {
        fn f(x: []const u8, y: []const u8) bool {
            return std.mem.eql(u8, x, y);
        }
    }.f;
    const rows = fonts.all();
    if (fonts.indexError().len != 0) {
        err("{s}; make an index with \"wz fontindex > FILE\" and name it with --fonts FILE or SWZ_FONTINDEX", .{fonts.indexError()});
        return 1;
    }
    if (is(cmd, "fonts")) {
        if (a.len != 0) return usage();
        out("# key, the licence class the font itself states, the share of its characters that are drawings, characters, source", .{});
        var shown: usize = 0;
        var drawing_fonts: usize = 0;
        // the fonts of drawings first, the purest first; then the others in the index's order
        for ([_]bool{ true, false }) |want| {
            if (!want and o.drawings) break;
            var done = alloc.alloc(bool, rows.len) catch return 1;
            defer alloc.free(done);
            @memset(done, false);
            while (true) {
                var best: ?usize = null;
                for (rows, 0..) |*r, i| {
                    if (done[i] or r.isDrawing() != want) continue;
                    if (!want) {
                        best = i;
                        break;
                    }
                    if (best == null or r.drawingShare() > rows[best.?].drawingShare()) best = i;
                }
                const i = best orelse break;
                done[i] = true;
                const r = &rows[i];
                out("{s}\t{s}\t{d:.2}\t{d}\t{s}", .{ r.key, fonts.licenceClass(r.licence, r.licence_url), r.drawingShare(), r.chars, r.source });
                shown += 1;
                if (want) drawing_fonts += 1;
            }
        }
        err("{d} fonts in {s}, {d} of them fonts of drawings; {d} listed", .{ rows.len, fonts.indexPath(), drawing_fonts, shown });
        return 0;
    }
    if (is(cmd, "font")) {
        // what a document keeps about a font: one line per value
        if (a.len != 1) return usage();
        const row = fonts.byKey(a[0]) orelse {
            err("the font \"{s}\" is not in the font index {s}", .{ a[0], fonts.indexPath() });
            return 1;
        };
        var rec = fonts.recordOf(alloc, row) catch return refused();
        defer rec.free(alloc);
        inline for (kfile.FontRec.names, 0..) |nm, i| out("{s}\t{s}", .{ nm, rec.f[i] });
        out("path\t{s}", .{row.file});
        return 0;
    }
    if (is(cmd, "glyphs")) {
        if (a.len != 1) return usage();
        const row = fonts.byKey(a[0]) orelse {
            err("the font \"{s}\" is not in the font index {s}", .{ a[0], fonts.indexPath() });
            return 1;
        };
        const buf = alloc.alloc(u32, 70000) catch return 1;
        defer alloc.free(buf);
        const total = fonts.chars(row.key, 0, buf) catch return refused();
        var listed: usize = 0;
        var seen: usize = 0;
        for (buf[0..@min(total, buf.len)]) |cp| {
            if (o.drawings and !fonts.isDrawingChar(cp)) continue;
            seen += 1;
            if (seen <= o.from) continue;
            if (o.count != 0 and listed == o.count) break;
            var nb: [128]u8 = undefined;
            out("U+{X:0>4}\t{s}\t{s}", .{ cp, if (fonts.isDrawingChar(cp)) "drawing" else "letter", fonts.glyphName(row.key, cp, &nb) });
            listed += 1;
        }
        err("{s}: {d} characters, {d} listed", .{ row.key, total, listed });
        return 0;
    }
    // seed
    if (a.len != 2) return usage();
    const row = fonts.byKey(a[0]) orelse {
        err("the font \"{s}\" is not in the font index {s}", .{ a[0], fonts.indexPath() });
        return 1;
    };
    const cp = codePoint(a[1]) orelse {
        err("{s} is not a character: write U+2744, a number, or the character itself", .{a[1]});
        return 2;
    };
    var size_code: u32 = 0;
    while ((@as(u32, 1) << @intCast(size_code)) < o.side and size_code < 13) size_code += 1;
    if ((@as(u32, 1) << @intCast(size_code)) != o.side or o.side < 16 or o.side > 4096) {
        err("--side {d}: a picture's side is a power of two from 16 to 4096", .{o.side});
        return 2;
    }
    var w: [12]u32 = undefined;
    fonts.seedWords(row.key, cp, o.fill, @floatFromInt(o.side), o.form, &w) catch return refused();
    var ch: [4]u8 = undefined;
    const cl = std.unicode.utf8Encode(@intCast(cp), &ch) catch {
        err("U+{X} cannot be written as UTF-8", .{cp});
        return 2;
    };
    var f: graph.Flat = .{ .a = alloc, .owns_words = true };
    defer f.deinit();
    const flat_words = [_]u32{ size_code, size_code, 0xff000000 };
    const fw = alloc.dupe(u32, &flat_words) catch return 1;
    f.nodes.append(alloc, .{ .class = 0x21, .op = 0xffffffff, .words = fw, .first_input = 0, .input_count = 0 }) catch return 1;
    const tw = alloc.dupe(u32, &w) catch return 1;
    var node: graph.Node = .{ .class = table.class_text, .op = 0xffffffff, .words = tw, .first_input = 0, .input_count = 1 };
    node.strings[0] = alloc.dupe(u8, ch[0..cl]) catch return 1;
    node.strings[1] = alloc.dupe(u8, row.key) catch return 1;
    f.nodes.append(alloc, node) catch return 1;
    f.inputs.append(alloc, 0) catch return 1;
    f.top = 1;
    const typed = stg.printText(&f) catch return refused();
    _ = fwrite(typed.ptr, 1, typed.len, stdout);
    const packed_bytes = stg.pack(&f) catch return refused();
    var nb: [128]u8 = undefined;
    err("the seed: U+{X:0>4} \"{s}\" of {s} ({s}), {d} bytes as a packed graph with its Flat; the Text's own words and strings are {d} bytes", .{ cp, fonts.glyphName(row.key, cp, &nb), row.key, fonts.licenceClass(row.licence, row.licence_url), packed_bytes.len, @as(usize, 48) + cl + row.key.len });
    return 0;
}

/// The command being run, so that a call it does not take shows its own usage.
var current: ?help.Command = null;

fn put(f: *anyopaque, s: []const u8) void {
    _ = fwrite(s.ptr, 1, s.len, f);
}

/// A call the command does not take (or no command at all): its usage on standard error, exit status 2.
fn usage() u8 {
    const shown = if (current) |c| help.wzWrongCall(alloc, c) else help.wzNotCommand(alloc, "");
    put(stderr, shown catch "wz: (the usage could not be said)\n");
    return 2;
}

// Zig's start code gives this main the name each system's C library calls (main on Linux, __main_argc_argv
// for WASI).
pub fn main(init: std.process.Init.Minimal) u8 {
    const argv = init.args.vector;
    var args_buf: [64][]const u8 = undefined;
    const n: usize = @min(argv.len, 64);
    for (0..n) |i| args_buf[i] = std.mem.sliceTo(argv[i], 0);
    const r = run(args_buf[0..n]);
    _ = fflush(null);
    return r;
}

fn run(args: []const []const u8) u8 {
    if (args.len < 2) {
        // no command: how wz is used, and the status of a call wz does not take
        put(stdout, help.wzOverview(alloc) catch return 1);
        return 2;
    }
    const cmd = args[1];
    if (std.mem.eql(u8, cmd, "--help") or std.mem.eql(u8, cmd, "-h") or (std.mem.eql(u8, cmd, "help") and args.len == 2)) {
        put(stdout, help.wzOverview(alloc) catch return 1);
        return 0;
    }
    if (std.mem.eql(u8, cmd, "help")) {
        if (std.mem.eql(u8, args[2], "--manual") and args.len != 4) {
            current = .help;
            return usage();
        }
        if (std.mem.eql(u8, args[2], "--manual")) {
            const program = std.meta.stringToEnum(help.Program, args[3]) orelse {
                err("--manual names wz, swz-mcp or stereowerkkzeug, not {s}", .{args[3]});
                return 2;
            };
            put(stdout, help.manual(alloc, program) catch return 1);
            return 0;
        }
        const asked = std.meta.stringToEnum(help.Command, args[2]) orelse {
            put(stderr, help.wzNotCommand(alloc, args[2]) catch return 1);
            return 2;
        };
        if (args.len != 3) {
            current = .help;
            return usage();
        }
        put(stdout, help.wzCommand(alloc, asked) catch return 1);
        return 0;
    }
    current = std.meta.stringToEnum(help.Command, cmd) orelse {
        put(stderr, help.wzNotCommand(alloc, cmd) catch return 1);
        return 2;
    };
    for (args[2..]) |a| {
        if (std.mem.eql(u8, a, "--help") or std.mem.eql(u8, a, "-h")) {
            put(stdout, help.wzCommand(alloc, current.?) catch return 1);
            return 0;
        }
    }
    const is = struct {
        fn f(x: []const u8, y: []const u8) bool {
            return std.mem.eql(u8, x, y);
        }
    }.f;

    if (is(cmd, "partners")) return partnersCommand(args[2..]);
    if (is(cmd, "fontindex")) return fontIndexCommand(args[2..]);
    if (is(cmd, "fonts") or is(cmd, "glyphs") or is(cmd, "seed") or is(cmd, "font")) {
        const o = options(args[2..]) orelse return usage();
        return fontCommand(cmd, o.rest[0..o.n], &o);
    }
    if (is(cmd, "roundtrip")) {
        var bad: u8 = 0;
        for (args[2..]) |path| {
            const bytes = readFile(path) orelse {
                err("cannot read {s}", .{path});
                bad = 1;
                continue;
            };
            var d = kfile.read(alloc, bytes) catch {
                err("{s}: {s}", .{ path, msg.text() });
                bad = 1;
                continue;
            };
            defer d.deinit();
            const back = kfile.write(&d) catch {
                err("{s}: {s}", .{ path, msg.text() });
                bad = 1;
                continue;
            };
            // and through the text form
            const text = ktext.print(&d, .{}) catch return refused();
            var d2 = ktext.parse(alloc, text) catch {
                err("{s}: its own text does not read back: {s}", .{ path, msg.text() });
                bad = 1;
                continue;
            };
            defer d2.deinit();
            const back2 = kfile.write(&d2) catch return refused();
            const labelled = ktext.print(&d, .{ .labels = true }) catch return refused();
            var d3 = ktext.parse(alloc, labelled) catch {
                err("{s}: its own labelled text does not read back: {s}", .{ path, msg.text() });
                bad = 1;
                continue;
            };
            defer d3.deinit();
            const back3 = kfile.write(&d3) catch return refused();
            const a = std.mem.eql(u8, back, bytes);
            const b = std.mem.eql(u8, back2, bytes);
            const c = std.mem.eql(u8, back3, bytes);
            out("{s} {s}: version {d}, {s}, {d} pages, {d} operators, {d} events, {d} bytes; through text {s} ({d} bytes of text), through labelled text {s}", .{
                if (a) "IDENTICAL" else "DIFFERENT", path,     d.version,                           if (d.outer_nova) "nova form" else "bare form", d.pages.items.len, d.ops.items.len, d.events.items.len, bytes.len,
                if (b) "IDENTICAL" else "DIFFERENT", text.len, if (c) "IDENTICAL" else "DIFFERENT",
            });
            if (!a or !b or !c) bad = 1;
            alloc.free(back);
            alloc.free(back2);
            alloc.free(back3);
            alloc.free(text);
            alloc.free(labelled);
            alloc.free(bytes);
        }
        return bad;
    }

    if (is(cmd, "messages")) {
        var text: ?[*]u8 = null;
        var n: usize = 0;
        if (capi.swz_catalogue(&text, &n) != 0) return refused();
        _ = fwrite(text.?, 1, n, stdout);
        capi.swz_free(text);
        return 0;
    }

    if (is(cmd, "classes")) {
        out("{d} classes and {d} parameter lines from werkkzeug3's WerkClasses[]; {d} operators from Werkkzeug4's wz3_bitmap_ops.ops", .{ table.gen.counts.classes, table.gen.counts.params, table.gen.counts.wz4_ops });
        out("{d} modern operators of the edition, classes 0x{x} to 0x{x} (fitter/pixels/ops, then src/ops)", .{ table.modern.count, table.modern.base, table.modern.base + table.modern.count - 1 });
        out("{d} operators of fr_public pull request #108 by wangxin, classes 0x{x} to 0x{x} (extra/pr108)", .{ table.extra.count, table.extra.base, table.extra.base + table.extra.count - 1 });
        for (table.classes) |c| {
            const drawn: []const u8 = if (c.output != table.kc_bitmap) "" else if (render.draws(c.id)) " drawn" else " REFUSED by name when drawn";
            out("0x{x:0>2} {s}: makes kind {d}, inputs {d}..{d}, convention 0x{x:0>8}, packing \"{s}\", {d} panel lines{s}", .{ c.id, c.name, c.output, c.min_inputs, c.max_inputs, c.conv, c.packing, c.param_count, drawn });
        }
        return 0;
    }

    const o = options(args[2..]) orelse return usage();
    const a = o.rest[0..o.n];

    if (is(cmd, "info")) {
        if (a.len != 1) return usage();
        var d = load(a[0]) orelse return 1;
        defer d.deinit();
        out("{s}: werkkzeug3 project, version {d}, {s}; {d} pages, {d} operators, {d} events, {d} bytes after the document", .{ a[0], d.version, if (d.outer_nova) "nova form" else "bare form", d.pages.items.len, d.ops.items.len, d.events.items.len, d.tail.len });
        var rb: [8192]u8 = undefined;
        const rm = kfile.remarks(&d, &rb);
        if (rm.count == 0) out("it is written the way werkkzeug3 writes it: nothing to remark", .{}) else out("{d} remark(s):\n{s}", .{ rm.count, rb[0..rm.len] });
        var unknown: usize = 0;
        for (d.ops.items) |op| {
            if (table.byId(op.class) == null) unknown += 1;
        }
        if (unknown != 0) out("{d} operators are of a class werkkzeug3's table does not have; they are kept as they are", .{unknown});
        return 0;
    }
    if (is(cmd, "text")) {
        if (a.len != 1) return usage();
        var d = load(a[0]) orelse return 1;
        defer d.deinit();
        const t = ktext.print(&d, .{ .labels = o.labels }) catch return refused();
        _ = fwrite(t.ptr, 1, t.len, stdout);
        return 0;
    }
    if (is(cmd, "pack")) {
        if (a.len != 2) return usage();
        const t = readFile(a[0]) orelse {
            err("cannot read {s}", .{a[0]});
            return 1;
        };
        var d = ktext.parse(alloc, t) catch return refused();
        defer d.deinit();
        const b = kfile.write(&d) catch return refused();
        if (!writeFile(a[1], b)) {
            err("cannot write {s}", .{a[1]});
            return 1;
        }
        out("wrote {s}: {d} bytes, version {d}, {d} pages, {d} operators", .{ a[1], b.len, d.version, d.pages.items.len, d.ops.items.len });
        return 0;
    }
    if (is(cmd, "textures")) {
        if (a.len != 1) return usage();
        var d = load(a[0]) orelse return 1;
        defer d.deinit();
        var net = graph.connect(&d) catch return refused();
        defer net.deinit();
        var drawable: usize = 0;
        var not: usize = 0;
        for (net.stores) |oi| {
            const op = d.ops.items[oi];
            var f = graph.collect(&d, &net, oi) catch {
                // a store of something that is no texture (a mesh, a scene) is not this list's business
                const top_is_texture = blk: {
                    const cls = table.byId(op.class) orelse break :blk false;
                    break :blk cls.output == table.kc_bitmap or cls.output == table.kc_any;
                };
                if (o.all and top_is_texture) out("NOT DRAWN\t{s}\t{s}\t{s}", .{ op.name.text(), d.pages.items[op.page].name.text(), msg.text() });
                not += 1;
                continue;
            };
            defer f.deinit();
            drawable += 1;
            out("{d}\t{s}\t{s}", .{ f.nodes.items.len, op.name.text(), d.pages.items[op.page].name.text() });
        }
        err("{d} named textures can be handed to the drawing code; {d} other named operators (other kinds of things, or not drawable by the editor's rules)", .{ drawable, not });
        return 0;
    }
    if (is(cmd, "graph")) {
        if (a.len != 2 and a.len != 3) return usage();
        var d = load(a[0]) orelse return 1;
        defer d.deinit();
        var net = graph.connect(&d) catch return refused();
        defer net.deinit();
        const root = findTexture(&d, &net, a[1]) orelse return 1;
        // a stereo project's picture carries its relief and the stereo lines (row 1022): `wz stereograph` draws it
        var f = graph.collectStereo(&d, &net, root) catch return refused();
        defer f.deinit();
        const t = stg.printText(&f) catch return refused();
        _ = fwrite(t.ptr, 1, t.len, stdout);
        if (a.len == 3) {
            const b = stg.pack(&f) catch return refused();
            if (!writeFile(a[2], b)) {
                err("cannot write {s}", .{a[2]});
                return 1;
            }
            err("wrote {s}: {d} operators, {d} bytes packed, {d} bytes as text", .{ a[2], f.nodes.items.len, b.len, t.len });
        }
        return 0;
    }
    if (is(cmd, "draw")) {
        if (a.len != 3) return usage();
        var d = load(a[0]) orelse return 1;
        defer d.deinit();
        var net = graph.connect(&d) catch return refused();
        defer net.deinit();
        const root = findTexture(&d, &net, a[1]) orelse return 1;
        var f = graph.collect(&d, &net, root) catch return refused();
        defer f.deinit();
        var pic = drawOne(&f, &o) catch return refused();
        defer pic.deinit();
        if (!savePicture(a[2], &pic, o.as_png)) return 1;
        said(&pic, a[1]);
        return 0;
    }
    if (is(cmd, "drawall")) {
        if (a.len != 2) return usage();
        var d = load(a[0]) orelse return 1;
        defer d.deinit();
        var net = graph.connect(&d) catch return refused();
        defer net.deinit();
        var index: std.ArrayList(u8) = .empty;
        var drawn: usize = 0;
        var refused_n: usize = 0;
        var with_text: usize = 0;
        var k: usize = 0;
        var line: [1400]u8 = undefined;
        for (net.stores) |oi| {
            const op = d.ops.items[oi];
            var f = graph.collect(&d, &net, oi) catch continue;
            defer f.deinit();
            k += 1;
            var pb: [4096]u8 = undefined;
            const path = std.fmt.bufPrint(&pb, "{s}/{d:0>4}.{s}", .{ a[1], k, if (o.as_png) "png" else "raw" }) catch return usage();
            if (drawOne(&f, &o)) |pic_c| {
                var pic = pic_c;
                defer pic.deinit();
                if (!savePicture(path, &pic, o.as_png)) return 1;
                drawn += 1;
                if (pic.text_handed_on != 0) with_text += 1;
                const l = std.fmt.bufPrint(&line, "{d:0>4}\tdrawn\t{s}\t{d}\t{d}\t{d}\t{d}\t\n", .{ k, op.name.text(), f.nodes.items.len, pic.w, pic.h, pic.text_handed_on }) catch return usage();
                index.appendSlice(alloc, l) catch return 1;
            } else |_| {
                refused_n += 1;
                const l = std.fmt.bufPrint(&line, "{d:0>4}\trefused\t{s}\t{d}\t0\t0\t0\t{s}\n", .{ k, op.name.text(), f.nodes.items.len, msg.text() }) catch return usage();
                index.appendSlice(alloc, l) catch return 1;
            }
        }
        var pb: [4096]u8 = undefined;
        const ip = std.fmt.bufPrint(&pb, "{s}/index.tsv", .{a[1]}) catch return usage();
        if (!writeFile(ip, index.items)) {
            err("cannot write {s}", .{ip});
            return 1;
        }
        out("{d} named textures: {d} drawn ({d} of them with Text operators NOT drawn, their input handed on), {d} refused with a sentence; see {s}", .{ k, drawn, with_text, refused_n, ip });
        return 0;
    }
    if (is(cmd, "portable")) {
        if (a.len != 1) return usage();
        var d = load(a[0]) orelse return 1;
        defer d.deinit();
        var net = graph.connect(&d) catch return refused();
        defer net.deinit();
        var total: usize = 0;
        var good: usize = 0;
        var not_portable: usize = 0;
        var wrong: usize = 0;
        var text_bytes: usize = 0;
        var packed_bytes: usize = 0;
        for (net.stores) |oi| {
            var f = graph.collect(&d, &net, oi) catch continue;
            defer f.deinit();
            total += 1;
            const t = stg.printText(&f) catch {
                not_portable += 1;
                out("NOT PORTABLE\t{s}\t{s}", .{ d.ops.items[oi].name.text(), msg.text() });
                continue;
            };
            defer alloc.free(t);
            const p = stg.pack(&f) catch return refused();
            defer alloc.free(p);
            // text read back packs to the same bytes; the bytes read back type the same text
            var f2 = stg.parse(alloc, t) catch {
                wrong += 1;
                out("WRONG\t{s}\tits own typed text is refused: {s}", .{ d.ops.items[oi].name.text(), msg.text() });
                continue;
            };
            defer f2.deinit();
            const p2 = stg.pack(&f2) catch return refused();
            defer alloc.free(p2);
            var f3 = stg.parse(alloc, p) catch {
                wrong += 1;
                out("WRONG\t{s}\tits own packed graph is refused: {s}", .{ d.ops.items[oi].name.text(), msg.text() });
                continue;
            };
            defer f3.deinit();
            const t3 = stg.printText(&f3) catch return refused();
            defer alloc.free(t3);
            if (std.mem.eql(u8, p, p2) and std.mem.eql(u8, t, t3)) {
                good += 1;
                text_bytes += t.len;
                packed_bytes += p.len;
            } else {
                wrong += 1;
                out("WRONG\t{s}\tthe forms do not agree", .{d.ops.items[oi].name.text()});
            }
        }
        out("{d} named textures: {d} through typed text and the packed graph and back, the same both ways ({d} bytes of text, {d} bytes packed); {d} cannot be said in the portable forms; {d} wrong", .{ total, good, text_bytes, packed_bytes, not_portable, wrong });
        return if (wrong == 0) 0 else 1;
    }
    if (is(cmd, "manifest")) {
        if (a.len != 1) return usage();
        var d = load(a[0]) orelse return 1;
        defer d.deinit();
        var net = graph.connect(&d) catch return refused();
        defer net.deinit();
        out("# The named textures of a werkkzeug3 project as this build draws them, one line each: SHA-256 of the", .{});
        out("# picture (width and height as two 32-bit little-endian numbers, then red, green, blue and alpha of every", .{});
        out("# pixel), the number of Text operators handed on, the number of operators, and the texture's name.", .{});
        out("# Latin-1, tab separated. Made by `wz manifest`; `wz verify` draws again and compares.", .{});
        out("# checksum: rgba", .{});
        var drawn: usize = 0;
        var failed: usize = 0;
        for (net.stores) |oi| {
            const op = d.ops.items[oi];
            var f = graph.collect(&d, &net, oi) catch continue; // not a texture the editor's rules draw: `wz textures --all` says why
            defer f.deinit();
            var pic = drawOne(&f, &o) catch {
                failed += 1;
                err("{s}: {s}", .{ op.name.text(), msg.text() });
                continue;
            };
            defer pic.deinit();
            drawn += 1;
            out("{s}\t{d}\t{d}\t{s}", .{ pictureHash(&pic, true), pic.text_handed_on, pic.ops, op.name.text() });
        }
        err("{d} textures drawn, {d} refused", .{ drawn, failed });
        return if (failed == 0) 0 else 1;
    }
    if (is(cmd, "verify")) {
        if (a.len != 2) return usage();
        var d = load(a[0]) orelse return 1;
        defer d.deinit();
        const man = readFile(a[1]) orelse {
            err("cannot read {s}", .{a[1]});
            return 1;
        };
        var net = graph.connect(&d) catch return refused();
        defer net.deinit();
        var same: usize = 0;
        var differ: usize = 0;
        var refused_n: usize = 0;
        var missing: usize = 0;
        var text_refused: usize = 0;
        var lines = std.mem.splitScalar(u8, man, '\n');
        var n: usize = 0;
        // A table says which bytes its checksums cover: "# checksum: rgba" is every byte of the picture; a table
        // without that line (the first reference, of ORDER 473x) covers red, green and blue.
        var with_alpha = false;
        while (lines.next()) |line| {
            if (std.mem.startsWith(u8, line, "# checksum: rgba")) with_alpha = true;
            if (line.len == 0 or line[0] == '#') continue;
            var cols = std.mem.splitScalar(u8, line, '\t');
            const want_hex = cols.next() orelse continue;
            _ = cols.next();
            _ = cols.next();
            const name = cols.rest();
            if (want_hex.len != 64 or name.len == 0) {
                err("{s}: a line that is not SHA-256, two numbers and a name: {s}", .{ a[1], line });
                return 1;
            }
            n += 1;
            const root = net.store(&d, name) orelse {
                missing += 1;
                out("MISSING\t{s}", .{name});
                continue;
            };
            var f = graph.collect(&d, &net, root) catch {
                refused_n += 1;
                out("REFUSED\t{s}\t{s}", .{ name, msg.text() });
                continue;
            };
            defer f.deinit();
            var pic = drawOne(&f, &o) catch {
                if (std.mem.indexOf(u8, msg.text(), "(Text)") != null) {
                    text_refused += 1;
                } else {
                    refused_n += 1;
                    out("REFUSED\t{s}\t{s}", .{ name, msg.text() });
                }
                continue;
            };
            defer pic.deinit();
            if (o.control and n == 7) pic.rgba[5] ^= 1;
            const got = pictureHash(&pic, with_alpha);
            if (std.mem.eql(u8, &got, want_hex)) {
                same += 1;
            } else {
                differ += 1;
                out("DIFFERENT\t{s}\t{s}", .{ name, got });
            }
        }
        out("{d} textures in the manifest: {d} drawn to the same picture (SHA-256), {d} different, {d} refused at a Text (its font or the font index), {d} refused otherwise, {d} not in the file", .{ n, same, differ, text_refused, refused_n, missing });
        return if (differ == 0 and refused_n == 0 and missing == 0 and text_refused == 0) 0 else 1;
    }
    if (is(cmd, "drawgraph") or is(cmd, "convert") or is(cmd, "script")) {
        if (a.len != 2) return usage();
        const b = readFile(a[0]) orelse {
            err("cannot read {s}", .{a[0]});
            return 1;
        };
        var f = stg.parse(alloc, b) catch return refused();
        defer f.deinit();
        if (is(cmd, "convert")) {
            const packed_in = b.len >= 3 and std.mem.eql(u8, b[0..3], "STG");
            const t = (if (packed_in) stg.printText(&f) else stg.pack(&f)) catch return refused();
            if (!writeFile(a[1], t)) {
                err("cannot write {s}", .{a[1]});
                return 1;
            }
            out("wrote {s}: {d} operators, {d} bytes {s}", .{ a[1], f.nodes.items.len, t.len, if (packed_in) "of typed text" else "packed" });
            return 0;
        }
        if (is(cmd, "script")) {
            // the fitter's own form: NAME OPERATOR INPUTS WORDS in hexadecimal, then out NAME
            var t: std.ArrayList(u8) = .empty;
            for (f.nodes.items, 0..) |node, i| {
                const cls = table.byId(node.class) orelse return 1;
                t.print(alloc, "v{d} {s} ", .{ i, cls.name }) catch return 1;
                const ins = f.inputsOf(i);
                if (ins.len == 0) t.append(alloc, '-') catch return 1;
                for (ins, 0..) |x, k| t.print(alloc, "{s}v{d}", .{ if (k == 0) "" else ",", x }) catch return 1;
                for (node.words) |w| t.print(alloc, " {x}", .{w}) catch return 1;
                if (node.class == table.class_text) {
                    // a Text's strings, their bytes in hexadecimal: two for werkkzeug3's own, three for version 2
                    const ns: usize = if (fonts.isText2(node.class, node.words)) 3 else 2;
                    for (node.strings[0..ns]) |st| {
                        t.appendSlice(alloc, " s=") catch return 1;
                        for (st) |ch| t.print(alloc, "{x:0>2}", .{ch}) catch return 1;
                    }
                }
                t.append(alloc, '\n') catch return 1;
            }
            t.print(alloc, "out v{d}\n", .{f.top}) catch return 1;
            if (!writeFile(a[1], t.items)) {
                err("cannot write {s}", .{a[1]});
                return 1;
            }
            out("wrote {s}: {d} operators as the fitter's script", .{ a[1], f.nodes.items.len });
            return 0;
        }
        var pic = drawOne(&f, &o) catch return refused();
        defer pic.deinit();
        if (!savePicture(a[1], &pic, o.as_png)) return 1;
        said(&pic, a[0]);
        return 0;
    }
    if (is(cmd, "material")) {
        if (a.len != 2) return usage();
        const b = readFile(a[0]) orelse {
            err("cannot read {s}", .{a[0]});
            return 1;
        };
        var f = stg.parse(alloc, b) catch return refused();
        defer f.deinit();
        // the picture, and the relief the graph names (a `height` line); without one, the picture's own brightness
        const one = stg.pack(&f) catch return refused();
        defer alloc.free(one);
        var two: []u8 = &.{};
        defer if (two.len != 0) alloc.free(two);
        var view = o.view;
        if (f.height != stg.height_none and f.height != stg.height_luma) {
            var g = f;
            g.top = f.height;
            two = stg.pack(&g) catch return refused();
        }
        if (f.depth_set) {
            view.black = f.depth[2];
            view.surface = f.depth[3];
        }
        // without a height line: the picture's own height. A modern operator holds it in its alpha; --relief-from says otherwise
        view.relief_alpha = two.len == 0 and f.height == stg.height_none and (o.relief_from == 2 or (o.relief_from == 0 and table.modern.isModern(f.nodes.items[f.top].class)));
        const job = material.packJob(alloc, view, two.len == 0, one, two) catch return refused();
        defer alloc.free(job);
        var pr = material.drawJob(alloc, job, o.lim, o.apart) catch return refused();
        defer pr.deinit();
        var data: []u8 = undefined;
        if (o.as_png) {
            data = stereo.pnsBits(alloc, pr.eye_w, pr.h, pr.rgba, pr.bits) catch return refused();
        } else {
            data = alloc.alloc(u8, 8 + pr.rgba.len) catch return 1;
            std.mem.writeInt(u32, data[0..4], pr.eye_w, .little);
            std.mem.writeInt(u32, data[4..8], pr.h, .little);
            @memcpy(data[8..], pr.rgba);
        }
        defer alloc.free(data);
        if (!writeFile(a[1], data)) {
            err("cannot write {s}", .{a[1]});
            return 1;
        }
        out("drew the material view of {s} on a {s}: {s}, each eye {d}x{d}; the relief from {s}; the object's nearest point {d:.2} px in front of the screen, the wall {d:.2} px behind", .{ a[0], @tagName(view.shape), if (view.two_cameras) "two cameras, full side by side, the left eye first" else "one camera, the two halves the same picture", pr.eye_w, pr.h, if (two.len != 0) "the graph's height picture" else if (view.relief_alpha) "the picture's alpha" else "the picture's brightness", pr.pop_px, pr.sunk_px });
        return 0;
    }
    if (is(cmd, "stereo") or is(cmd, "stereograph")) {
        if (a.len != 2) return usage();
        var job: []u8 = undefined;
        if (is(cmd, "stereo")) {
            var d = load(a[0]) orelse return 1;
            defer d.deinit();
            var net = graph.connect(&d) catch return refused();
            defer net.deinit();
            job = stereo.jobOfDoc(alloc, &d, &net, o.eye_width) catch return refused();
        } else {
            const b = readFile(a[0]) orelse {
                err("cannot read {s}", .{a[0]});
                return 1;
            };
            var f = stg.parse(alloc, b) catch return refused();
            defer f.deinit();
            job = stereo.jobOfGraph(alloc, &f, o.eye_width) catch return refused();
        }
        defer alloc.free(job);
        var pr = stereo.drawJob(alloc, job, o.lim, o.apart) catch return refused();
        defer pr.deinit();
        // --png: the stereo picture for viewing (sTER). Otherwise the two eyes side by side as they are: the
        // eye's width and the height as two 32-bit numbers, then RGBA.
        var data: []u8 = undefined;
        if (o.as_png) {
            data = stereo.pnsBits(alloc, pr.eye_w, pr.h, pr.rgba, pr.bits) catch return refused();
        } else {
            data = alloc.alloc(u8, 8 + pr.rgba.len) catch return 1;
            std.mem.writeInt(u32, data[0..4], pr.eye_w, .little);
            std.mem.writeInt(u32, data[4..8], pr.h, .little);
            @memcpy(data[8..], pr.rgba);
        }
        defer alloc.free(data);
        if (!writeFile(a[1], data)) {
            err("cannot write {s}", .{a[1]});
            return 1;
        }
        out("drew the two eyes of {s}: full side by side, the left eye first, each eye {d}x{d}; {d} operators; parallax {d:.2} px behind and {d:.2} px in front; {d} columns cut from each side", .{ a[0], pr.eye_w, pr.h, pr.ops, pr.sunk_px, pr.pop_px, pr.cut });
        return 0;
    }
    if (is(cmd, "place")) {
        if (a.len < 3) return usage();
        const doc = (if (is(a[0], "new")) capi.emptyDoc() else blk: {
            const bytes = readFile(a[0]) orelse {
                err("cannot read {s}", .{a[0]});
                return 1;
            };
            defer alloc.free(bytes);
            break :blk kfile.read(alloc, bytes);
        }) catch return refused();
        var s = journal.Session.init(doc);
        defer s.deinit();
        var roots: [8]u32 = undefined;
        var names: [8][]const u8 = undefined;
        var count: usize = 0;
        for (a[2..]) |pairing| {
            const eq = std.mem.indexOfScalar(u8, pairing, '=') orelse {
                err("{s}: write NAME=SCRIPT", .{pairing});
                return 2;
            };
            const script = readFile(pairing[eq + 1 ..]) orelse {
                err("cannot read {s}", .{pairing[eq + 1 ..]});
                return 1;
            };
            defer alloc.free(script);
            var lb: [96]u8 = undefined;
            s.begin(.person, "wz place", std.fmt.bufPrint(&lb, "Fit: {s}", .{pairing[0..eq]}) catch "Fit") catch return refused();
            const page = s.addPage(pairing[0..eq]) catch return refused();
            roots[count] = fit.place(&s, page, pairing[0..eq], script, false) catch return refused();
            _ = s.commit() catch return refused();
            names[count] = pairing[0..eq];
            out("placed {s}: operator {d} on page {d}", .{ pairing[0..eq], roots[count], page });
            count += 1;
        }
        if (o.pair.len != 0) {
            const comma = std.mem.indexOfScalar(u8, o.pair, ',') orelse {
                err("--pair {s}: write LEFT,RIGHT", .{o.pair});
                return 2;
            };
            var st: kfile.Stereo = .{ .kind = if (o.photograph.len != 0) .photograph else .pair };
            for (names[0..count], roots[0..count]) |nm, id| {
                if (is(nm, o.pair[0..comma])) st.first = id;
                if (is(nm, o.pair[comma + 1 ..])) st.second = id;
            }
            if (st.first == 0 or st.second == 0) {
                err("--pair {s}: both names must be procedures placed by this command", .{o.pair});
                return 2;
            }
            st.source = alloc.dupe(u8, o.photograph) catch return 1;
            defer alloc.free(st.source);
            s.begin(.person, "wz place", "Stereo: the two eyes' procedures") catch return refused();
            s.setStereo(st) catch return refused();
            _ = s.commit() catch return refused();
        }
        if (o.relief.len != 0) {
            if (o.pair.len != 0) {
                err("--relief and --pair: a project is a picture and its relief, or a pair of eyes", .{});
                return 2;
            }
            var root: ?u32 = null;
            for (names[0..count], roots[0..count]) |nm, id| {
                if (is(nm, o.relief)) root = id;
            }
            const pic = root orelse {
                err("--relief {s}: the name must be a procedure placed by this command", .{o.relief});
                return 2;
            };
            const rel = fit.fittedRelief(&s.doc, pic) orelse {
                err("--relief {s}: the procedure has no relief beside it ({s}{s}): it was fitted without a kind (swz-fit --kind), or its script names no relief", .{ o.relief, o.relief, fit.relief_suffix });
                return 1;
            };
            const st: kfile.Stereo = .{ .kind = .relief, .first = pic, .second = rel, .edge_cut = o.edge_cut, .depth = .{ o.depth[0], o.depth[1], fit.relief_levels[0], fit.relief_levels[1], fit.relief_levels[2] } };
            s.begin(.person, "wz place", "Stereo: a picture and its relief") catch return refused();
            s.setStereo(st) catch return refused();
            _ = s.commit() catch return refused();
            out("stereo: a picture and its relief: {s} (operator {d}) and {s}{s} (operator {d}); {d:.2} px behind, {d:.2} in front; levels {d} {d} {d}; edge {s}", .{ o.relief, pic, o.relief, fit.relief_suffix, rel, o.depth[0], o.depth[1], fit.relief_levels[0], fit.relief_levels[1], fit.relief_levels[2], if (o.edge_cut) "cut" else "wrap" });
        }
        // what the document keeps about the fonts its Text operators name
        fonts.syncRecords(&s.doc) catch return refused();
        const b = kfile.write(&s.doc) catch return refused();
        defer alloc.free(b);
        if (!writeFile(a[1], b)) {
            err("cannot write {s}", .{a[1]});
            return 1;
        }
        out("wrote {s}: {d} pages, {d} operators", .{ a[1], s.doc.pages.items.len, s.doc.ops.items.len });
        for (s.doc.fonts.items) |r| out("font: {s} (PostScript name {s}; file {s}, SHA-256 {s}; licence class: {s})", .{ r.get("key"), r.get("postscript"), r.get("file"), r.get("sha256"), r.get("licence") });
        return 0;
    }
    if (is(cmd, "pnscheck")) {
        if (a.len != 1) return usage();
        const b = readFile(a[0]) orelse {
            err("cannot read {s}", .{a[0]});
            return 1;
        };
        const i = stereo.pnsCheck(b) catch return refused();
        var more: [200]u8 = undefined;
        var ml: usize = 0;
        const add = struct {
            fn f(buf: []u8, at: *usize, comptime fmt: []const u8, vals: anytype) void {
                const t = std.fmt.bufPrint(buf[at.*..], fmt, vals) catch return;
                at.* += t.len;
            }
        }.f;
        if (i.significant != 0) add(&more, &ml, ", {d} of them significant (sBIT)", .{i.significant});
        if (i.red_levels != 0) add(&more, &ml, "; red takes {d} different values in the left eye", .{i.red_levels});
        if (i.bits == 16 and i.red_levels != 0) add(&more, &ml, ", {d} samples hold more than eight bits", .{i.beyond_eight});
        out("{s}: a PNG with the stereo mark sTER, mode {d} ({s}), each eye {d}x{d}, every chunk's checksum right; {d} bits a sample{s}", .{ a[0], i.mode, if (i.mode == 1) "the left eye's picture on the left" else "the right eye's picture on the left", i.eye_w, i.h, i.bits, more[0..ml] });
        return 0;
    }
    if (is(cmd, "edits")) {
        if (a.len != 3) return usage();
        const seed = std.fmt.parseInt(u64, a[1], 10) catch {
            err("the seed {s} is not a whole number", .{a[1]});
            return 2;
        };
        const count = std.fmt.parseInt(usize, a[2], 10) catch {
            err("the count {s} is not a whole number", .{a[2]});
            return 2;
        };
        return edits(a[0], seed, count, o.control);
    }
    _ = capi.version_text;
    return usage();
}
