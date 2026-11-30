//! A fitted texture's relief by its kind (row 1022). The person says what the picture shows (swz-fit --kind, the
//! Fit tool's How to Fit); the fitter never guesses it from the pixels. Daniel Campos Ramos, 30 November 2026:
//!   bark   "on the bark, it is a tree texture, and so it's dark colors as I said are fissures on it"; "the tree
//!          fissures are different, they can be softnened in one side and 90 degree, or even negative degree,
//!          deppending on the texture orientation and shadow levels of the dark part, the same principle apply - and
//!          where the trunk has swrils, that is a cut brench, so in the poped place, the normal parts are screen
//!          level and the dark parts sunk"; the three levels confirmed the same day ("correct."): knots popped,
//!          ordinary bark at the screen level, fissures sunk.
//!   brick  "on the brick mortar - no white, use light gray instead, and the previous version that had some levels
//!          going from the brick to the mortar was better (like a smooth corner arround the sharp brick corners that
//!          goes to the mortar, the mortar, if we saw it from the wall level instead of glazing directly, would be
//!          seen like this: u-u-u where - is the poped brick, and the mortar is half sunk, half "screen" level, so
//!          only the deepest valley is sunk on it"; the profile confirmed ("you got it").
//! The colour the fit found is kept; only the height (the alpha the modern operators carry) is the kind's. Both
//! kinds put the surface (the screen level) at height 0.5, the deepest point at 0 and the highest at 1, so the
//! three levels of a stereo picture are 0, 128 and 255 (the fitter writes them beside the procedure).
//! Readings, each from the picture's own pixels:
//!   - fissures: the picture's grey less the mean of its neighbourhood (the one, of 8 to 48 pixels each way at 1024,
//!     whose darkness Otsu's threshold splits most cleanly: Otsu's eta at its largest), the
//!     dark side of Otsu's threshold on it (Nobuyuki Otsu, 1979); the drawing's darkness at the same share is
//!     where Carve starts to cut. Each wall then has the slope of the drawing's own shading on that side: on four
//!     bark photographs the walls are symmetric on the whole and differ fissure by fissure (a third of the fissures
//!     have one wall at least twice the other), so no single slope for the picture is read.
//!   - knots: where the picture's lines turn away from their own main direction, read by the structure tensor
//!     (Josef Bigun and Gosta Granlund, 1987; Michael Kass and Andrew Witkin, 1987): its peaks above the 99th
//!     hundredth, each with the extent where the turning stays above half its height; the Swirl's turn is the one
//!     whose drawing turns the lines there as much as the picture does (drawn and read the same way).
//!   - the brick: the fitted layout's own words; its relief a Tiles of its own (hollow 1: a u; the edges rounded
//!     over the earlier brick's share of a piece, 0.164, measured on the relief of rows 473y/473z); the mortar's
//!     colours read on the lit half of the joint (close.zig), the shadow under each brick left to the hollow's light.
//! Licence: BSD 2-clause, see LICENSE.txt.
const std = @import("std");
const P = @import("p2p.zig");
const F = @import("mfit.zig");
const R = @import("readings.zig");
const M = @import("modern.zig");
const fit_messages = @import("fit_messages");

const alloc = std.heap.c_allocator;
const note = F.note;

pub const Kind = enum { none, bark, brick };

pub fn parse(v: []const u8) ?Kind {
    return std.meta.stringToEnum(Kind, v);
}

/// the share of a brick's pitch over which the earlier brick (rows 473y and 473z, the one Daniel preferred) rises
/// from its joint to its face on each side: the median of 738 crossings of its relief drawn at 1024 (42 pixels of
/// a pitch of 256)
pub const earlier_rounding: f32 = 0.164;

/// the surface (screen level), the deepest point and the highest point of a kind's relief
pub const level: f32 = 0.5;

pub const Levels = struct { black: u8 = 0, surface: u8 = 128, white: u8 = 255 };

// ---------------------------------------------------------------- the readings

/// the picture's grey at a side of at most `want` pixels, reduced by area (the full picture when it is given)
pub fn greyAt(img: P.Image, want: usize) struct { t: []f32, n: usize } {
    var n = img.w;
    while (n > want and n % 2 == 0) n /= 2;
    const k = img.w / n;
    const t = alloc.alloc(f32, n * n) catch unreachable;
    for (0..n) |y| {
        for (0..n) |x| {
            var s: f32 = 0;
            for (0..k) |dy| {
                for (0..k) |dx| {
                    const i = (y * k + dy) * img.w + x * k + dx;
                    s += img.rgb[3 * i] + img.rgb[3 * i + 1] + img.rgb[3 * i + 2];
                }
            }
            t[y * n + x] = s / (3.0 * @as(f32, @floatFromInt(k * k)));
        }
    }
    return .{ .t = t, .n = n };
}

/// the darkness against the neighbourhood: grey less its box mean over r pixels each way (the picture repeats)
pub fn darkness(t: []const f32, n: usize, r: usize) []f32 {
    const b = R.blur(t, n, r);
    for (b, 0..) |*v, i| v.* = t[i] - v.*;
    return b;
}

pub const Split = struct { thr: f32, eta: f32 };

/// Otsu's threshold (between-class variance at its largest) over 512 classes of the values, with the share of the
/// whole variance it separates (Otsu's eta)
pub fn otsu(v: []const f32) Split {
    var lo: f32 = 1e9;
    var hi: f32 = -1e9;
    for (v) |x| {
        lo = @min(lo, x);
        hi = @max(hi, x);
    }
    if (!(hi > lo)) return .{ .thr = lo, .eta = 0 };
    var hist = [_]f64{0} ** 512;
    for (v) |x| {
        const b: usize = @min(511, @as(usize, @intFromFloat((x - lo) / (hi - lo) * 512.0)));
        hist[b] += 1;
    }
    const total: f64 = @floatFromInt(v.len);
    var mt: f64 = 0;
    for (hist, 0..) |h, b| mt += h * (@as(f64, @floatFromInt(b)) + 0.5);
    var vt: f64 = 0;
    for (hist, 0..) |h, b| {
        const dv = (@as(f64, @floatFromInt(b)) + 0.5) - mt / total;
        vt += h / total * dv * dv;
    }
    var w0: f64 = 0;
    var m0: f64 = 0;
    var best: f64 = -1;
    var bi: usize = 0;
    for (hist, 0..) |h, b| {
        w0 += h;
        m0 += h * (@as(f64, @floatFromInt(b)) + 0.5);
        if (w0 <= 0 or w0 >= total) continue;
        const p0 = w0 / total;
        const sb = (mt / total * p0 - m0 / total) * (mt / total * p0 - m0 / total) / (p0 * (1 - p0));
        if (sb > best) {
            best = sb;
            bi = b;
        }
    }
    return .{ .thr = lo + (hi - lo) * (@as(f32, @floatFromInt(bi)) + 1.0) / 512.0, .eta = @floatCast(best / @max(vt, 1e-12)) };
}

/// the main direction of change (across the lines), in radians, from the whole picture's structure tensor
fn mainAngle(gx: []const f32, gy: []const f32) f32 {
    var xx: f64 = 0;
    var xy: f64 = 0;
    var yy: f64 = 0;
    for (gx, 0..) |a, i| {
        xx += a * a;
        xy += a * gy[i];
        yy += gy[i] * gy[i];
    }
    return @floatCast(0.5 * std.math.atan2(2 * xy, xx - yy));
}

/// three box blurs of radius r (about a Gaussian of sigma sqrt(r (r + 1)))
fn blur3(v: []const f32, n: usize, r: usize) []f32 {
    const a = R.blur(v, n, r);
    const b = R.blur(a, n, r);
    alloc.free(a);
    const c = R.blur(b, n, r);
    alloc.free(b);
    return c;
}

/// the radius of three box blurs whose sigma is about s
fn radiusFor(s: f32) usize {
    var r: usize = 1;
    while (@as(f32, @floatFromInt(r * (r + 1))) < s * s) r += 1;
    return r;
}

/// How far the lines turn from the picture's own main direction: |sin| of the local structure tensor's angle less
/// the main angle, weighted by how clearly lines run there, averaged over a neighbourhood (sigma `big`); the local
/// tensor over sigma `small`. theta0: the main angle (the photograph's, so a drawing is read against the same).
pub fn turning(t: []const f32, n: usize, small: f32, big: f32, theta0: ?f32) struct { d: []f32, theta0: f32 } {
    const gs = R.blur(t, n, 1);
    defer alloc.free(gs);
    const gx = alloc.alloc(f32, n * n) catch unreachable;
    defer alloc.free(gx);
    const gy = alloc.alloc(f32, n * n) catch unreachable;
    defer alloc.free(gy);
    for (0..n) |y| {
        const ym = (y + n - 1) % n;
        const yp = (y + 1) % n;
        for (0..n) |x| {
            const xm = (x + n - 1) % n;
            const xp = (x + 1) % n;
            // Sobel
            gx[y * n + x] = (gs[ym * n + xp] + 2 * gs[y * n + xp] + gs[yp * n + xp]) - (gs[ym * n + xm] + 2 * gs[y * n + xm] + gs[yp * n + xm]);
            gy[y * n + x] = (gs[yp * n + xm] + 2 * gs[yp * n + x] + gs[yp * n + xp]) - (gs[ym * n + xm] + 2 * gs[ym * n + x] + gs[ym * n + xp]);
        }
    }
    const th0 = theta0 orelse mainAngle(gx, gy);
    const pxx = alloc.alloc(f32, n * n) catch unreachable;
    defer alloc.free(pxx);
    const pxy = alloc.alloc(f32, n * n) catch unreachable;
    defer alloc.free(pxy);
    const pyy = alloc.alloc(f32, n * n) catch unreachable;
    defer alloc.free(pyy);
    for (0..n * n) |i| {
        pxx[i] = gx[i] * gx[i];
        pxy[i] = gx[i] * gy[i];
        pyy[i] = gy[i] * gy[i];
    }
    const rs = radiusFor(small);
    const jxx = blur3(pxx, n, rs);
    defer alloc.free(jxx);
    const jxy = blur3(pxy, n, rs);
    defer alloc.free(jxy);
    const jyy = blur3(pyy, n, rs);
    defer alloc.free(jyy);
    var mean_e: f64 = 0;
    for (0..n * n) |i| mean_e += jxx[i] + jyy[i];
    mean_e /= @floatFromInt(n * n);
    const dw = alloc.alloc(f32, n * n) catch unreachable;
    defer alloc.free(dw);
    const ww = alloc.alloc(f32, n * n) catch unreachable;
    defer alloc.free(ww);
    for (0..n * n) |i| {
        const e = jxx[i] + jyy[i];
        const coh = @sqrt((jxx[i] - jyy[i]) * (jxx[i] - jyy[i]) + 4 * jxy[i] * jxy[i]) / (e + 1e-12);
        const th: f32 = @floatCast(0.5 * std.math.atan2(2 * jxy[i], jxx[i] - jyy[i]));
        const w: f32 = @floatCast(coh * e / (mean_e + 1e-12));
        ww[i] = w;
        dw[i] = w * @abs(@sin(th - th0));
    }
    const rb = radiusFor(big);
    const a = blur3(dw, n, rb);
    defer alloc.free(a);
    const b = blur3(ww, n, rb);
    defer alloc.free(b);
    const out = alloc.alloc(f32, n * n) catch unreachable;
    for (0..n * n) |i| out[i] = a[i] / (b[i] + 1e-9);
    return .{ .d = out, .theta0 = th0 };
}

pub const Knot = struct { x: f32, y: f32, rx: f32, ry: f32, peak: f32 };

/// The knots: the turning map's highest places above its 99th hundredth, the highest first; each takes the places
/// around it where the turning stays above half way from the map's middle to its peak (up to `reach_px`), and no
/// later knot starts inside one taken, nor inside a knot's ellipse; a knot whose centre lies in an earlier knot's ellipse,
/// or whose ellipse holds an earlier knot's centre, is not counted twice. Radii from the region's second moments (twice
/// the spread each way).
pub fn knots(d: []const f32, n: usize, reach_px: f32, out: []Knot, med_out: *f32, p99_out: *f32) usize {
    const med = R.quantile(d, 0.5);
    const p99 = R.quantile(d, 0.99);
    med_out.* = med;
    p99_out.* = p99;
    const taken = alloc.alloc(bool, n * n) catch unreachable;
    defer alloc.free(taken);
    @memset(taken, false);
    const reach: i32 = @intFromFloat(@ceil(reach_px));
    var count: usize = 0;
    while (count < out.len) {
        var bi: usize = 0;
        var bv: f32 = -1;
        for (d, 0..) |v, i| {
            if (!taken[i] and v > bv) {
                bv = v;
                bi = i;
            }
        }
        if (bv <= p99) break;
        const cx: i32 = @intCast(bi % n);
        const cy: i32 = @intCast(bi / n);
        const half = med + 0.5 * (bv - med);
        var s0: f64 = 0;
        var sx: f64 = 0;
        var sy: f64 = 0;
        var sxx: f64 = 0;
        var syy: f64 = 0;
        var dy: i32 = -reach;
        while (dy <= reach) : (dy += 1) {
            var dx: i32 = -reach;
            while (dx <= reach) : (dx += 1) {
                const xx: usize = @intCast(@mod(cx + dx, @as(i32, @intCast(n))));
                const yy: usize = @intCast(@mod(cy + dy, @as(i32, @intCast(n))));
                const i = yy * n + xx;
                if (d[i] < half) continue;
                const fx: f64 = @floatFromInt(dx);
                const fy: f64 = @floatFromInt(dy);
                s0 += 1;
                sx += fx;
                sy += fy;
                sxx += fx * fx;
                syy += fy * fy;
            }
        }
        // the region is taken whole (and a little beyond), so a second peak of the same knot is not a knot
        dy = -reach;
        while (dy <= reach) : (dy += 1) {
            var dx: i32 = -reach;
            while (dx <= reach) : (dx += 1) {
                const xx: usize = @intCast(@mod(cx + dx, @as(i32, @intCast(n))));
                const yy: usize = @intCast(@mod(cy + dy, @as(i32, @intCast(n))));
                if (d[yy * n + xx] >= half or dx * dx + dy * dy <= @divTrunc(reach * reach, 4)) taken[yy * n + xx] = true;
            }
        }
        if (s0 < 9) continue;
        const mx = sx / s0;
        const my = sy / s0;
        const vx = @max(1.0, sxx / s0 - mx * mx);
        const vy = @max(1.0, syy / s0 - my * my);
        // the knot's whole ellipse is taken too: a second peak inside the knot is the same knot
        {
            const ex = 2.0 * @sqrt(vx);
            const ey = 2.0 * @sqrt(vy);
            const kx: i32 = cx + @as(i32, @intFromFloat(@round(mx)));
            const ky: i32 = cy + @as(i32, @intFromFloat(@round(my)));
            const rx: i32 = @intFromFloat(@ceil(ex));
            const ry: i32 = @intFromFloat(@ceil(ey));
            var qy: i32 = -ry;
            while (qy <= ry) : (qy += 1) {
                var qx: i32 = -rx;
                while (qx <= rx) : (qx += 1) {
                    const fx = @as(f64, @floatFromInt(qx)) / ex;
                    const fy = @as(f64, @floatFromInt(qy)) / ey;
                    if (fx * fx + fy * fy > 1.0) continue;
                    const xx: usize = @intCast(@mod(kx + qx, @as(i32, @intCast(n))));
                    const yy: usize = @intCast(@mod(ky + qy, @as(i32, @intCast(n))));
                    taken[yy * n + xx] = true;
                }
            }
        }
        const nf: f32 = @floatFromInt(n);
        const k: Knot = .{
            .x = @mod((@as(f32, @floatFromInt(cx)) + @as(f32, @floatCast(mx)) + 0.5) / nf, 1.0),
            .y = @mod((@as(f32, @floatFromInt(cy)) + @as(f32, @floatCast(my)) + 0.5) / nf, 1.0),
            .rx = 2.0 * @as(f32, @floatCast(@sqrt(vx))) / nf,
            .ry = 2.0 * @as(f32, @floatCast(@sqrt(vy))) / nf,
            .peak = bv,
        };
        // a knot whose centre lies in an earlier knot's ellipse, or whose ellipse holds an earlier knot's centre, is
        // that knot found again from another peak of its region (its region is taken above)
        var again = false;
        for (out[0..count]) |o| {
            const ex = k.x - o.x - @round(k.x - o.x);
            const ey = k.y - o.y - @round(k.y - o.y);
            const in_old = (ex / o.rx) * (ex / o.rx) + (ey / o.ry) * (ey / o.ry);
            const in_new = (ex / k.rx) * (ex / k.rx) + (ey / k.ry) * (ey / k.ry);
            if (in_old <= 1.0 or in_new <= 1.0) {
                again = true;
                break;
            }
        }
        if (again) continue;
        out[count] = k;
        count += 1;
    }
    return count;
}

/// the turning map's mean over a knot's ellipse (half its radii): how much the lines turn there
pub fn meanIn(d: []const f32, n: usize, k: Knot) f32 {
    const nf: f32 = @floatFromInt(n);
    const rx = @max(1.0, 0.5 * k.rx * nf);
    const ry = @max(1.0, 0.5 * k.ry * nf);
    const cx = k.x * nf - 0.5;
    const cy = k.y * nf - 0.5;
    var s: f64 = 0;
    var c: f64 = 0;
    const ex: i32 = @intFromFloat(@ceil(rx));
    const ey: i32 = @intFromFloat(@ceil(ry));
    var dy: i32 = -ey;
    while (dy <= ey) : (dy += 1) {
        var dx: i32 = -ex;
        while (dx <= ex) : (dx += 1) {
            const qx = @as(f32, @floatFromInt(dx)) / rx;
            const qy = @as(f32, @floatFromInt(dy)) / ry;
            if (qx * qx + qy * qy > 1) continue;
            const xx: usize = @intCast(@mod(@as(i32, @intFromFloat(@round(cx))) + dx, @as(i32, @intCast(n))));
            const yy: usize = @intCast(@mod(@as(i32, @intFromFloat(@round(cy))) + dy, @as(i32, @intCast(n))));
            s += d[yy * n + xx];
            c += 1;
        }
    }
    return @floatCast(s / @max(1, c));
}

// ---------------------------------------------------------------- the reliefs

fn levelsFile(prefix: []const u8, lv: Levels) void {
    var name: [1024]u8 = undefined;
    var line: [64]u8 = undefined;
    const path = std.fmt.bufPrint(&name, "{s}.relief", .{prefix}) catch return;
    const text = std.fmt.bufPrint(&line, "{d} {d} {d}\n", .{ lv.black, lv.surface, lv.white }) catch return;
    P.writeFile(path, text);
    note(fit_messages.kind_levels ++ "\n", .{ lv.black, lv.surface, lv.white });
}

/// Bark: Carve from the drawing's own darkness, then a Swirl at each knot the picture's lines turn about.
pub fn bark(g: *P.Graph, colour_in: usize, full: P.Image, prefix: []const u8, rungs: *std.ArrayList(F.Rung)) usize {
    var colour = colour_in;
    const gp = greyAt(full, 1024);
    defer alloc.free(gp.t);
    const n = gp.n;
    const nf: f32 = @floatFromInt(n);
    // 1. the neighbourhood the fissures are dark against: of 8 to 48 pixels each way (at 1024), the one whose darkness
    //    Otsu's threshold splits most cleanly (on bark photographs a flat peak at 16 to 24)
    var r: usize = 8;
    var best_eta: f32 = -1;
    for ([_]usize{ 8, 12, 16, 24, 32, 48 }) |rr| {
        const rs = @max(1, rr * n / 1024);
        const dt = darkness(gp.t, n, rs);
        const sp = otsu(dt);
        alloc.free(dt);
        if (sp.eta > best_eta + 1e-4) {
            best_eta = sp.eta;
            r = rs;
        }
    }
    const around: f32 = @as(f32, @floatFromInt(r)) / nf;
    const dp = darkness(gp.t, n, r);
    defer alloc.free(dp);
    const thr = otsu(dp).thr;
    var share: f32 = 0;
    for (dp) |v| share += if (v < thr) 1 else 0;
    share /= @floatFromInt(n * n);
    // 3. the drawing's darkness at the same share: where its cut starts; a tenth of that share: the whole depth
    var dc = F.drawNode(g, colour, n);
    const dd = darkness(dc.grey, n, r);
    dc.free();
    const hi = R.quantile(dd, share);
    const lo = R.quantile(dd, 0.1 * share);
    alloc.free(dd);
    note(fit_messages.kind_bark_fissures ++ "\n", .{ around, share, hi, lo });
    colour = F.add(g, F.mk(F.K_CARVE, &.{ 1, level, level, around, lo, hi }, &.{colour}));
    note(fit_messages.kind_bark_surface ++ "\n", .{ level, level });
    rungs.append(alloc, .{ .root = colour, .label = fit_messages.step_bark_relief }) catch unreachable;
    // 4. knots: where the lines turn from the picture's own direction
    // the lines' direction over a quarter of that neighbourhood, the turning averaged over 0.85 of it, a knot's
    // extent up to five times it
    const rf: f32 = @floatFromInt(r);
    const small = 0.25 * rf;
    const big = 0.85 * rf;
    const tp = turning(gp.t, n, small, big, null);
    defer alloc.free(tp.d);
    var ks: [8]Knot = undefined;
    var med: f32 = 0;
    var p99: f32 = 0;
    const nk = knots(tp.d, n, 5.0 * rf, &ks, &med, &p99);
    if (nk == 0) {
        note(fit_messages.kind_bark_no_knot ++ "\n", .{p99});
    } else {
        for (ks[0..nk]) |k0| {
            var k = k0;
            k.rx = std.math.clamp(k.rx, 0.004, 0.25);
            k.ry = std.math.clamp(k.ry, 0.25 * k.rx, 4.0 * k.rx);
            const want = meanIn(tp.d, n, k);
            note(fit_messages.kind_bark_knot ++ "\n", .{ k.x, k.y, 2 * k.rx, 2 * k.ry, want, med });
            // the turn whose drawing turns the lines there as the picture's do (both read the same way, against
            // the picture's own main direction)
            var best_t: f32 = 0.1;
            var best_d: f32 = 1e9;
            // half a turn at most: a knot's lines bend round its centre; beyond that the drawing is a spiral
            for ([_]f32{ 0.1, 0.2, 0.3, 0.4, 0.5 }) |turn| {
                const keep = g.n;
                const sw = F.add(g, F.mk(F.K_SWIRL, &.{ 1, k.x, k.y, k.rx, k.ry / k.rx, turn, 0 }, &.{colour}));
                var dw = F.drawNode(g, sw, n);
                g.n = keep;
                const tw = turning(dw.grey, n, small, big, tp.theta0);
                dw.free();
                const got = meanIn(tw.d, n, k);
                alloc.free(tw.d);
                note(fit_messages.kind_bark_knot_turn ++ "\n", .{ turn, got, want });
                if (@abs(got - want) < best_d) {
                    best_d = @abs(got - want);
                    best_t = turn;
                }
            }
            colour = F.add(g, F.mk(F.K_SWIRL, &.{ 1, k.x, k.y, k.rx, k.ry / k.rx, best_t, 1.0 - level }, &.{colour}));
            // the trials drew the whole procedure many times: the memory of drawn pictures is emptied
            P.cacheClear();
            note(fit_messages.kind_bark_knot_drawn ++ "\n", .{ best_t, 1.0 - level });
        }
        rungs.append(alloc, .{ .root = colour, .label = fit_messages.step_bark_knots }) catch unreachable;
    }
    levelsFile(prefix, .{});
    return colour;
}

/// Brick: the relief by a Tiles of its own (the fitted layout, a u, the earlier brick's rounded edge), laid into the
/// height under the colour, which stays as fitted.
pub fn brick(g: *P.Graph, colour_in: usize, tiles: usize, prefix: []const u8, rungs: *std.ArrayList(F.Rung)) usize {
    var rt = g.nodes[tiles];
    const ver = rt.w[0];
    if (ver < 3) {
        // version 3's words: the hollow, the second seed's offset, the framed tiles' inner square
        rt.w[24] = P.wordOf(0);
        rt.w[25] = P.wordOf(0.5);
        rt.w[26] = P.wordOf(0.5);
        rt.w[27] = P.wordOf(0.33);
        rt.w[0] = 3;
        if (ver < 2) {
            // version 2's words at their starting values: no chips, no grain, no stain
            rt.w[17] = P.wordOf(0);
            rt.w[18] = @bitCast(@as(i32, 64));
            rt.w[19] = P.wordOf(0);
            rt.w[20] = @bitCast(@as(i32, 256));
            rt.w[21] = @bitCast(@as(i32, 3));
            rt.w[22] = P.wordOf(0);
            rt.w[23] = @bitCast(@as(i32, 16));
        }
    }
    rt.nw = @intCast(M.wordsFor(F.K_TILES, rt.w[0]));
    rt.w[6] = P.wordOf(earlier_rounding);
    rt.w[24] = P.wordOf(1.0);
    rt.keep = true;
    rt.lock = true;
    const relief = F.add(g, rt);
    // its height only: a Ramp of black passes the height through
    const blk = F.colourWord(.{ 0, 0, 0 });
    const black = F.add(g, F.mk(F.K_RAMP, &.{ 1, 2, 0, blk, 1, blk, 1, blk, 1, blk, 1, blk, 1, blk, 1, blk, 1, blk }, &.{relief}));
    // laid into the colour's height everywhere (the mask's grey, 0, is under the falling threshold), the colour
    // unchanged (black added)
    const colour = F.add(g, F.mk(F.K_LAYER, &.{ 2, 2, 0.5, 0.4, 1, 1, 0.2 }, &.{ colour_in, black, black }));
    note(fit_messages.kind_brick_relief ++ "\n", .{earlier_rounding});
    rungs.append(alloc, .{ .root = colour, .label = fit_messages.step_brick_relief }) catch unreachable;
    levelsFile(prefix, .{});
    return colour;
}
