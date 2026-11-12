//! extra: the bitmap operators of fr_public pull request #108, "61 new operators for the gaps in the bitmap and
//! mesh sets", by wangxin (wxthss82 on GitHub), as classes of their own after the modern operators.
//!
//! The pull request is open and unreviewed upstream; its files say "This file is distributed under a BSD license.
//! See LICENSE.txt", which is fr_public's own (altona_wz4/LICENSE.txt, BSD 2-clause). Its bitmap half
//! (extra/pr108/wz4frlib/wz4_extra_bitmap.cpp and .hpp) is carried unchanged and compiled as published; its
//! operator file (wz4_extra_ops.ops) is carried unchanged too, and tools/gen_extra.py makes this table and the
//! calling code from it (src/extra_gen.zig, src/extra_gen.inc). Its 31 mesh operators are not taken: this program
//! makes textures. Two names the fitter's operators already have are changed: its Noise is WhiteNoise here, its
//! Scatter is ScatterSample. extra/pr108/README.md is the record.
//!
//! These operators have a size of their own, as werkkzeug3's have: a maker's width and height are its first two
//! parameters, a filter answers at its input's size. They are drawn by src/bridge.cpp.
const std = @import("std");
const gen = @import("optable");
const data = @import("extra_gen.zig");

/// The first class id; the operators follow in the order of the pull request's operator file.
pub const base: u32 = 0x5400;
pub const count: usize = data.ops.len;

pub fn isExtra(class: u32) bool {
    return class >= base and class < base + count;
}

/// The parameter lines, in the table's shape.
pub const params: [data.words.len]gen.Param = blk: {
    @setEvalBranchQuota(400000);
    var out: [data.words.len]gen.Param = undefined;
    for (data.ops) |op| {
        for (data.words[op.first .. op.first + op.count], 0..) |w, k| {
            const def = [1]f64{w.def};
            const d = def;
            out[op.first + k] = .{
                .kind = switch (w.kind) {
                    'i' => .int,
                    'f' => .float,
                    'c' => .rgba,
                    else => .cycle,
                },
                .label = w.label,
                .offset = @intCast(k),
                .zones = 1,
                .def = &d,
                .min = w.min,
                .max = w.max,
                .step = w.step,
                .choices = w.choices,
            };
        }
    }
    break :blk out;
};

fn packingOf(comptime op: data.Op) []const u8 {
    comptime {
        var s: [op.count]u8 = undefined;
        for (data.words[op.first .. op.first + op.count], 0..) |w, k| s[k] = switch (w.kind) {
            'f' => 'f',
            'c' => 'c',
            else => 'i',
        };
        const out = s;
        return &out;
    }
}

/// The classes, in the table's shape; `first` is the place of `params` in the whole table.
pub fn classes(comptime first: u32) [count]gen.Class {
    comptime {
        @setEvalBranchQuota(400000);
        var out: [count]gen.Class = undefined;
        for (data.ops, 0..) |op, k| {
            var in: [op.max_inputs]u8 = undefined;
            for (&in) |*x| x.* = 1;
            const ins = in;
            out[k] = .{
                .name = op.name,
                .id = base + @as(u32, @intCast(k)),
                .output = 1,
                .min_inputs = op.min_inputs,
                .max_inputs = op.max_inputs,
                .conv = @as(u32, op.count) | (@as(u32, op.max_inputs) << 8),
                // werkkzeug3's own columns for textures: 0x81 makes a picture, 0x82 changes one, 0x83 joins several
                .column = if (op.max_inputs == 0) 0x81 else if (op.max_inputs == 1) 0x82 else 0x83,
                .shortcut = 0,
                .packing = packingOf(op),
                .first_param = first + op.first,
                .param_count = op.count,
                .inputs = &ins,
                .links = &.{},
            };
        }
        return out;
    }
}

/// The pull request's own name of an operator (two are renamed here).
pub fn theirName(class: u32) []const u8 {
    return if (isExtra(class)) data.ops[class - base].theirs else "";
}
