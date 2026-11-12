#!/usr/bin/env python3
"""The material view's two cameras against a prediction made here, from the scene's published numbers alone.

    material-proof.py WZ OUTDIR [--control toe-in|wide]

Draws a plain red texture on the sphere, the plane and the cube with `wz material` (no relief, so the outline is
the smooth shape's), finds the object's pixels in each eye (red well above blue; the wall is grey) and compares
their bounding box with the one predicted in closed form: every corner of the plane and the cube, and the tangent
lines of the sphere, projected through the window from each camera. Two cameras with parallel axes looking through
one window give: no vertical difference between the eyes (the rows must be the same), and the horizontal difference
interaxial * (1 - distance / z) * eye_width / window_width for a point at depth z.
--control predicts for cameras that would be wrong (turned inward, or twice as far apart): the check must then FAIL.
Prints one line per check; exit status 1 when a check failed."""
import math, os, struct, subprocess, sys

wz, out = sys.argv[1], sys.argv[2]
control = sys.argv[sys.argv.index('--control') + 1] if '--control' in sys.argv else None
os.makedirs(out, exist_ok=True)
# the scene's numbers, as include/stereo_werkkzeug.h and src/material.zig publish them
D, HH, E, WALL, R, PH, CH = 4.0, 1.45, 4.0 / 30.0, 7.0, 1.0, 1.15, 0.8
SIZE, YAW, PITCH = 512, 0.08, 0.06
if control == 'wide':
    E *= 2
graph = os.path.join(out, 'red.txt')
open(graph, 'w').write('v Flat - 8 8 #ffff0000\n')
passed = failed = 0

def check(ok, text):
    global passed, failed
    if ok: passed += 1
    else: failed += 1
    print(('ok    ' if ok else 'FAIL  ') + text)

def draw(shape, flat=False):
    path = os.path.join(out, shape + ('-flat' if flat else '') + '.raw')
    cmd = [wz, 'material', graph, path, '--shape', shape, '--size', str(SIZE), '--yaw', str(YAW), '--pitch', str(PITCH), '--relief', '0']
    if flat: cmd.append('--flat')
    r = subprocess.run(cmd, capture_output=True)
    if r.returncode != 0:
        print('FAIL  wz material %s: %s' % (shape, r.stderr.decode()[:300])); sys.exit(1)
    b = open(path, 'rb').read()
    ew, h = struct.unpack('<II', b[:8])
    return ew, h, b[8:]

def box(px, ew, h, eye):
    """the bounding box (first column, last column, first row, last row) of the object's pixels in one eye"""
    x0, x1, y0, y1 = ew, -1, h, -1
    for y in range(h):
        row = px[(y * 2 * ew + eye * ew) * 4:(y * 2 * ew + eye * ew + ew) * 4]
        for x in range(ew):
            if row[4 * x] - row[4 * x + 2] > 30:
                if x < x0: x0 = x
                if x > x1: x1 = x
                if y < y0: y0 = y
                if y > y1: y1 = y
    return x0, x1, y0, y1

def to_pixels(xw, yw, ew, h):
    half_w = HH * ew / h
    return (xw / half_w + 1) / 2 * ew, (1 - yw / HH) / 2 * h

def project(p, ex):
    """a point of the scene through the window from the camera at (ex, 0, 0); the cameras' axes are parallel"""
    x, y, z = p
    if control == 'toe-in':
        # cameras turned inward to look at the object's centre: the picture plane turns with them
        a = math.atan2(-ex, D)
        x, z = (x - ex) * math.cos(a) - z * math.sin(a), (x - ex) * math.sin(a) + z * math.cos(a)
        return x * D / z, y * D / z
    return ex + (x - ex) * D / z, y * D / z

def turned(p):
    """the object's point in the scene: turned about the axis across (pitch), then about the upright one (yaw)"""
    x, y, z = p
    sp, cp = math.sin(2 * math.pi * PITCH), math.cos(2 * math.pi * PITCH)
    sy, cy = math.sin(2 * math.pi * YAW), math.cos(2 * math.pi * YAW)
    y, z = y * cp - z * sp, y * sp + z * cp
    x, z = x * cy + z * sy, -x * sy + z * cy
    return x, y, z + D

def predicted(shape, ex, ew, h):
    if shape == 'sphere':
        # the tangent lines from the camera, across (in the plane y = 0) and upright (in the plane through the
        # camera and the centre)
        L = math.hypot(ex, D)
        al = math.asin(R / L)
        th = math.atan2(-ex, D)
        if control == 'toe-in':
            xs = [D * math.tan(-al), D * math.tan(al)]
        else:
            xs = [ex + D * math.tan(th - al), ex + D * math.tan(th + al)]
        # upright: the tangent plane touches the sphere at height R * sqrt(1 - (R / L)^2) and depth scaled by (1 - (R / L)^2)
        yt = R * math.sqrt(1 - (R / L) ** 2)
        zt = D * (1 - (R / L) ** 2)
        ys = [yt * D / zt, -yt * D / zt]
        pts = [(xs[0], 0), (xs[1], 0), (0, ys[0]), (0, ys[1])]
    else:
        half = PH if shape == 'plane' else CH
        zs = [0.0] if shape == 'plane' else [-CH, CH]
        pts = [project(turned((sx * half, sy * half, z)), ex) for sx in (-1, 1) for sy in (-1, 1) for z in zs]
    px = [to_pixels(x, y, ew, h) for x, y in pts]
    xs = [p[0] for p in px]; ys = [p[1] for p in px]
    # a pixel belongs to the object when its centre does
    return math.ceil(min(xs) - 0.5), math.floor(max(xs) - 0.5), math.ceil(min(ys) - 0.5), math.floor(max(ys) - 0.5)

for shape in ('sphere', 'plane', 'cube'):
    ew, h, px = draw(shape)
    got = [box(px, ew, h, 0), box(px, ew, h, 1)]
    want = [predicted(shape, -E / 2, ew, h), predicted(shape, E / 2, ew, h)]
    for k, name in ((0, 'left'), (1, 'right')):
        worst = max(abs(a - b) for a, b in zip(got[k], want[k]))
        check(worst <= 1, 'the %s in the %s eye: columns %d..%d, rows %d..%d; predicted %d..%d, %d..%d (at most 1 pixel apart: %d)' % ((shape, name) + got[k] + want[k] + (worst,)))
    check(got[0][2:] == got[1][2:], 'the %s: no vertical difference between the eyes (rows %d..%d in both)' % (shape, got[0][2], got[0][3]) if got[0][2:] == got[1][2:] else 'the %s: the eyes differ upright: rows %s and %s' % (shape, got[0][2:], got[1][2:]))
    shift = (got[1][0] - got[0][0], got[1][1] - got[0][1])
    wshift = (want[1][0] - want[0][0], want[1][1] - want[0][1])
    check(all(abs(a - b) <= 1 for a, b in zip(shift, wshift)) and shift != (0, 0), 'the %s: its left and right edge lie %d and %d pixels apart between the eyes (the right eye minus the left); predicted %d and %d' % ((shape,) + shift + wshift))
    ewf, hf, pf = draw(shape, flat=True)
    differ = sum(1 for y in range(hf) if pf[y * 2 * ewf * 4:(y * 2 * ewf + ewf) * 4] != pf[(y * 2 * ewf + ewf) * 4:(y + 1) * 2 * ewf * 4])
    check(differ == 0, 'the %s with one camera: the two halves are the same picture (%d of %d rows differ)' % (shape, differ, hf))
    both = sum(1 for y in range(h) if px[y * 2 * ew * 4:(y * 2 * ew + ew) * 4] != px[(y * 2 * ew + ew) * 4:(y + 1) * 2 * ew * 4])
    check(both > h // 2, 'the %s with two cameras: the eyes differ (%d of %d rows)' % (shape, both, h))
# the wall, behind everything: its lines one unit apart lie interaxial * (1 - distance / wall) apart between the eyes
ew, h, px = draw('sphere')
def line_at(eye):
    y = 10  # a row near the top, above the object
    row = px[(y * 2 * ew + eye * ew) * 4:(y * 2 * ew + eye * ew + ew) * 4]
    return [x for x in range(1, ew) if row[4 * x] > row[4 * (x - 1)] + 6]  # where a line begins
la, lb = line_at(0), line_at(1)
want = E * (1 - D / WALL) * ew / (2 * HH * ew / h)
got = [b - a for a, b in zip(la, lb)]
check(len(la) >= 3 and len(la) == len(lb) and all(abs(g - want) <= 1 for g in got), "the wall's lines lie %s pixels apart between the eyes; predicted %.2f (behind the screen)" % (got, want))
print('%d checks passed, %d failed' % (passed, failed))
sys.exit(1 if failed else 0)
