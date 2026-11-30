// Swirl (version 1, row 1022): the WGSL twin of swirl.zig. A knot: the picture turned about a centre of the whole
// picture, by `turn` at the centre and nothing at the rim, colour and height together, the height raised by `rise` in
// a smooth dome; outside the ellipse the picture as it is. The nearest repeat of the centre is found with Zig's
// rounding (halves away from zero; WGSL's round takes halves to even), the turn by the shared polynomial sine, the
// place read between pixels as the native sample reads it (bilinear, the canvas's edge repeated).
// Bindings: 1 the output, 2 the input.
@group(0) @binding(1) var<storage, read_write> outp: array<vec2<u32>>;
@group(0) @binding(2) var<storage, read> in0: array<vec2<u32>>;

fn zround(x: f32) -> f32 { return sign(x) * floor(abs(x) + 0.5); }
fn at(x: u32, y: u32) -> vec4<f32> { return unpack(in0[y * u.w + x]); }
fn sampleAt(x: f32, y: f32) -> vec4<f32> {
    let fx = min(max(x, 0.0), f32(u.w - 1u));
    let fy = min(max(y, 0.0), f32(u.h - 1u));
    let x0 = u32(floor(fx));
    let y0 = u32(floor(fy));
    let x1 = min(x0 + 1u, u.w - 1u);
    let y1 = min(y0 + 1u, u.h - 1u);
    let ax = fx - f32(x0);
    let ay = fy - f32(y0);
    let a = at(x0, y0);
    let b = at(x1, y0);
    let d = at(x0, y1);
    let e = at(x1, y1);
    return vec4<f32>(lerp(lerp(a.x, b.x, ax), lerp(d.x, e.x, ax), ay), lerp(lerp(a.y, b.y, ax), lerp(d.y, e.y, ax), ay),
                     lerp(lerp(a.z, b.z, ax), lerp(d.z, e.z, ax), ay), lerp(lerp(a.w, b.w, ax), lerp(d.w, e.w, ax), ay));
}

@compute @workgroup_size(8, 8)
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
    if (id.x >= u.w || id.y >= u.h) { return; }
    let cx = wf(1u);
    let cy = wf(2u);
    let r = wf(3u);
    let aspect = wf(4u);
    let turn = wf(5u);
    let rise = wf(6u);
    let ry = r * aspect;
    let p = pxs();
    let i = id.x;
    let j = id.y;
    let k = j * u.w + i;
    let v = cv(j);
    let dy = v - cy - zround(v - cy);
    let uu = cu(i);
    let dx = uu - cx - zround(uu - cx);
    let qx = dx / r;
    let qy = dy / ry;
    let dd = sqrt(qx * qx + qy * qy);
    if (dd >= 1.0) { outp[k] = in0[k]; return; }
    let f = 1.0 - ss(0.0, 1.0, dd);
    let sc = sincosTurns(-turn * f);
    let sx = qx * sc.y - qy * sc.x;
    let sy = qx * sc.x + qy * sc.y;
    let xi = f32(i) + (sx * r - dx) / p;
    let yj = f32(j) + (sy * ry - dy) / p;
    var o = sampleAt(xi, yj);
    o.w = o.w + rise * f;
    outp[k] = pack(o);
}
