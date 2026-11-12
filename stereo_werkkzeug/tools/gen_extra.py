#!/usr/bin/env python3
"""Make the table and the calling code of the bitmap operators of fr_public pull request #108 (extra/pr108) from
the pull request's own operator file, which is carried unchanged:

    tools/gen_extra.py extra/pr108/wz4frlib/wz4_extra_ops.ops src/extra_gen.zig src/extra_gen.inc [tests/reference/extra]

Each `operator GenBitmap NAME(...)` becomes one class. Its `parameter` block becomes parameter words, one per value
(a werkkzeug4 `flags` choice a cycle, the two halves of `Size` a width and a height, a channel mask one off/on
word per channel, an `array` a count and eight rows); its `code` block is compiled as the pull request wrote it,
around a `para`, a `cmd`, `in0`..`in3` and an `out` of this file's making. The mesh operators are not taken (this
program makes textures). Licence of this file: BSD 2-clause, see LICENSE.txt."""
import re, sys

RENAME = {'Noise': 'WhiteNoise', 'Scatter': 'ScatterSample'}   # names the fitter's operators already have
ROWS = 8
SIZES = '1|2|4|8|16|32|64|128|256|512|1024|2048|4096|8192'

def num(t):
    t = t.strip()
    return float(int(t, 16)) if t.lower().startswith('0x') else float(t)

def parse(path):
    text = open(path, encoding='utf-8').read()
    ops = []
    for name, ins, body in re.findall(r'operator GenBitmap (\w+)\(([^)]*)\)\s*\{(.*?)\n\}\n', text, re.S):
        m = re.search(r'parameter\s*\{(.*?)\n  \}\s*\n\s*code\s*\{(.*)\n  \}', body, re.S)
        if not m:
            sys.exit('gen_extra: %s has no parameter and code blocks' % name)
        ptext, code = m.group(1), m.group(2)
        inputs = [x.strip() for x in ins.split(',') if x.strip()]
        need = sum(1 for x in inputs if not x.startswith('?'))
        op = {'name': RENAME.get(name, name), 'theirs': name, 'min': max(need, 1 if inputs else 0), 'max': len(inputs),
              'words': [], 'fields': [], 'fill': [], 'code': code, 'array': None}
        # join a declaration that runs over two lines, drop the conditions (every word is always there)
        ptext = re.sub(r'"\s*\n\s*"', '', ptext)
        arr = re.search(r'array\s*\{(.*?)\}', ptext, re.S)
        main = ptext if not arr else ptext[:arr.start()] + ptext[arr.end():]
        for line in main.split('\n'):
            l = line.strip()
            if not l or l in '{}' or l.startswith('if('):
                continue
            decl(op, l, None)
        if arr:
            op['array'] = []
            op['words'].append(('i', 'points', 2, 1, ROWS, 1, ''))
            op['fill'].append('  CMD.ArrayCount = (sInt) W(%d);' % (len(op['words']) - 1))
            fields = [l.strip() for l in arr.group(1).split('\n') if l.strip()]
            for row in range(ROWS):
                for l in fields:
                    decl(op, l, row)
        ops.append(op)
    return ops

def decl(op, l, row):
    m = re.match(r'(flags|int|float|color)\s+(\w+)(\[(\d+)\])?\s*("([^"]*)")?\s*\((.*)\)\s*(=\s*(.*?))?;$', l)
    if not m:
        sys.exit('gen_extra: %s: a parameter line this generator does not know: %s' % (op['theirs'], l))
    kind, name, _, count, _, shown, args, _, default = m.groups()
    count = int(count) if count else 1
    label = (shown if shown else re.sub(r'(?<=[a-z])(?=[A-Z0-9])', ' ', name)).lower()
    w = op['words']
    at = len(w)
    if row is not None:
        # one row of the array: defaults that make a plain ramp from the first row to the second
        if row == 0:
            op['array'].append((kind, name))
        lab = '%s %d' % (label, row + 1)
        if kind == 'float':
            lo, hi, step = rng(args)
            w.append(('f', lab, min(float(row), 1.0) * hi if hi == 1 else lo, lo, hi, step, ''))
            op['fill'].append('  ROWS[%d].%s = F(%d);' % (row, name, at))
        elif kind == 'color':
            w.append(('c', lab, 0xff000000 if row == 0 else 0xffffffff, 0, 0xffffffff, 1, ''))
            op['fill'].append('  ROWS[%d].%s = W(%d);' % (row, name, at))
        else:
            sys.exit('gen_extra: %s: an array row of kind %s' % (op['theirs'], kind))
        return
    if kind == 'flags' and name == 'Size':
        d = int(num(default))
        w.append(('y', 'width', d & 0xff, 0, 13, 1, SIZES))
        w.append(('y', 'height', (d >> 8) & 0xff, 0, 13, 1, SIZES))
        op['fields'].append('sInt Size;')
        op['fill'].append('  P.Size = (sInt) (W(%d) | (W(%d) << 8));' % (at, at + 1))
    elif kind == 'flags' and '*' in args:
        # a mask: "*0-|red:*1-|green..." one off/on word per bit
        bits = re.findall(r'\*(\d+)-\|(\w+)', args)
        d = int(num(default))
        op['fields'].append('sInt %s;' % name)
        parts = []
        for bit, nm in bits:
            w.append(('y', nm, (d >> int(bit)) & 1, 0, 1, 1, 'off|on'))
            parts.append('(W(%d) << %s)' % (len(w) - 1, bit))
        op['fill'].append('  P.%s = (sInt) (%s);' % (name, ' | '.join(parts)))
    elif kind == 'flags':
        choices = '|'.join(c.strip() for c in args.strip().strip('"').split('|'))
        w.append(('y', label, int(num(default or '0')), 0, choices.count('|'), 1, choices))
        op['fields'].append('sInt %s;' % name)
        op['fill'].append('  P.%s = (sInt) W(%d);' % (name, at))
    elif kind in ('int', 'float'):
        lo, hi, step = rng(args)
        defs = [num(x) for x in default.strip('{} ').split(',')] if default else [lo]
        if len(defs) == 1:
            defs = defs * count
        ctype = 'sInt' if kind == 'int' else 'sF32'
        op['fields'].append('%s %s%s;' % (ctype, name, '[%d]' % count if count > 1 else ''))
        for k in range(count):
            lab = label if count == 1 else '%s %d' % (label, k + 1)
            w.append(('i' if kind == 'int' else 'f', lab, defs[k], lo, hi, step if kind == 'float' else 1, ''))
            get = '(sInt) W(%d)' % (at + k) if kind == 'int' else 'F(%d)' % (at + k)
            op['fill'].append('  P.%s%s = %s;' % (name, '[%d]' % k if count > 1 else '', get))
    else:
        w.append(('c', label, int(num(default)), 0, 0xffffffff, 1, ''))
        op['fields'].append('sU32 %s;' % name)
        op['fill'].append('  P.%s = W(%d);' % (name, at))

def rng(args):
    m = re.match(r'\s*(-?[\d.]+)\s*\.\.\s*(-?[\d.]+)(\s+step\s+([\d.]+))?', args)
    if not m:
        sys.exit('gen_extra: a range this generator does not know: %s' % args)
    return float(m.group(1)), float(m.group(2)), float(m.group(4)) if m.group(4) else 0.01

def zig(ops, path):
    o = ['//! Made by tools/gen_extra.py from extra/pr108/wz4frlib/wz4_extra_ops.ops (fr_public pull request #108, by wangxin).',
         '//! Do not change it by hand: change the generator and run it again.',
         'pub const Op = struct { name: []const u8, theirs: []const u8, min_inputs: u8, max_inputs: u8, first: u16, count: u16 };',
         'pub const Word = struct { kind: u8, label: []const u8, def: f64, min: f64, max: f64, step: f64, choices: []const u8 };',
         'pub const ops = [_]Op{']
    first = 0
    for op in ops:
        o.append('    .{ .name = "%s", .theirs = "%s", .min_inputs = %d, .max_inputs = %d, .first = %d, .count = %d },' % (op['name'], op['theirs'], op['min'], op['max'], first, len(op['words'])))
        first += len(op['words'])
    o += ['};', 'pub const words = [_]Word{']
    for op in ops:
        o.append('    // %s' % op['name'])
        for k, lab, d, lo, hi, step, ch in op['words']:
            o.append('    .{ .kind = \'%s\', .label = "%s", .def = %r, .min = %r, .max = %r, .step = %r, .choices = "%s" },' % (k, lab, float(d), float(lo), float(hi), float(step), ch))
    o.append('};')
    open(path, 'w').write('\n'.join(o) + '\n')

def cpp(ops, path):
    o = ['// Made by tools/gen_extra.py from extra/pr108/wz4frlib/wz4_extra_ops.ops (fr_public pull request #108, by wangxin).',
         '// Do not change it by hand: change the generator and run it again. Included at the end of src/bridge.cpp.',
         '// Each function fills the operator\'s `para` from its words and runs the pull request\'s own code block.',
         '#include "wz4frlib/wz4_extra_bitmap.hpp"',
         '#define W(k) (w[k])',
         '#define F(k) (wordf(w[k]))',
         'static inline sF32 wordf(sU32 x) { sF32 f; memcpy(&f, &x, 4); return f; }',
         'struct ExtraWord { char kind; const char *label; double lo, hi; };', '']
    for op in ops:
        n = op['theirs']
        o.append('struct ExtraPara%s { %s };' % (n, ' '.join(op['fields'])))
        if op['array'] is not None:
            o.append('struct GenBitmapArray%s { %s };' % (n, ' '.join('%s %s;' % ('sF32' if k == 'float' else 'sU32', f) for k, f in op['array'])))
        o.append('static GenBitmap *extra_%s(const sU32 *w, GenBitmap **I, int nin)' % n)
        o.append('{')
        o.append('  ExtraPara%s P; memset(&P, 0, sizeof(P)); ExtraPara%s *para = &P; (void) para;' % (n, n))
        if op['array'] is not None:
            o.append('  GenBitmapArray%s ROWS[%d]; struct { sInt ArrayCount; void *Array; } CMD = { 0, ROWS }, *cmd = &CMD;' % (n, ROWS))
        o += op['fill']
        for k in range(4):
            o.append('  GenBitmap *in%d = nin > %d ? I[%d] : 0; (void) in%d;' % (k, k, k, k))
        o.append('  GenBitmap *out = new GenBitmap;')
        o.append('  GenBitmap *made = [&]() -> GenBitmap * {')
        o.append(op['code'])
        o.append('    return out;')
        o.append('  }();')
        o.append('  if (!made) delete out;')
        o.append('  return made;')
        o.append('}')
        o.append('')
    o.append('static const ExtraWord extra_words[] = {')
    for op in ops:
        for k, lab, d, lo, hi, step, ch in op['words']:
            o.append('  { \'%s\', "%s", %r, %r },' % (k, lab, float(lo), float(hi)))
    o.append('};')
    o.append('static const struct { const char *name; int first, count, min_in, max_in; GenBitmap *(*run)(const sU32 *, GenBitmap **, int); } extra_ops[] = {')
    first = 0
    for op in ops:
        o.append('  { "%s", %d, %d, %d, %d, extra_%s },' % (op['name'], first, len(op['words']), op['min'], op['max'], op['theirs']))
        first += len(op['words'])
    o.append('};')
    o.append('#undef W')
    o.append('#undef F')
    open(path, 'w').write('\n'.join(o) + '\n')

def graphs(ops, folder):
    """One typed graph per operator at its defaults, for the tests: a maker alone, anything else on the makers
    Marble, Wood, Hexagon and Truchet (in that order, as many as it takes inputs)."""
    import os
    os.makedirs(folder, exist_ok=True)
    by = {o['name']: o for o in ops}
    def line(name, op, ins):
        vals = []
        for k, lab, d, lo, hi, step, ch in op['words']:
            vals.append('#%08x' % int(d) if k == 'c' else ('%.9g' % d if k == 'f' else '%d' % int(d)))
        return '%s %s %s %s' % (name, op['name'], ','.join(ins) if ins else '-', ' '.join(vals))
    for op in ops:
        t = []
        ins = []
        for k in range(op['max']):
            src = by[['Marble', 'Wood', 'Hexagon', 'Truchet'][k]]
            t.append(line('s%d' % k, src, []))
            ins.append('s%d' % k)
        t.append(line('v', op, ins))
        open(os.path.join(folder, op['name'] + '.txt'), 'w').write('\n'.join(t) + '\n')

if __name__ == '__main__':
    ops = parse(sys.argv[1])
    zig(ops, sys.argv[2])
    cpp(ops, sys.argv[3])
    if len(sys.argv) > 4:
        graphs(ops, sys.argv[4])
    print('gen_extra: %d operators, %d words' % (len(ops), sum(len(o['words']) for o in ops)))
