// Carve (version 1, row 1022): the WGSL twin of carve.zig, in two passes as Wear's twin draws its box. Pass 0 sums
// the darkness's source along each row over the radius (the second input's grey as a 15-bit whole number, else the
// material's own), into tmp; pass 1 sums those down the column, divides by the box and cuts the height: the level
// less the depth times the cut, the cut in a straight line from hi (none) to lo (the whole depth) of how much darker a
// place is than its box. The colour is the material's. The sums are whole numbers held in floats (exact to 2^24 along
// a row); the native code divides exact 64-bit sums, so far down a large box the two can differ in the last digits.
// Bindings: 1 the output, 2 the material, 3 the source (the material again when the graph gives none), 4 tmp.
@group(0) @binding(1) var<storage, read_write> outp: array<vec2<u32>>;
@group(0) @binding(2) var<storage, read> in0: array<vec2<u32>>;
@group(0) @binding(3) var<storage, read> in1: array<vec2<u32>>;
@group(0) @binding(4) var<storage, read_write> tmp: array<f32>;

fn src(i: u32) -> f32 {
    if (u.nin >= 2u) { return floor(greyOf(in1[i]) * 32767.0 + 0.5); }
    return floor(greyOf(in0[i]) * 32767.0 + 0.5);
}
fn clampi(x: i32, n: u32) -> u32 { return u32(min(i32(n) - 1, max(0, x))); }

@compute @workgroup_size(8, 8)
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
    if (id.x >= u.w || id.y >= u.h) { return; }
    let level = wf(1u);
    let depth = wf(2u);
    let around = wf(3u);
    let lo = wf(4u);
    let hi = wf(5u);
    let W = u.w;
    let H = u.h;
    let i = id.x;
    let j = id.y;
    let k = j * W + i;
    // the neighbourhood in whole pixels of this canvas, one at least
    let r = max(1, i32(floor(around / pxs() + 0.5)));
    if (u.pas == 0u) {
        var s = 0.0;
        for (var d = -r; d <= r; d++) { s += src(j * W + clampi(i32(i) + d, W)); }
        tmp[k] = s;
        return;
    }
    var s = 0.0;
    for (var d = -r; d <= r; d++) { s += tmp[clampi(i32(j) + d, H) * W + i]; }
    let b = s / f32((2 * r + 1) * (2 * r + 1));
    let dk = (src(k) - b) / 32767.0;
    var cut = 0.0;
    if (hi > lo) { cut = clamp01((hi - dk) / (hi - lo)); } else { cut = select(0.0, 1.0, dk <= lo); }
    let o = unpack(in0[k]);
    outp[k] = pack(vec4<f32>(o.x, o.y, o.z, level - depth * cut));
}
