//! stereo: a document's two eyes, drawn by the core.
//!
//! Three ways make a document stereo, and nothing else (Daniel Campos Ramos, 10 and 11 November 2026):
//!   relief       one picture, and a relief that gives each eye its picture: the relief lies at the surface or
//!                behind it (a few pixels in front are allowed), by the mapping of the edition's stereo texture
//!                module (ORDER 503 and 503b, src/stereotex.zig, itself lane 473z's model in Zig). `parallaxMap`
//!                and `eye` below are that module's functions, unchanged: one mapping, not a second one.
//!   pair         two procedures, one for each eye: each is drawn as any texture and the two are put side by side.
//!   photograph   a stereo photograph is the source and its two eyes are the targets of two procedures; what the
//!                core draws is the pair of procedures, as above.
//! Nothing is worked out between the eyes: no matching, no estimate of depth.
//!
//! The result is always full side by side: the left eye, then the right eye, each at the picture's own size.
//! A stereo picture for viewing is written as a PNG with the registered chunk sTER (`pns`).
const std = @import("std");
const msg = @import("msg.zig");
const graph = @import("graph.zig");
const stg = @import("stg.zig");
const render = @import("render.zig");
const kfile = @import("kfile.zig");

const Alloc = std.mem.Allocator;
const Refused = msg.Refused;

pub const job_magic = "SWJ1";
const job_head = 44;

/// The relief's depth, as an artist sets it: `sunk` pixels of parallax behind the surface for the height `black`, none at the
/// height `surface`, `pop` pixels in front for the height `white`; the pixels are for an eye 1920 wide and scale with the eye's width.
pub const Depth = struct { sunk: f32 = 10, pop: f32 = 0, black: f32 = 0, surface: f32 = 255, white: f32 = 255 };

pub const Pair = struct {
    a: Alloc,
    /// Full side by side, RGBA: 2 * eye_w by h, the left eye first.
    rgba: []u8 = &.{},
    eye_w: u32 = 0,
    h: u32 = 0,
    /// 8 or 16 bits a channel; at 16 every sample is two bytes, the low byte first
    bits: u8 = 8,
    /// relief: the parallax of the deepest and of the highest point in the picture's pixels, and the columns cut
    /// from each side of each eye.
    sunk_px: f32 = 0,
    pop_px: f32 = 0,
    cut: u32 = 0,
    ops: u32 = 0,
    text_handed_on: u32 = 0,
    seconds: f64 = 0,
    peak_bytes: usize = 0,

    pub fn deinit(p: *Pair) void {
        if (p.rgba.len != 0) p.a.free(p.rgba);
        p.* = .{ .a = p.a };
    }
};

// ---- the stereo step of the stereo texture module (ORDER 503b), unchanged -------------------------------------------
// The height picture gives every point a place in depth through three levels, as an artist sets them:
// the height `surface` lies in the element's plane and has no parallax, `black` is the deepest point (`sunk` pixels of parallax behind
// the plane) and `white` the highest (`pop` pixels in front; 0 keeps everything at the surface or behind it). The pixels are for an
// eye 1920 wide and scale with the width of the eye the texture is shown in. Each eye looks through the surface along its own ray
// and sees the first point of the relief the ray meets: relief mapping (Policarpo, Oliveira and Comba 2005) and parallax occlusion
// mapping (Tatarchuk 2006), once per eye, with the horizontal wrap of a tiling texture. The lit colour is the same in both eyes.
// The edge rule (Daniel, 2026-10-30): each eye is shifted, then the same columns are cut from the left and right of both eyes, half
// the largest parallax per side, rounded up, nothing widened, scaled or filled. A tiling texture has no uncovered strip, so with
// `edge wrap` the cut columns are the texture's own continuation and each eye keeps the texture's size; with `edge cut` they are cut.

fn luma(r: u8, g: u8, b: u8) u8 {
    return @intCast((@as(u32, r) * 77 + @as(u32, g) * 150 + @as(u32, b) * 29) >> 8);
}

/// x brought into 0 .. w. Just below zero the sum rounds to w itself (-0.0000005 + 256 is 256 in single precision):
/// that place is the texture's first column again, never one past its last.
fn wrapX(x: f32, w: f32) f32 {
    const r = x - w * @floor(x / w);
    return if (r >= w or r < 0) 0 else r;
}

inline fn sampleF(a: []const f32, row: usize, w: usize, x: f32) f32 {
    const xw = wrapX(x, @floatFromInt(w));
    const x0f = @floor(xw);
    const f = xw - x0f;
    const x0: usize = @intFromFloat(x0f);
    const x1 = if (x0 + 1 == w) 0 else x0 + 1;
    return a[row * w + x0] * (1 - f) + a[row * w + x1] * f;
}

inline fn sampleC(a: []const u8, row: usize, w: usize, x: f32, c: usize) f32 {
    const xw = wrapX(x, @floatFromInt(w));
    const x0f = @floor(xw);
    const f = xw - x0f;
    const x0: usize = @intFromFloat(x0f);
    const x1 = if (x0 + 1 == w) 0 else x0 + 1;
    const p0: f32 = @floatFromInt(a[(row * w + x0) * 4 + c]);
    const p1: f32 = @floatFromInt(a[(row * w + x1) * 4 + c]);
    return p0 * (1 - f) + p1 * f;
}

/// Height 0..255 to parallax in pixels: positive behind the surface, negative in front.
pub fn parallaxMap(height: []const u8, d: Depth, sunk_px: f32, pop_px: f32, out: []f32) void {
    for (height, 0..) |hb, i| {
        const hv: f32 = @floatFromInt(hb);
        const below = sunk_px * (d.surface - hv) / @max(d.surface - d.black, 1e-6);
        const above = -pop_px * (hv - d.surface) / @max(d.white - d.surface, 1e-6);
        out[i] = std.math.clamp(if (hv <= d.surface) below else above, -pop_px, sunk_px);
    }
}

/// One eye. sign is -1 for the left eye and +1 for the right. par is the parallax of every texture point. Writes the columns
/// crop .. w - crop of the eye (the edge cut) to out, row stride out_stride pixels, from column out_x0.
pub fn eye(colour: []const u8, par: []const f32, w: usize, h: usize, sunk: f32, pop: f32, sign: f32, crop: usize, out: []u8, out_stride: usize, out_x0: usize) void {
    const span = sunk + pop;
    const steps: usize = @max(96, @as(usize, @intFromFloat(@ceil(span * 8))));
    const stepsf: f32 = @floatFromInt(steps);
    for (0..h) |y| {
        for (crop..w - crop) |xi| {
            const xs: f32 = @floatFromInt(xi);
            var at: f32 = if (span > 0) sunk else 0;
            if (span > 0) {
                var prev: f32 = 0;
                var have = false;
                var j: usize = 0;
                while (j <= steps) : (j += 1) {
                    const p = -pop + span * @as(f32, @floatFromInt(j)) / stepsf; // the ray's depth at this step
                    const gap = sampleF(par, y, w, xs - sign * p / 2) - p; // the relief is still behind the ray while positive
                    if (gap <= 0) {
                        at = if (have) p - span / stepsf * gap / @min(gap - prev, -1e-6) else p;
                        break;
                    }
                    prev = gap;
                    have = true;
                }
            }
            const xf = xs - sign * at / 2;
            const o = (y * out_stride + out_x0 + xi - crop) * 4;
            for (0..3) |c| {
                out[o + c] = @intFromFloat(std.math.clamp(@round(sampleC(colour, y, w, xf, c)), 0, 255));
            }
            out[o + 3] = 255;
        }
    }
}

// ---- the same step at sixteen bits a channel --------------------------------------------------------------------
// The same rays and the same edge rule on samples of sixteen bits: the height is the brightness of sixteen-bit
// samples on the same scale of 0 to 255 (so the three levels mean what they mean at eight bits), not rounded to
// whole steps, and the colour read between two pixels is written with sixteen bits. The eight-bit step above stays
// as lane 503 wrote it.

inline fn s16(a: []const u8, i: usize) f32 {
    return @floatFromInt(std.mem.readInt(u16, a[2 * i ..][0..2], .little));
}

fn eye16(colour: []const u8, par: []const f32, w: usize, h: usize, sunk: f32, pop: f32, sign: f32, crop: usize, out: []u8, out_stride: usize, out_x0: usize) void {
    const span = sunk + pop;
    const steps: usize = @max(96, @as(usize, @intFromFloat(@ceil(span * 8))));
    const stepsf: f32 = @floatFromInt(steps);
    for (0..h) |y| {
        for (crop..w - crop) |xi| {
            const xs: f32 = @floatFromInt(xi);
            var at: f32 = if (span > 0) sunk else 0;
            if (span > 0) {
                var prev: f32 = 0;
                var have = false;
                var j: usize = 0;
                while (j <= steps) : (j += 1) {
                    const p = -pop + span * @as(f32, @floatFromInt(j)) / stepsf;
                    const gap = sampleF(par, y, w, xs - sign * p / 2) - p;
                    if (gap <= 0) {
                        at = if (have) p - span / stepsf * gap / @min(gap - prev, -1e-6) else p;
                        break;
                    }
                    prev = gap;
                    have = true;
                }
            }
            const xw = wrapX(xs - sign * at / 2, @floatFromInt(w));
            const x0f = @floor(xw);
            const f = xw - x0f;
            const x0: usize = @intFromFloat(x0f);
            const x1 = if (x0 + 1 == w) 0 else x0 + 1;
            const o = (y * out_stride + out_x0 + xi - crop) * 4;
            for (0..3) |c| {
                const v = s16(colour, (y * w + x0) * 4 + c) * (1 - f) + s16(colour, (y * w + x1) * 4 + c) * f;
                std.mem.writeInt(u16, out[2 * (o + c) ..][0..2], @intFromFloat(std.math.clamp(@round(v), 0, 65535)), .little);
            }
            std.mem.writeInt(u16, out[2 * (o + 3) ..][0..2], 65535, .little);
        }
    }
}

fn fromRelief16(a: Alloc, w: u32, h: u32, lit: []const u8, relief: ?[]const u8, d: Depth, edge_cut: bool, eye_width: u32) Refused!Pair {
    const ew: f32 = if (eye_width == 0) @floatFromInt(w) else @floatFromInt(eye_width);
    if (!(ew >= 8 and ew <= 16384)) return msg.refuse("the eye width {d} is outside 8..16384", .{ew});
    const f = ew / 1920.0;
    const sunk = d.sunk * f;
    const pop = d.pop * f;
    const wu: usize = w;
    const hu: usize = h;
    const cut: usize = if (edge_cut) @intFromFloat(@ceil(@max(sunk, pop) / 2)) else 0;
    if (wu <= 2 * cut + 1) return msg.refuse("the edge cut of {d} columns on each side leaves nothing of a {d} pixel wide texture", .{ cut, w });
    const par = a.alloc(f32, wu * hu) catch return msg.oom("the picture");
    defer a.free(par);
    const src = relief orelse lit;
    for (0..wu * hu) |i| {
        // the brightness with the weights of the eight-bit step, on its scale of 0 to 255
        const hv = (s16(src, 4 * i) * 77 + s16(src, 4 * i + 1) * 150 + s16(src, 4 * i + 2) * 29) / 256.0 / 257.0;
        const below = sunk * (d.surface - hv) / @max(d.surface - d.black, 1e-6);
        const above = -pop * (hv - d.surface) / @max(d.white - d.surface, 1e-6);
        par[i] = std.math.clamp(if (hv <= d.surface) below else above, -pop, sunk);
    }
    const e = wu - 2 * cut;
    var p: Pair = .{ .a = a, .bits = 16 };
    p.rgba = a.alloc(u8, e * 2 * hu * 8) catch return msg.oom("the picture");
    p.eye_w = @intCast(e);
    p.h = h;
    p.sunk_px = sunk;
    p.pop_px = pop;
    p.cut = @intCast(cut);
    eye16(lit, par, wu, hu, sunk, pop, -1, cut, p.rgba, 2 * e, 0);
    eye16(lit, par, wu, hu, sunk, pop, 1, cut, p.rgba, 2 * e, e);
    return p;
}

// ---- the three ways -------------------------------------------------------------------------------------------------

/// The pair of a picture and its relief. `relief` is a picture of the same size (its brightness is the height),
/// or null for the picture's own brightness. eye_width is the width, in the picture's own pixels, of the eye the
/// picture is shown in (a sheet of three by three is three pictures wide); 0 is the picture's own width.
pub fn fromRelief(a: Alloc, w: u32, h: u32, lit: []const u8, relief: ?[]const u8, d: Depth, edge_cut: bool, eye_width: u32) Refused!Pair {
    const ew: f32 = if (eye_width == 0) @floatFromInt(w) else @floatFromInt(eye_width);
    if (!(ew >= 8 and ew <= 16384)) return msg.refuse("the eye width {d} is outside 8..16384", .{ew});
    const f = ew / 1920.0;
    const sunk = d.sunk * f;
    const pop = d.pop * f;
    const wu: usize = w;
    const hu: usize = h;
    const cut: usize = if (edge_cut) @intFromFloat(@ceil(@max(sunk, pop) / 2)) else 0;
    if (wu <= 2 * cut + 1) return msg.refuse("the edge cut of {d} columns on each side leaves nothing of a {d} pixel wide texture", .{ cut, w });
    const height = a.alloc(u8, wu * hu) catch return msg.oom("the picture");
    defer a.free(height);
    const src = relief orelse lit;
    for (0..wu * hu) |i| height[i] = luma(src[4 * i], src[4 * i + 1], src[4 * i + 2]);
    const par = a.alloc(f32, wu * hu) catch return msg.oom("the picture");
    defer a.free(par);
    parallaxMap(height, d, sunk, pop, par);
    const e = wu - 2 * cut;
    var p: Pair = .{ .a = a };
    p.rgba = a.alloc(u8, e * 2 * hu * 4) catch return msg.oom("the picture");
    p.eye_w = @intCast(e);
    p.h = h;
    p.sunk_px = sunk;
    p.pop_px = pop;
    p.cut = @intCast(cut);
    eye(lit, par, wu, hu, sunk, pop, -1, cut, p.rgba, 2 * e, 0);
    eye(lit, par, wu, hu, sunk, pop, 1, cut, p.rgba, 2 * e, e);
    return p;
}

/// Two pictures of one size side by side, the left eye first. Nothing is resized: eyes of two sizes are refused.
pub fn sideBySide(a: Alloc, lw: u32, lh: u32, left: []const u8, rw: u32, rh: u32, right: []const u8) Refused!Pair {
    return sideBySideBits(a, lw, lh, left, rw, rh, right, 8);
}

/// The same for pictures of 8 or 16 bits a channel.
pub fn sideBySideBits(a: Alloc, lw: u32, lh: u32, left: []const u8, rw: u32, rh: u32, right: []const u8, bits: u8) Refused!Pair {
    if (lw != rw or lh != rh) return msg.refuse("the two pictures are {d}x{d} and {d}x{d}; they must match, nothing is resized", .{ lw, lh, rw, rh });
    const w: usize = lw;
    const px: usize = if (bits == 16) 8 else 4; // bytes of a pixel
    var p: Pair = .{ .a = a, .eye_w = lw, .h = lh, .bits = bits };
    p.rgba = a.alloc(u8, w * 2 * lh * px) catch return msg.oom("the picture");
    for (0..lh) |y| {
        @memcpy(p.rgba[y * 2 * w * px ..][0 .. w * px], left[y * w * px ..][0 .. w * px]);
        @memcpy(p.rgba[(y * 2 * w + w) * px ..][0 .. w * px], right[y * w * px ..][0 .. w * px]);
    }
    return p;
}

// ---- a job: what a drawing process needs to draw the pair ---------------------------------------------------------
// "SWJ1", the way (1 relief, 2 pair), flags (bit 0 the relief is the picture's brightness, bit 1 edge cut), sunk
// and pop (single precision), black, surface, white, the eye width, the lengths of the two packed graphs
// (eleven 32-bit words, least significant byte first), then the two packed graphs (STG2). For a relief the first
// graph is the picture and the second the relief (absent with flag bit 0); for a pair they are the left and the
// right eye.

pub const Job = struct {
    way: u32,
    luma: bool = false,
    edge_cut: bool = false,
    depth: Depth = .{},
    eye_width: u32 = 0,
};

pub fn packJob(a: Alloc, j: Job, first: []const u8, second: []const u8) Refused![]u8 {
    const out = a.alloc(u8, job_head + first.len + second.len) catch return msg.oom("the picture");
    @memcpy(out[0..4], job_magic);
    const put = struct {
        fn f(b: []u8, k: usize, v: u32) void {
            std.mem.writeInt(u32, b[4 * k ..][0..4], v, .little);
        }
    }.f;
    put(out, 1, j.way);
    put(out, 2, @as(u32, @intFromBool(j.luma)) | (@as(u32, @intFromBool(j.edge_cut)) << 1));
    put(out, 3, @bitCast(j.depth.sunk));
    put(out, 4, @bitCast(j.depth.pop));
    put(out, 5, @intFromFloat(j.depth.black));
    put(out, 6, @intFromFloat(j.depth.surface));
    put(out, 7, @intFromFloat(j.depth.white));
    put(out, 8, j.eye_width);
    put(out, 9, @intCast(first.len));
    put(out, 10, @intCast(second.len));
    @memcpy(out[job_head..][0..first.len], first);
    @memcpy(out[job_head + first.len ..], second);
    return out;
}

pub fn packOf(d: *const kfile.Doc, net: *const graph.Net, id: u32, comptime missing: []const u8) Refused![]u8 {
    const i = (if (id == 0) null else d.indexOfId(id)) orelse return msg.refuse(missing, .{});
    var f = try graph.collect(d, net, @intCast(i));
    defer f.deinit();
    return stg.pack(&f);
}

/// The job of a document's stereo values.
pub fn jobOfDoc(a: Alloc, d: *const kfile.Doc, net: *const graph.Net, eye_width: u32) Refused![]u8 {
    const st = d.stereo;
    if (st.kind == .none) return msg.refuse("the document is not stereo: it names no picture with a relief and no pair of eyes", .{});
    const one = try packOf(d, net, st.first, "the stereo picture is not complete: no operator of the document is named as the picture or as the left eye");
    defer a.free(one);
    const need_two = !(st.kind == .relief and st.luma);
    const two: []u8 = if (need_two) try packOf(d, net, st.second, "the stereo picture is not complete: no operator of the document is named as the relief or as the right eye") else &.{};
    defer if (two.len != 0) a.free(two);
    return packJob(a, .{
        .way = if (st.kind == .relief) 1 else 2,
        .luma = st.luma,
        .edge_cut = st.edge_cut,
        .depth = .{ .sunk = st.depth[0], .pop = st.depth[1], .black = st.depth[2], .surface = st.depth[3], .white = st.depth[4] },
        .eye_width = eye_width,
    }, one, two);
}

/// The job of a typed or packed graph that carries the stereo texture module's own lines (`lit`, `height`,
/// `depth`, `edge`): the same picture and relief the module draws.
pub fn jobOfGraph(a: Alloc, f: *const graph.Flat, eye_width: u32) Refused![]u8 {
    if (f.height == stg.height_none) return msg.refuse("the graph names no height picture, so there is no relief to give each eye", .{});
    const one = try stg.pack(f);
    defer a.free(one);
    var two: []u8 = &.{};
    defer if (two.len != 0) a.free(two);
    if (f.height != stg.height_luma) {
        var g = f.*; // the same lists, read only; another operator is the one drawn
        g.top = f.height;
        two = try stg.pack(&g);
    }
    return packJob(a, .{
        .way = 1,
        .luma = f.height == stg.height_luma,
        .edge_cut = f.edge_cut,
        .depth = .{ .sunk = f.depth[0], .pop = f.depth[1], .black = f.depth[2], .surface = f.depth[3], .white = f.depth[4] },
        .eye_width = eye_width,
    }, one, two);
}

pub fn isJob(b: []const u8) bool {
    return b.len >= 4 and std.mem.eql(u8, b[0..4], job_magic);
}

pub fn drawOne(a: Alloc, bytes: []const u8, lim: render.Limits, apart: bool) Refused!render.Picture {
    var f = try stg.parse(a, bytes);
    defer f.deinit();
    return if (apart) render.drawApart(a, &f, lim) else render.draw(a, &f, lim);
}

/// Draw a job's pair.
pub fn drawJob(a: Alloc, b: []const u8, lim: render.Limits, apart: bool) Refused!Pair {
    const bad = "the stereo drawing was asked for with values that do not fit";
    if (!isJob(b) or b.len < job_head) return msg.refuse(bad, .{});
    const get = struct {
        fn f(x: []const u8, k: usize) u32 {
            return std.mem.readInt(u32, x[4 * k ..][0..4], .little);
        }
    }.f;
    const way = get(b, 1);
    const l1: usize = get(b, 9);
    const l2: usize = get(b, 10);
    if ((way != 1 and way != 2) or l1 > b.len - job_head or l2 != b.len - job_head - l1 or l1 == 0) return msg.refuse(bad, .{});
    const is_luma = get(b, 2) & 1 != 0;
    if ((way == 2 or !is_luma) and l2 == 0) return msg.refuse(bad, .{});
    var one = try drawOne(a, b[job_head..][0..l1], lim, apart);
    defer one.deinit();
    var two: render.Picture = .{ .a = a };
    defer two.deinit();
    if (l2 != 0 and !(way == 1 and is_luma)) two = try drawOne(a, b[job_head + l1 ..], lim, apart);
    var p: Pair = undefined;
    if (way == 2) {
        p = try sideBySideBits(a, one.w, one.h, one.rgba, two.w, two.h, two.rgba, lim.bits);
    } else {
        const d: Depth = .{ .sunk = @bitCast(get(b, 3)), .pop = @bitCast(get(b, 4)), .black = @floatFromInt(get(b, 5) & 0xff), .surface = @floatFromInt(get(b, 6) & 0xff), .white = @floatFromInt(get(b, 7) & 0xff) };
        try @import("journal.zig").checkDepth(.{ d.sunk, d.pop, d.black, d.surface, d.white });
        if (two.rgba.len != 0 and (two.w != one.w or two.h != one.h))
            return msg.refuse("the two pictures are {d}x{d} and {d}x{d}; they must match, nothing is resized", .{ one.w, one.h, two.w, two.h });
        const rel: ?[]const u8 = if (two.rgba.len != 0) two.rgba else null;
        p = if (lim.bits == 16) try fromRelief16(a, one.w, one.h, one.rgba, rel, d, get(b, 2) & 2 != 0, get(b, 8)) else try fromRelief(a, one.w, one.h, one.rgba, rel, d, get(b, 2) & 2 != 0, get(b, 8));
    }
    p.ops = one.ops + two.ops;
    p.text_handed_on = one.text_handed_on + two.text_handed_on;
    p.seconds = one.seconds + two.seconds;
    p.peak_bytes = @max(one.peak_bytes, two.peak_bytes);
    return p;
}

// ---- the stereo picture for viewing: PNG with sTER ----------------------------------------------------------------

fn chunk(list: *std.ArrayList(u8), a: Alloc, kind: *const [4]u8, data: []const u8) Refused!void {
    var b: [4]u8 = undefined;
    std.mem.writeInt(u32, &b, @intCast(data.len), .big);
    var crc = std.hash.Crc32.init();
    crc.update(kind);
    crc.update(data);
    var cb: [4]u8 = undefined;
    std.mem.writeInt(u32, &cb, crc.final(), .big);
    list.ensureUnusedCapacity(a, data.len + 12) catch return msg.oom("the picture");
    list.appendSliceAssumeCapacity(&b);
    list.appendSliceAssumeCapacity(kind);
    list.appendSliceAssumeCapacity(data);
    list.appendSliceAssumeCapacity(&cb);
}

/// How many clear columns stand between the eyes so that the right eye starts on a column divisible by 8
/// (Extensions to the PNG 1.2 Specification, version 1.4.0, 3.6).
pub fn pnsPadding(eye_w: u32) u32 {
    return 7 - ((eye_w - 1) % 8);
}

/// A stereo picture as a PNG with the registered chunk sTER right after IHDR, mode 1 (divergent: the left
/// eye's picture on the left). `sbs` is 2 * eye_w by h, RGBA. The data is stored, not compressed: every byte of
/// the picture, readable everywhere.
pub fn pns(a: Alloc, eye_w: u32, h: u32, sbs: []const u8) Refused![]u8 {
    return pnsBits(a, eye_w, h, sbs, 8);
}

/// The same at 8 or 16 bits a channel (at 16: two bytes a sample, the low byte first, as the pictures are handed
/// out). A picture of 16 bits says in sBIT that fifteen of them are significant: werkkzeug's operators hold
/// fifteen bits a channel while a texture is made (PNG, third edition, 11.3.2.4).
pub fn pnsBits(a: Alloc, eye_w: u32, h: u32, sbs: []const u8, bits: u8) Refused![]u8 {
    const px: usize = if (bits == 16) 8 else 4;
    if (eye_w == 0 or h == 0 or (bits != 8 and bits != 16) or sbs.len != @as(usize, eye_w) * 2 * h * px) return msg.refuse("the stereo drawing was asked for with values that do not fit", .{});
    const pad: usize = pnsPadding(eye_w);
    const e: usize = eye_w;
    const w = 2 * e + pad;
    const row = w * px + 1;
    const raw = a.alloc(u8, row * h) catch return msg.oom("the picture");
    defer a.free(raw);
    @memset(raw, 0);
    for (0..h) |y| {
        @memcpy(raw[y * row + 1 ..][0 .. e * px], sbs[y * 2 * e * px ..][0 .. e * px]);
        @memcpy(raw[y * row + 1 + (e + pad) * px ..][0 .. e * px], sbs[(y * 2 * e + e) * px ..][0 .. e * px]);
    }
    return pngOf(a, w, h, raw, bits, true);
}

/// One picture (not a pair) as a PNG of 8 or 16 bits a channel.
pub fn pngBits(a: Alloc, w: u32, h: u32, rgba: []const u8, bits: u8) Refused![]u8 {
    const px: usize = if (bits == 16) 8 else 4;
    if (w == 0 or h == 0 or (bits != 8 and bits != 16) or rgba.len != @as(usize, w) * h * px) return msg.refuse("the picture was asked for with values that do not fit", .{});
    const row = @as(usize, w) * px + 1;
    const raw = a.alloc(u8, row * h) catch return msg.oom("the picture");
    defer a.free(raw);
    for (0..h) |y| {
        raw[y * row] = 0;
        @memcpy(raw[y * row + 1 ..][0 .. row - 1], rgba[y * (row - 1) ..][0 .. row - 1]);
    }
    return pngOf(a, w, h, raw, bits, false);
}

/// `raw` holds the rows, each after its filter byte; sixteen-bit samples in it are low byte first and are turned
/// to PNG's order (the high byte first) here.
fn pngOf(a: Alloc, w: usize, h: u32, raw: []u8, bits: u8, ster: bool) Refused![]u8 {
    if (bits == 16) {
        const row = w * 8 + 1;
        for (0..h) |y| {
            var i: usize = y * row + 1;
            while (i < (y + 1) * row) : (i += 2) std.mem.swap(u8, &raw[i], &raw[i + 1]);
        }
    }
    var o: std.ArrayList(u8) = .empty;
    errdefer o.deinit(a);
    o.appendSlice(a, "\x89PNG\r\n\x1a\n") catch return msg.oom("the picture");
    var ihdr: [13]u8 = undefined;
    std.mem.writeInt(u32, ihdr[0..4], @intCast(w), .big);
    std.mem.writeInt(u32, ihdr[4..8], h, .big);
    ihdr[8] = bits;
    ihdr[9] = 6;
    ihdr[10] = 0;
    ihdr[11] = 0;
    ihdr[12] = 0;
    try chunk(&o, a, "IHDR", &ihdr);
    // sTER right after the header, as the 8-bit pictures have it; then the significant bits
    if (ster) try chunk(&o, a, "sTER", &[_]u8{1});
    if (bits == 16) try chunk(&o, a, "sBIT", &[_]u8{ 15, 15, 15, 15 });
    var z: std.ArrayList(u8) = .empty;
    defer z.deinit(a);
    z.ensureTotalCapacity(a, raw.len + raw.len / 65535 * 5 + 16) catch return msg.oom("the picture");
    z.appendSliceAssumeCapacity(&.{ 0x78, 0x01 });
    var pos: usize = 0;
    while (pos < raw.len) {
        const n = @min(raw.len - pos, 65535);
        var hd: [5]u8 = undefined;
        hd[0] = if (pos + n == raw.len) 1 else 0;
        std.mem.writeInt(u16, hd[1..3], @intCast(n), .little);
        std.mem.writeInt(u16, hd[3..5], ~@as(u16, @intCast(n)), .little);
        z.appendSliceAssumeCapacity(&hd);
        z.appendSliceAssumeCapacity(raw[pos .. pos + n]);
        pos += n;
    }
    var ad: [4]u8 = undefined;
    std.mem.writeInt(u32, &ad, std.hash.Adler32.hash(raw), .big);
    z.appendSliceAssumeCapacity(&ad);
    try chunk(&o, a, "IDAT", z.items);
    try chunk(&o, a, "IEND", "");
    return o.toOwnedSlice(a) catch return msg.oom("the picture");
}

pub const PnsInfo = struct {
    eye_w: u32,
    h: u32,
    mode: u8,
    /// the bits of a sample (8 or 16), and how many of them the file says are significant (sBIT; 0: not said)
    bits: u8 = 8,
    significant: u8 = 0,
    /// Read from the samples themselves, where the data is stored as this program writes it (0 otherwise): how
    /// many different values the red channel takes in the left eye, and how many sixteen-bit samples of the whole
    /// picture are not an eight-bit value repeated in both bytes.
    red_levels: u32 = 0,
    beyond_eight: u64 = 0,
};

/// Read a PNG's chunks as a file's reader must: the signature, every chunk's checksum, IHDR first, sTER right
/// after it and before the picture's data, IEND last. Says what the mark says: the mode and each eye's size.
pub fn pnsCheck(b: []const u8) Refused!PnsInfo {
    if (b.len < 8 or !std.mem.eql(u8, b[0..8], "\x89PNG\r\n\x1a\n")) return msg.refuse("the file is not a whole PNG: a part of it is missing, damaged or out of place", .{});
    var p: usize = 8;
    var n: usize = 0;
    var w: u32 = 0;
    var h: u32 = 0;
    var mode: ?u8 = null;
    var seen_data = false;
    var ended = false;
    var bits: u8 = 8;
    var colour: u8 = 6;
    var significant: u8 = 0;
    var idat: []const u8 = &.{};
    var idats: u32 = 0;
    while (p < b.len) : (n += 1) {
        if (ended or b.len - p < 12) return msg.refuse("the file is not a whole PNG: a part of it is missing, damaged or out of place", .{});
        const len: usize = std.mem.readInt(u32, b[p..][0..4], .big);
        if (len > b.len - p - 12) return msg.refuse("the file is not a whole PNG: a part of it is missing, damaged or out of place", .{});
        const kind = b[p + 4 ..][0..4];
        const data = b[p + 8 ..][0..len];
        var crc = std.hash.Crc32.init();
        crc.update(kind);
        crc.update(data);
        if (crc.final() != std.mem.readInt(u32, b[p + 8 + len ..][0..4], .big)) return msg.refuse("the file is not a whole PNG: a part of it is missing, damaged or out of place", .{});
        if (n == 0) {
            if (!std.mem.eql(u8, kind, "IHDR") or len != 13) return msg.refuse("the file is not a whole PNG: a part of it is missing, damaged or out of place", .{});
            w = std.mem.readInt(u32, data[0..4], .big);
            h = std.mem.readInt(u32, data[4..8], .big);
            bits = data[8];
            colour = data[9];
        } else if (std.mem.eql(u8, kind, "sBIT")) {
            if (seen_data or len == 0 or data[0] == 0 or data[0] > bits) return msg.refuse("the PNG's significant bits (sBIT) are not as the specification asks", .{});
            significant = data[0];
        } else if (std.mem.eql(u8, kind, "sTER")) {
            if (seen_data or len != 1 or data[0] > 1 or mode != null) return msg.refuse("the PNG's stereo mark (sTER) or its width is not as the specification asks", .{});
            mode = data[0];
        } else if (std.mem.eql(u8, kind, "IDAT")) {
            seen_data = true;
            idat = data;
            idats += 1;
        } else if (std.mem.eql(u8, kind, "IEND")) ended = true;
        p += 12 + len;
    }
    if (!ended or !seen_data) return msg.refuse("the file is not a whole PNG: a part of it is missing, damaged or out of place", .{});
    const m = mode orelse return msg.refuse("the PNG has no stereo mark (sTER): it is one picture, not a pair", .{});
    // the two eyes and the padding between them: width = 2 * eye + (7 - ((eye - 1) mod 8))
    var e: u32 = (w + 1) / 2;
    while (e > 0 and 2 * e + pnsPadding(e) > w) e -= 1;
    if (e == 0 or 2 * e + pnsPadding(e) != w) return msg.refuse("the PNG's stereo mark (sTER) or its width is not as the specification asks", .{});
    var info: PnsInfo = .{ .eye_w = e, .h = h, .mode = m, .bits = bits, .significant = significant };
    // the samples, where the data is one IDAT of stored blocks (what this program writes) of an RGBA picture
    const px: usize = if (bits == 16) 8 else 4;
    const row = @as(usize, w) * px + 1;
    if (idats == 1 and colour == 6 and (bits == 8 or bits == 16) and idat.len >= 6) {
        var q: usize = 2;
        var at: usize = 0; // how many bytes of the rows were passed
        var seen = [_]u8{0} ** 8192; // one bit for each value of the red channel
        var stored = true;
        while (q + 5 <= idat.len - 4) {
            if (idat[q] & 6 != 0) {
                stored = false;
                break;
            }
            const last = idat[q] & 1 != 0;
            const len: usize = std.mem.readInt(u16, idat[q + 1 ..][0..2], .little);
            q += 5;
            if (len > idat.len - 4 - q) return msg.refuse("the file is not a whole PNG: a part of it is missing, damaged or out of place", .{});
            for (idat[q .. q + len]) |byte| {
                const col = at % row;
                if (col != 0) {
                    const k = col - 1; // the byte's place in its row
                    const sample = k / (px / 4); // which sample of the row
                    if (bits == 16) {
                        if (k % 2 == 0) hold = byte else {
                            if (hold != byte) info.beyond_eight += 1;
                            if (sample % 4 == 0 and sample / 4 < e) {
                                const v = (@as(u16, hold) << 8) | byte;
                                seen[v >> 3] |= @as(u8, 1) << @intCast(v & 7);
                            }
                        }
                    } else if (sample % 4 == 0 and sample / 4 < e) seen[byte >> 3] |= @as(u8, 1) << @intCast(byte & 7);
                }
                at += 1;
            }
            q += len;
            if (last) break;
        }
        if (stored) {
            for (seen) |x| info.red_levels += @popCount(x);
        } else info.beyond_eight = 0;
    }
    return info;
}
var hold: u8 = 0;
