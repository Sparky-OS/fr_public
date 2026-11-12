//! material: the texture on a lit sphere, plane or cube with its relief, seen by two cameras.
//!
//! A real 3D scene, so it is drawn as one: one world, two cameras. The object, the light and the wall behind it
//! exist once; each eye is a camera of its own, the two side by side with parallel axes (never turned inward),
//! each looking through the same window: a rectangle that stands at the object's centre, square to the axes.
//! A point in that plane falls on the same pixel in both eyes (zero parallax); what is nearer comes out in front
//! of the screen, what is farther lies behind it. Each eye finds its own point of the relief along its own ray
//! (relief mapping: Policarpo, Oliveira and Comba 2005; parallax occlusion mapping: Tatarchuk 2006), so the relief
//! has its own depth in the pair, and each eye's highlight is its own. The light and the texture are the same for
//! both. With `two_cameras` false there is one camera, in the middle, and the two halves are the same picture.
//!
//! The scene, in units of its own (the numbers a proof predicts from):
//!   the cameras stand at z = 0 and look along +z; the object's centre is at (0, 0, distance), distance = 4;
//!   the window in the plane z = distance is 2 * half_height high (half_height = 1.45) and as wide as the eye's
//!   picture makes it; the cameras are `interaxial` = distance / 30 apart (stereography's one-in-thirty rule for
//!   the distance to the subject); the wall stands at z = distance + 3;
//!   the sphere has radius 1; the plane is a square of side 2.3; the cube has side 1.6; plane and cube are turned
//!   by yaw (about the upright axis) and pitch (about the axis across), given in turns.
//! So a point at depth z has the parallax interaxial * (1 - distance / z) in scene units, times
//! eye_width / window_width in pixels: positive behind the screen (the right eye's picture of it lies to the right
//! of the left eye's).
//!
//! The relief lies below the surface, never above it (a texture's depth is sunk or at the surface): the height
//! picture's brightness between the levels `black` (the deepest) and `surface` gives the depth, `relief` parts of
//! the object's radius at most. The object's outline stays that of the smooth shape.
//! Only + - * /, square root and the tree's own sine, cosine and arc tangent: the same bytes on every processor.
//! Licence: BSD 2-clause, see LICENSE.txt.
const std = @import("std");
const msg = @import("msg.zig");
const render = @import("render.zig");
const stereo = @import("stereo.zig");
const modern = @import("modern.zig");

const Alloc = std.mem.Allocator;
const Refused = msg.Refused;
extern fn swzm_atan2f(y: f32, x: f32) f32;

pub const Shape = enum(u32) { sphere = 0, plane = 1, cube = 2 };

pub const distance: f32 = 4.0;
pub const half_height: f32 = 1.45;
pub const interaxial: f32 = distance / 30.0;
pub const wall: f32 = distance + 3.0;
pub const sphere_radius: f32 = 1.0;
pub const plane_half: f32 = 1.15;
pub const cube_half: f32 = 0.8;

pub const View = struct {
    shape: Shape = .sphere,
    two_cameras: bool = true,
    eye_w: u32 = 512,
    h: u32 = 512,
    /// how the object is turned, in turns (1 is a whole turn)
    yaw: f32 = 0.08,
    pitch: f32 = 0.06,
    /// the deepest point of the relief below the surface, in parts of the object's radius
    relief: f32 = 0.06,
    /// the heights (0 to 255) that are the deepest point and the surface
    black: f32 = 0,
    surface: f32 = 255,
    /// Where no relief picture is named: true reads the height from the picture's own alpha (the modern operators
    /// hold their height there), false from its brightness.
    relief_alpha: bool = false,
    /// how often the texture repeats across a face (the sphere: twice that around)
    repeats: u32 = 1,
    /// 1: one ray a pixel; 2: four rays a pixel, their mean
    quality: u32 = 1,
    bits: u8 = 8,
};

const V3 = [3]f32;
inline fn dot(a: V3, b: V3) f32 {
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
}
inline fn add(a: V3, b: V3) V3 {
    return .{ a[0] + b[0], a[1] + b[1], a[2] + b[2] };
}
inline fn sub(a: V3, b: V3) V3 {
    return .{ a[0] - b[0], a[1] - b[1], a[2] - b[2] };
}
inline fn mul(a: V3, s: f32) V3 {
    return .{ a[0] * s, a[1] * s, a[2] * s };
}
inline fn norm(a: V3) V3 {
    const l = @sqrt(dot(a, a));
    return if (l > 0) mul(a, 1.0 / l) else a;
}

const Tex = struct {
    w: usize,
    h: usize,
    px: []const u8,
    bits: u8,
    depth: []const f32, // 0 at the surface, 1 at the deepest point

    inline fn wrap(i: isize, n: usize) usize {
        return @intCast(@mod(i, @as(isize, @intCast(n))));
    }
    fn sample(t: *const Tex, comptime what: enum { colour, depth }, u: f32, v: f32) if (what == .colour) V3 else f32 {
        const fx = u * @as(f32, @floatFromInt(t.w)) - 0.5;
        const fy = v * @as(f32, @floatFromInt(t.h)) - 0.5;
        const x0f = @floor(fx);
        const y0f = @floor(fy);
        const tx = fx - x0f;
        const ty = fy - y0f;
        const x0 = wrap(@intFromFloat(x0f), t.w);
        const y0 = wrap(@intFromFloat(y0f), t.h);
        const x1 = if (x0 + 1 == t.w) 0 else x0 + 1;
        const y1 = if (y0 + 1 == t.h) 0 else y0 + 1;
        if (what == .depth) {
            const a = t.depth[y0 * t.w + x0] * (1 - tx) + t.depth[y0 * t.w + x1] * tx;
            const b = t.depth[y1 * t.w + x0] * (1 - tx) + t.depth[y1 * t.w + x1] * tx;
            return a * (1 - ty) + b * ty;
        }
        var o: V3 = undefined;
        inline for (0..3) |c| {
            const a = t.at(y0 * t.w + x0, c) * (1 - tx) + t.at(y0 * t.w + x1, c) * tx;
            const b = t.at(y1 * t.w + x0, c) * (1 - tx) + t.at(y1 * t.w + x1, c) * tx;
            o[c] = a * (1 - ty) + b * ty;
        }
        return o;
    }
    inline fn at(t: *const Tex, i: usize, c: usize) f32 {
        if (t.bits == 16) return @as(f32, @floatFromInt(std.mem.readInt(u16, t.px[(i * 4 + c) * 2 ..][0..2], .little))) / 65535.0;
        return @as(f32, @floatFromInt(t.px[i * 4 + c])) / 255.0;
    }
};

/// A place on the object's smooth surface, in the object's own frame.
const Hit = struct {
    t: f32, // along the ray
    n: V3, // outward
    tan: V3, // along rising u
    bit: V3, // along rising v
    u: f32,
    v: f32,
    len_u: f32, // the length on the surface of one whole texture across, and down
    len_v: f32,
};

fn hitSphere(o: V3, d: V3, rep: f32) ?Hit {
    const b = dot(o, d);
    const cc = dot(o, o) - sphere_radius * sphere_radius;
    const disc = b * b - cc;
    if (disc <= 0) return null;
    const t = -b - @sqrt(disc);
    if (t <= 0) return null;
    const p = add(o, mul(d, t));
    const n = mul(p, 1.0 / sphere_radius);
    const ring = @sqrt(n[0] * n[0] + n[2] * n[2]); // the cosine of the latitude
    // longitude from the side facing the cameras (-z), latitude from the top
    const lon = swzm_atan2f(n[0], -n[2]) / 6.28318531; // -0.5 .. 0.5
    const lat = swzm_atan2f(n[1], ring) / 3.14159265; // -0.5 .. 0.5
    // u rises with the longitude. With lon = atan2(x, -z), the direction of rising longitude is (-z, 0, x), scaled
    const t_u: V3 = if (ring > 1e-6) .{ -n[2] / ring, 0, n[0] / ring } else .{ 1, 0, 0 };
    // v rises downward: n x t (on the side facing the cameras, n = (0, 0, -1) and t = (1, 0, 0), that is (0, -1, 0))
    const bit: V3 = .{ n[1] * t_u[2] - n[2] * t_u[1], n[2] * t_u[0] - n[0] * t_u[2], n[0] * t_u[1] - n[1] * t_u[0] };
    return .{
        .t = t,
        .n = n,
        .tan = t_u,
        .bit = bit,
        .u = (lon + 0.5) * 2.0 * rep,
        .v = (0.5 - lat) * rep,
        .len_u = 3.14159265 * sphere_radius * @max(ring, 0.05) / rep,
        .len_v = 3.14159265 * sphere_radius / rep,
    };
}

fn hitPlane(o: V3, d: V3, rep: f32) ?Hit {
    // the square in the plane z = 0, facing -z
    if (d[2] <= 1e-6) return null;
    const t = -o[2] / d[2];
    if (t <= 0) return null;
    const p = add(o, mul(d, t));
    if (@abs(p[0]) > plane_half or @abs(p[1]) > plane_half) return null;
    return .{
        .t = t,
        .n = .{ 0, 0, -1 },
        .tan = .{ 1, 0, 0 },
        .bit = .{ 0, -1, 0 },
        .u = (p[0] + plane_half) / (2 * plane_half) * rep,
        .v = (plane_half - p[1]) / (2 * plane_half) * rep,
        .len_u = 2 * plane_half / rep,
        .len_v = 2 * plane_half / rep,
    };
}

fn hitCube(o: V3, d: V3, rep: f32) ?Hit {
    var t_in: f32 = -1e30;
    var t_out: f32 = 1e30;
    var axis: usize = 0;
    inline for (0..3) |k| {
        if (@abs(d[k]) < 1e-9) {
            if (@abs(o[k]) > cube_half) return null;
        } else {
            const a = (-cube_half - o[k]) / d[k];
            const b = (cube_half - o[k]) / d[k];
            const lo = @min(a, b);
            const hi = @max(a, b);
            if (lo > t_in) {
                t_in = lo;
                axis = k;
            }
            if (hi < t_out) t_out = hi;
        }
    }
    if (t_in >= t_out or t_in <= 0) return null;
    const p = add(o, mul(d, t_in));
    const s: f32 = if (d[axis] > 0) -1 else 1; // the face's outward side on that axis
    var n: V3 = .{ 0, 0, 0 };
    n[axis] = s;
    // each face: u to the right and v down as seen from outside, the upright axis kept up on the four sides
    var tan: V3 = undefined;
    var bit: V3 = undefined;
    switch (axis) {
        0 => {
            tan = .{ 0, 0, s };
            bit = .{ 0, -1, 0 };
        },
        1 => {
            tan = .{ 1, 0, 0 };
            bit = .{ 0, 0, s };
        },
        else => {
            tan = .{ -s, 0, 0 };
            bit = .{ 0, -1, 0 };
        },
    }
    return .{
        .t = t_in,
        .n = n,
        .tan = tan,
        .bit = bit,
        .u = (dot(p, tan) + cube_half) / (2 * cube_half) * rep,
        .v = (dot(p, bit) + cube_half) / (2 * cube_half) * rep,
        .len_u = 2 * cube_half / rep,
        .len_v = 2 * cube_half / rep,
    };
}

const Scene = struct {
    v: View,
    tex: Tex,
    // the turn, as the rows of the matrix that takes the scene's directions into the object's frame
    inv: [3]V3,
    light: V3, // towards the light, in the object's frame
    hmax: f32,

    fn toObject(s: *const Scene, a: V3) V3 {
        return .{ dot(s.inv[0], a), dot(s.inv[1], a), dot(s.inv[2], a) };
    }

    /// The colour one ray sees: from the camera at `eye`, towards `dir` (not unit length needed).
    fn see(s: *const Scene, eye: V3, dir_in: V3) V3 {
        const dir = norm(dir_in);
        const o = s.toObject(sub(eye, .{ 0, 0, distance }));
        const d = s.toObject(dir);
        const rep: f32 = @floatFromInt(s.v.repeats);
        const hit: ?Hit = switch (s.v.shape) {
            .sphere => hitSphere(o, d, rep),
            .plane => hitPlane(o, d, rep),
            .cube => hitCube(o, d, rep),
        };
        const h = hit orelse return s.backdrop(eye, dir);
        // the ray below the surface, in the surface's own frame
        const vx = dot(d, h.tan);
        const vy = dot(d, h.bit);
        const vz = @max(-dot(d, h.n), 0.15); // how steeply it goes in; a grazing ray is not followed to the horizon
        var u = h.u;
        var v = h.v;
        var sunk: f32 = 0;
        if (s.hmax > 0) {
            const steps: usize = 48;
            const du = vx / vz * s.hmax / h.len_u;
            const dv = vy / vz * s.hmax / h.len_v;
            var prev_gap: f32 = 0;
            var k: usize = 0;
            sunk = 1;
            while (k <= steps) : (k += 1) {
                const f = @as(f32, @floatFromInt(k)) / @as(f32, @floatFromInt(steps));
                const gap = s.tex.sample(.depth, h.u + du * f, h.v + dv * f) - f; // the relief is still below the ray while positive
                if (gap <= 0) {
                    sunk = if (k == 0) 0 else f - (1.0 / @as(f32, @floatFromInt(steps))) * gap / @min(gap - prev_gap, -1e-6);
                    break;
                }
                prev_gap = gap;
            }
            u = h.u + du * sunk;
            v = h.v + dv * sunk;
        }
        // the relief's own slope there turns the surface
        var n = h.n;
        if (s.hmax > 0) {
            const eu = 1.0 / @as(f32, @floatFromInt(s.tex.w));
            const ev = 1.0 / @as(f32, @floatFromInt(s.tex.h));
            // depth rises downward, so the height's slope is its negative
            const sx = (s.tex.sample(.depth, u + eu, v) - s.tex.sample(.depth, u - eu, v)) * s.hmax / (2 * eu * h.len_u);
            const sy = (s.tex.sample(.depth, u, v + ev) - s.tex.sample(.depth, u, v - ev)) * s.hmax / (2 * ev * h.len_v);
            n = norm(add(add(mul(h.tan, sx), mul(h.bit, sy)), h.n));
        }
        const albedo = s.tex.sample(.colour, u, v);
        const diffuse = @max(dot(n, s.light), 0.0);
        const half = norm(sub(s.light, d));
        var sp = @max(dot(n, half), 0.0);
        sp *= sp; // to the 32nd power by five squarings
        sp *= sp;
        sp *= sp;
        sp *= sp;
        sp *= sp;
        const hollow = 1.0 - 0.35 * sunk; // what lies deep gets less of the sky
        const lit = (0.22 + 0.86 * diffuse) * hollow;
        return .{ albedo[0] * lit + 0.18 * sp, albedo[1] * lit + 0.18 * sp, albedo[2] * lit + 0.18 * sp };
    }

    /// The wall behind the object: grey, darker towards the corners, with faint lines one unit apart, so that the
    /// eyes have something to hold at its depth.
    fn backdrop(s: *const Scene, eye: V3, dir: V3) V3 {
        _ = s;
        const t = (wall - eye[2]) / dir[2];
        const x = eye[0] + dir[0] * t;
        const y = eye[1] + dir[1] * t;
        const fx = x - @floor(x);
        const fy = y - @floor(y);
        const line: f32 = if (fx < 0.03 or fy < 0.03) 0.05 else 0;
        const far = @min((x * x + y * y) / 40.0, 1.0);
        const g = 0.17 - 0.07 * far + line;
        return .{ g, g, g * 1.04 };
    }
};

/// Draw the pair: the left eye's picture first, each `eye_w` by `h` pixels. `lit` is the texture; `relief` is the
/// height picture of the same size, or null for the texture's own brightness.
pub fn draw(a: Alloc, lit: *const render.Picture, relief: ?*const render.Picture, v: View) Refused!stereo.Pair {
    if (v.eye_w < 16 or v.h < 16 or v.eye_w > 8192 or v.h > 8192) return msg.refuse("the material view is {d} by {d} pixels an eye; it is drawn at 16 to 8192", .{ v.eye_w, v.h });
    if (!(v.relief >= 0 and v.relief <= 0.5)) return msg.refuse("the relief's depth {d} is outside 0..0.5 of the object's radius", .{v.relief});
    if (!(v.black >= 0 and v.surface <= 255 and v.black < v.surface)) return msg.refuse("the deepest level {d} must lie below the surface level {d}, both within 0..255", .{ v.black, v.surface });
    if (v.repeats < 1 or v.repeats > 16) return msg.refuse("the texture repeats {d} times; 1 to 16", .{v.repeats});
    if (v.quality < 1 or v.quality > 2) return msg.refuse("the quality is 1 or 2, not {d}", .{v.quality});
    if (v.bits != 8 and v.bits != 16) return msg.refuse("a picture is handed out with 8 or 16 bits a channel, not {d}", .{v.bits});
    if (!std.math.isFinite(v.yaw) or !std.math.isFinite(v.pitch)) return msg.refuse("the object's turn is not a number", .{});
    const src = relief orelse lit;
    if (src.w != lit.w or src.h != lit.h) return msg.refuse("the two pictures are {d}x{d} and {d}x{d}; they must match, nothing is resized", .{ lit.w, lit.h, src.w, src.h });
    const n = @as(usize, lit.w) * lit.h;
    const depth = a.alloc(f32, n) catch return msg.oom("the picture");
    defer a.free(depth);
    const st: Tex = .{ .w = src.w, .h = src.h, .px = src.rgba, .bits = src.bits, .depth = depth };
    const from_alpha = relief == null and v.relief_alpha;
    for (0..n) |i| {
        // the height on the scale of 0 to 255: the picture's alpha, or its brightness with the weights of the stereo step
        const hv = if (from_alpha) st.at(i, 3) * 255.0 else (st.at(i, 0) * 77 + st.at(i, 1) * 150 + st.at(i, 2) * 29) / 256.0 * 255.0;
        depth[i] = std.math.clamp((v.surface - hv) / (v.surface - v.black), 0, 1);
    }
    const yaw = modern.ops.c.sincosTurns(v.yaw);
    const pit = modern.ops.c.sincosTurns(v.pitch);
    // the object's axes in the scene: first turned about the axis across (pitch), then about the upright (yaw)
    const ax: V3 = .{ yaw[1], 0, -yaw[0] };
    const ay: V3 = .{ yaw[0] * pit[0], pit[1], yaw[1] * pit[0] };
    const az: V3 = .{ yaw[0] * pit[1], -pit[0], yaw[1] * pit[1] };
    var sc: Scene = .{
        .v = v,
        .tex = .{ .w = lit.w, .h = lit.h, .px = lit.rgba, .bits = lit.bits, .depth = depth },
        .inv = .{ ax, ay, az },
        .light = undefined,
        .hmax = v.relief * sphere_radius,
    };
    sc.light = sc.toObject(norm(.{ -0.45, 0.60, -0.66 })); // from the upper left, in front
    const e: usize = v.eye_w;
    const hh: usize = v.h;
    const px: usize = if (v.bits == 16) 8 else 4;
    var p: stereo.Pair = .{ .a = a, .eye_w = v.eye_w, .h = v.h, .bits = v.bits };
    p.rgba = a.alloc(u8, e * 2 * hh * px) catch return msg.oom("the picture");
    const aspect = @as(f32, @floatFromInt(e)) / @as(f32, @floatFromInt(hh));
    const half_w = half_height * aspect;
    const q: usize = v.quality;
    const qf: f32 = @floatFromInt(q);
    for (0..2) |eye_k| {
        const ex: f32 = if (!v.two_cameras) 0 else if (eye_k == 0) -interaxial / 2.0 else interaxial / 2.0;
        const eye: V3 = .{ ex, 0, 0 };
        for (0..hh) |y| {
            for (0..e) |x| {
                var c: V3 = .{ 0, 0, 0 };
                for (0..q) |sy| {
                    for (0..q) |sx| {
                        // the place in the window this ray goes through: the same window for both cameras
                        const wx = ((@as(f32, @floatFromInt(x)) + (@as(f32, @floatFromInt(sx)) + 0.5) / qf) / @as(f32, @floatFromInt(e)) * 2.0 - 1.0) * half_w;
                        const wy = (1.0 - (@as(f32, @floatFromInt(y)) + (@as(f32, @floatFromInt(sy)) + 0.5) / qf) / @as(f32, @floatFromInt(hh)) * 2.0) * half_height;
                        c = add(c, sc.see(eye, .{ wx - ex, wy, distance }));
                    }
                }
                c = mul(c, 1.0 / (qf * qf));
                const o = (y * 2 * e + eye_k * e + x) * px;
                inline for (0..3) |k| {
                    const val = std.math.clamp(c[k], 0, 1);
                    if (v.bits == 16) {
                        std.mem.writeInt(u16, p.rgba[o + 2 * k ..][0..2], @intFromFloat(@floor(val * 65535.0 + 0.5)), .little);
                    } else p.rgba[o + k] = @intFromFloat(@floor(val * 255.0 + 0.5));
                }
                if (v.bits == 16) std.mem.writeInt(u16, p.rgba[o + 6 ..][0..2], 65535, .little) else p.rgba[o + 3] = 255;
            }
        }
    }
    return p;
}

// ---- a job: what a drawing process needs to draw the material view ------------------------------------------------
// "SWM1", the shape, flags (bit 0 no relief picture: the height is the picture's own, bit 1 two cameras, bit 2 the
// picture's own height is its alpha, else its brightness), the eye's width and
// height, yaw, pitch and the relief's depth (single precision), the deepest and the surface level, the repeats, the
// quality, the lengths of the two packed graphs (fourteen 32-bit words, least significant byte first), then the two
// packed graphs: the picture, and the relief (absent with flag bit 0).

pub const job_magic = "SWM1";
const job_head = 56;

pub fn isJob(b: []const u8) bool {
    return b.len >= 4 and std.mem.eql(u8, b[0..4], job_magic);
}

pub fn packJob(a: Alloc, v: View, luma: bool, first: []const u8, second: []const u8) Refused![]u8 {
    const out = a.alloc(u8, job_head + first.len + second.len) catch return msg.oom("the picture");
    @memcpy(out[0..4], job_magic);
    const put = struct {
        fn f(b: []u8, k: usize, x: u32) void {
            std.mem.writeInt(u32, b[4 * k ..][0..4], x, .little);
        }
    }.f;
    put(out, 1, @intFromEnum(v.shape));
    put(out, 2, @as(u32, @intFromBool(luma)) | (@as(u32, @intFromBool(v.two_cameras)) << 1) | (@as(u32, @intFromBool(v.relief_alpha)) << 2));
    put(out, 3, v.eye_w);
    put(out, 4, v.h);
    put(out, 5, @bitCast(v.yaw));
    put(out, 6, @bitCast(v.pitch));
    put(out, 7, @bitCast(v.relief));
    put(out, 8, @intFromFloat(v.black));
    put(out, 9, @intFromFloat(v.surface));
    put(out, 10, v.repeats);
    put(out, 11, v.quality);
    put(out, 12, @intCast(first.len));
    put(out, 13, @intCast(second.len));
    @memcpy(out[job_head..][0..first.len], first);
    @memcpy(out[job_head + first.len ..], second);
    return out;
}

/// The job of the material view of one operator of a document. The relief is the document's own where the
/// document is a picture with its relief and the operator is that picture. Anywhere else it is the picture's own
/// height: `view.relief_alpha` as the caller set it, or with `by_rule` the rule: a modern operator holds its
/// height in its alpha, an operator of werkkzeug3 or of pull request #108 has none there, so its brightness is read.
pub fn jobOfDoc(a: Alloc, d: *const @import("kfile.zig").Doc, net: *const @import("graph.zig").Net, id: u32, view: View, by_rule: bool) Refused![]u8 {
    var v = view;
    if (by_rule) {
        v.relief_alpha = if (d.indexOfId(id)) |i| modern.isModern(d.ops.items[i].class) else false;
    }
    const one = try stereo.packOf(d, net, id, "the material view needs an operator of the document that is a picture");
    defer a.free(one);
    const st = d.stereo;
    var luma = true;
    var two: []u8 = &.{};
    defer if (two.len != 0) a.free(two);
    if (st.kind == .relief and st.first == id) {
        v.black = st.depth[2];
        v.surface = st.depth[3];
        v.relief_alpha = false; // the document says what its relief is: its own brightness, or the operator named
        if (!st.luma and st.second != 0) {
            two = try stereo.packOf(d, net, st.second, "the stereo picture is not complete: no operator of the document is named as the relief");
            luma = false;
        }
    }
    return packJob(a, v, luma, one, two);
}

/// Draw a job's pair. The pictures are drawn at the bits the limits ask for, and the pair is handed out at them.
pub fn drawJob(a: Alloc, b: []const u8, lim: render.Limits, apart: bool) Refused!stereo.Pair {
    const bad = "the material view was asked for with values that do not fit";
    if (!isJob(b) or b.len < job_head) return msg.refuse(bad, .{});
    const get = struct {
        fn f(x: []const u8, k: usize) u32 {
            return std.mem.readInt(u32, x[4 * k ..][0..4], .little);
        }
    }.f;
    const l1: usize = get(b, 12);
    const l2: usize = get(b, 13);
    const luma = get(b, 2) & 1 != 0;
    if (get(b, 1) > 2 or l1 == 0 or l1 > b.len - job_head or l2 != b.len - job_head - l1 or (!luma and l2 == 0)) return msg.refuse(bad, .{});
    var one = try stereo.drawOne(a, b[job_head..][0..l1], lim, apart);
    defer one.deinit();
    var two: render.Picture = .{ .a = a };
    defer two.deinit();
    if (!luma) two = try stereo.drawOne(a, b[job_head + l1 ..], lim, apart);
    const v: View = .{
        .shape = @enumFromInt(get(b, 1)),
        .two_cameras = get(b, 2) & 2 != 0,
        .eye_w = get(b, 3),
        .h = get(b, 4),
        .yaw = @bitCast(get(b, 5)),
        .pitch = @bitCast(get(b, 6)),
        .relief = @bitCast(get(b, 7)),
        .black = @floatFromInt(get(b, 8) & 0xff),
        .surface = @floatFromInt(get(b, 9) & 0xff),
        .repeats = get(b, 10),
        .quality = get(b, 11),
        .relief_alpha = get(b, 2) & 4 != 0,
        .bits = lim.bits,
    };
    var p = try draw(a, &one, if (luma) null else &two, v);
    p.ops = one.ops + two.ops;
    p.text_handed_on = one.text_handed_on + two.text_handed_on;
    p.seconds = one.seconds + two.seconds;
    p.peak_bytes = @max(one.peak_bytes, two.peak_bytes);
    // the parallax of the nearest and of the farthest thing in the scene, in the picture's pixels: what lies in
    // front of the window is `pop_px` in front, the wall is `sunk_px` behind
    const window_w = 2.0 * half_height * @as(f32, @floatFromInt(v.eye_w)) / @as(f32, @floatFromInt(v.h));
    const k: f32 = if (v.two_cameras) interaxial * @as(f32, @floatFromInt(v.eye_w)) / window_w else 0;
    p.sunk_px = k * (1.0 - distance / wall);
    p.pop_px = k * (distance / nearest(v) - 1.0);
    return p;
}

/// The depth of the nearest point of the object from the cameras (the sphere's front; for the plane and the cube
/// the nearest corner as they are turned).
pub fn nearest(v: View) f32 {
    if (v.shape == .sphere) return distance - sphere_radius;
    const yaw = modern.ops.c.sincosTurns(v.yaw);
    const pit = modern.ops.c.sincosTurns(v.pitch);
    const half: f32 = if (v.shape == .plane) plane_half else cube_half;
    const zs: f32 = if (v.shape == .plane) 0 else cube_half;
    // the depth of a corner (x, y, z) of the object: the third row of the turn
    var near: f32 = distance;
    for ([_]f32{ -1, 1 }) |sx| {
        for ([_]f32{ -1, 1 }) |sy| {
            for ([_]f32{ -1, 1 }) |sz| {
                const z = -yaw[0] * sx * half + yaw[1] * pit[0] * sy * half + yaw[1] * pit[1] * sz * zs;
                near = @min(near, distance + z);
            }
        }
    }
    return near;
}
