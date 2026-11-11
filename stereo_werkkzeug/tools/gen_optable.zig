//! gen_optable: read Farbrausch's own operator tables and write them as one Zig file.
//!
//!   gen_optable FR_PUBLIC_DIR OUT.zig
//!
//! Two sources, both read as they are in fr_public:
//!   werkkzeug3/werkops.cpp                         WerkClasses[] (every operator class of werkkzeug3: name, id, what it
//!                                                  makes, inputs, convention, column, shortcut, packing) and the
//!                                                  Edit_* function of each class (its parameters: label, word, kind,
//!                                                  default, range, choices)
//!   altona_wz4/wz4/wz4frlib/wz3_bitmap_ops.ops     Werkkzeug4's declaration of the same texture operators
//! The editor's parameter panel, the partner's operator list and the text form are all made from this one
//! table, so they cannot drift apart. A name the generator cannot resolve stops it with a sentence.
const std = @import("std");

const alloc = std.heap.c_allocator;

extern "c" fn fopen(path: [*:0]const u8, mode: [*:0]const u8) ?*anyopaque;
extern "c" fn fclose(f: *anyopaque) c_int;
extern "c" fn fread(p: [*]u8, size: usize, n: usize, f: *anyopaque) usize;
extern "c" fn fwrite(p: [*]const u8, size: usize, n: usize, f: *anyopaque) usize;
extern "c" fn fseek(f: *anyopaque, off: c_long, whence: c_int) c_int;
extern "c" fn ftell(f: *anyopaque) c_long;
extern "c" fn fputs(s: [*:0]const u8, f: *anyopaque) c_int;
extern "c" var stderr: *anyopaque;
extern "c" fn exit(code: c_int) noreturn;

fn die(comptime fmt: []const u8, args: anytype) noreturn {
    var b: [1200]u8 = undefined;
    const s = std.fmt.bufPrintZ(&b, "gen_optable: " ++ fmt ++ "\n", args) catch "gen_optable: (message too long)\n";
    _ = fputs(s.ptr, stderr);
    exit(1);
}

fn readFile(dir: []const u8, rel: []const u8) []u8 {
    var pb: [1024]u8 = undefined;
    const p = std.fmt.bufPrintZ(&pb, "{s}/{s}", .{ dir, rel }) catch die("path too long", .{});
    const f = fopen(p.ptr, "rb") orelse die("cannot read {s}", .{p});
    defer _ = fclose(f);
    _ = fseek(f, 0, 2);
    const n: usize = @intCast(ftell(f));
    _ = fseek(f, 0, 0);
    const buf = alloc.alloc(u8, n) catch die("out of memory", .{});
    if (fread(buf.ptr, 1, n, f) != n) die("cannot read {s}", .{p});
    return buf;
}

/// Line ends become "\n" (the tree has files with CR LF and with CR alone) and comments become spaces.
/// Strings and character constants are kept as they are. The bytes are Latin-1 and stay bytes.
fn clean(src: []const u8) []u8 {
    var out = alloc.alloc(u8, src.len) catch die("out of memory", .{});
    var n: usize = 0;
    var i: usize = 0;
    while (i < src.len) {
        const c = src[i];
        if (c == '\r') {
            out[n] = '\n';
            n += 1;
            i += if (i + 1 < src.len and src[i + 1] == '\n') 2 else 1;
        } else if (c == '/' and i + 1 < src.len and src[i + 1] == '/') {
            while (i < src.len and src[i] != '\n' and src[i] != '\r') i += 1;
        } else if (c == '/' and i + 1 < src.len and src[i + 1] == '*') {
            i += 2;
            while (i + 1 < src.len and !(src[i] == '*' and src[i + 1] == '/')) : (i += 1) {
                if (src[i] == '\n') {
                    out[n] = '\n';
                    n += 1;
                }
            }
            i += 2;
            out[n] = ' ';
            n += 1;
        } else if (c == '"' or c == '\'') {
            const q = c;
            out[n] = c;
            n += 1;
            i += 1;
            while (i < src.len and src[i] != q) {
                if (src[i] == '\\' and i + 1 < src.len) {
                    out[n] = src[i];
                    n += 1;
                    i += 1;
                }
                out[n] = src[i];
                n += 1;
                i += 1;
            }
            if (i < src.len) {
                out[n] = q;
                n += 1;
                i += 1;
            }
        } else {
            out[n] = c;
            n += 1;
            i += 1;
        }
    }
    return out[0..n];
}

fn isIdent(c: u8) bool {
    return std.ascii.isAlphanumeric(c) or c == '_';
}

// ---- #define table ------------------------------------------------------------------------------------------
var defines: std.StringHashMapUnmanaged([]const u8) = .empty;

fn collectDefines(text: []const u8) void {
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| {
        const l = std.mem.trim(u8, raw, " \t");
        if (!std.mem.startsWith(u8, l, "#define")) continue;
        var rest = std.mem.trim(u8, l[7..], " \t");
        var e: usize = 0;
        while (e < rest.len and isIdent(rest[e])) e += 1;
        if (e == 0) continue;
        const name = rest[0..e];
        if (e < rest.len and rest[e] == '(') continue; // a macro with arguments
        rest = std.mem.trim(u8, rest[e..], " \t");
        if (rest.len == 0) continue;
        if (!defines.contains(name)) defines.put(alloc, name, rest) catch die("out of memory", .{});
    }
}

// ---- a small evaluator for the whole-number expressions the tables use ---------------------------------------
const Eval = struct {
    s: []const u8,
    p: usize = 0,
    depth: u32 = 0,
    failed: ?[]const u8 = null,

    fn ws(e: *Eval) void {
        while (e.p < e.s.len and (e.s[e.p] == ' ' or e.s[e.p] == '\t' or e.s[e.p] == '\n')) e.p += 1;
    }
    fn peek(e: *Eval) u8 {
        e.ws();
        return if (e.p < e.s.len) e.s[e.p] else 0;
    }
    fn expr(e: *Eval) i64 {
        var v = e.andx();
        while (e.peek() == '|') {
            e.p += 1;
            v |= e.andx();
        }
        return v;
    }
    fn andx(e: *Eval) i64 {
        var v = e.shift();
        while (e.peek() == '&') {
            e.p += 1;
            v &= e.shift();
        }
        return v;
    }
    fn shift(e: *Eval) i64 {
        var v = e.sum();
        while (true) {
            e.ws();
            if (e.p + 1 < e.s.len and e.s[e.p] == '<' and e.s[e.p + 1] == '<') {
                e.p += 2;
                v = v << @intCast(e.sum() & 63);
            } else if (e.p + 1 < e.s.len and e.s[e.p] == '>' and e.s[e.p + 1] == '>') {
                e.p += 2;
                v = v >> @intCast(e.sum() & 63);
            } else break;
        }
        return v;
    }
    fn sum(e: *Eval) i64 {
        var v = e.prod();
        while (true) {
            const c = e.peek();
            if (c == '+') {
                e.p += 1;
                v += e.prod();
            } else if (c == '-') {
                e.p += 1;
                v -= e.prod();
            } else break;
        }
        return v;
    }
    fn prod(e: *Eval) i64 {
        var v = e.unary();
        while (e.peek() == '*') {
            e.p += 1;
            v *= e.unary();
        }
        return v;
    }
    fn unary(e: *Eval) i64 {
        const c = e.peek();
        if (c == '-') {
            e.p += 1;
            return -e.unary();
        }
        if (c == '~') {
            e.p += 1;
            return ~e.unary();
        }
        return e.primary();
    }
    fn primary(e: *Eval) i64 {
        const c = e.peek();
        if (c == '(') {
            e.p += 1;
            const v = e.expr();
            if (e.peek() == ')') e.p += 1 else e.failed = "a missing )";
            return v;
        }
        if (c == '\'') {
            var v: i64 = 0;
            e.p += 1;
            if (e.p < e.s.len and e.s[e.p] == '\\' and e.p + 1 < e.s.len) {
                e.p += 1;
                v = switch (e.s[e.p]) {
                    'n' => 10,
                    't' => 9,
                    '0' => 0,
                    else => e.s[e.p],
                };
            } else if (e.p < e.s.len) v = e.s[e.p];
            e.p += 1;
            if (e.p < e.s.len and e.s[e.p] == '\'') e.p += 1 else e.failed = "a character constant";
            return v;
        }
        if (std.ascii.isDigit(c)) {
            const from = e.p;
            while (e.p < e.s.len and isIdent(e.s[e.p])) e.p += 1;
            var t = e.s[from..e.p];
            while (t.len > 1 and (t[t.len - 1] == 'u' or t[t.len - 1] == 'U' or t[t.len - 1] == 'l' or t[t.len - 1] == 'L')) t = t[0 .. t.len - 1];
            if (t.len > 2 and t[0] == '0' and (t[1] == 'x' or t[1] == 'X'))
                return std.fmt.parseInt(i64, t[2..], 16) catch blk: {
                    e.failed = t;
                    break :blk 0;
                };
            return std.fmt.parseInt(i64, t, 10) catch blk: {
                e.failed = t;
                break :blk 0;
            };
        }
        if (isIdent(c)) {
            const from = e.p;
            while (e.p < e.s.len and isIdent(e.s[e.p])) e.p += 1;
            const name = e.s[from..e.p];
            if (defines.get(name)) |body| {
                if (e.depth > 16) {
                    e.failed = name;
                    return 0;
                }
                var sub: Eval = .{ .s = body, .depth = e.depth + 1 };
                const v = sub.expr();
                sub.ws();
                if (sub.failed) |f| e.failed = f else if (sub.p != sub.s.len) e.failed = name;
                return v;
            }
            e.failed = name;
            return 0;
        }
        e.failed = "an empty expression";
        return 0;
    }
};

fn evalInt(text: []const u8) ?i64 {
    var e: Eval = .{ .s = text };
    const v = e.expr();
    e.ws();
    if (e.failed != null or e.p != e.s.len) return null;
    return v;
}

fn mustInt(text: []const u8, comptime what: []const u8, row: []const u8) i64 {
    return evalInt(text) orelse die("cannot work out " ++ what ++ " \"{s}\" of {s}", .{ text, row });
}

fn evalFloat(text_in: []const u8) ?f64 {
    var t = std.mem.trim(u8, text_in, " \t\n");
    var neg = false;
    if (t.len != 0 and t[0] == '-') {
        neg = true;
        t = std.mem.trim(u8, t[1..], " \t");
    }
    var num = t;
    if (num.len > 1 and (num[num.len - 1] == 'f' or num[num.len - 1] == 'F') and !(num.len > 2 and num[0] == '0' and (num[1] == 'x' or num[1] == 'X'))) num = num[0 .. num.len - 1];
    if (std.fmt.parseFloat(f64, num)) |v| {
        if (std.math.isFinite(v) and num.len != 0 and (std.ascii.isDigit(num[0]) or num[0] == '.')) return if (neg) -v else v;
    } else |_| {}
    if (evalInt(t)) |v| {
        const f: f64 = @floatFromInt(v);
        return if (neg) -f else f;
    }
    return null;
}

// ---- splitting C text ----------------------------------------------------------------------------------------
/// The index of the bracket that closes the one at `open`.
fn matchClose(s: []const u8, open: usize) usize {
    const o = s[open];
    const c: u8 = if (o == '(') ')' else if (o == '{') '}' else ']';
    var depth: usize = 0;
    var i = open;
    while (i < s.len) : (i += 1) {
        const ch = s[i];
        if (ch == '"' or ch == '\'') {
            i += 1;
            while (i < s.len and s[i] != ch) : (i += 1) {
                if (s[i] == '\\') i += 1;
            }
        } else if (ch == o) {
            depth += 1;
        } else if (ch == c) {
            depth -= 1;
            if (depth == 0) return i;
        }
    }
    die("a bracket is never closed", .{});
}

/// Split at the commas that are outside brackets and strings.
fn splitArgs(s: []const u8, out: *std.ArrayList([]const u8)) void {
    out.clearRetainingCapacity();
    var depth: usize = 0;
    var from: usize = 0;
    var i: usize = 0;
    while (i < s.len) : (i += 1) {
        const ch = s[i];
        if (ch == '"' or ch == '\'') {
            i += 1;
            while (i < s.len and s[i] != ch) : (i += 1) {
                if (s[i] == '\\') i += 1;
            }
        } else if (ch == '(' or ch == '{' or ch == '[') {
            depth += 1;
        } else if (ch == ')' or ch == '}' or ch == ']') {
            depth -= 1;
        } else if (ch == ',' and depth == 0) {
            out.append(alloc, std.mem.trim(u8, s[from..i], " \t\n")) catch die("out of memory", .{});
            from = i + 1;
        }
    }
    const last = std.mem.trim(u8, s[from..], " \t\n");
    if (last.len != 0) out.append(alloc, last) catch die("out of memory", .{});
}

/// The text of a C string constant (adjacent constants are joined); null when the argument is not one.
fn cString(arg: []const u8) ?[]const u8 {
    var out: std.ArrayList(u8) = .empty;
    var i: usize = 0;
    var any = false;
    while (i < arg.len) {
        while (i < arg.len and (arg[i] == ' ' or arg[i] == '\t' or arg[i] == '\n')) i += 1;
        if (i >= arg.len) break;
        if (arg[i] == 'L' and i + 1 < arg.len and arg[i + 1] == '"') i += 1;
        if (arg[i] != '"') return null;
        any = true;
        i += 1;
        while (i < arg.len and arg[i] != '"') : (i += 1) {
            var c = arg[i];
            if (c == '\\' and i + 1 < arg.len) {
                i += 1;
                c = switch (arg[i]) {
                    'n' => '\n',
                    't' => '\t',
                    else => arg[i],
                };
            }
            out.append(alloc, c) catch die("out of memory", .{});
        }
        i += 1;
    }
    if (!any) return null;
    return out.items;
}

// ---- output --------------------------------------------------------------------------------------------------
var gen: std.ArrayList(u8) = .empty;

fn put(comptime fmt: []const u8, args: anytype) void {
    var b: [8192]u8 = undefined;
    const s = std.fmt.bufPrint(&b, fmt, args) catch die("a line is too long to write", .{});
    gen.appendSlice(alloc, s) catch die("out of memory", .{});
}

/// A Zig string constant; the tree's Latin-1 bytes above 0x7f become UTF-8.
fn putStr(s: []const u8) void {
    gen.append(alloc, '"') catch die("out of memory", .{});
    for (s) |c| {
        switch (c) {
            '"' => put("\\\"", .{}),
            '\\' => put("\\\\", .{}),
            '\n' => put("\\n", .{}),
            '\t' => put("\\t", .{}),
            else => if (c < 0x20 or c == 0x7f) put("\\x{x:0>2}", .{c}) else if (c < 0x80) {
                gen.append(alloc, c) catch die("out of memory", .{});
            } else {
                var u: [4]u8 = undefined;
                const n = std.unicode.utf8Encode(c, &u) catch die("a byte that is no letter", .{});
                gen.appendSlice(alloc, u[0..n]) catch die("out of memory", .{});
            },
        }
    }
    gen.append(alloc, '"') catch die("out of memory", .{});
}

fn putF(v: ?f64) void {
    if (v) |x| put("{d}", .{x}) else put("nan", .{});
}

// ---- werkkzeug3: the Edit_* functions -------------------------------------------------------------------------
const kinds = [_]struct { call: []const u8, kind: []const u8 }{
    .{ .call = "EditInt", .kind = "int" },       .{ .call = "EditFloat", .kind = "float" },       .{ .call = "EditAngles", .kind = "angles" },
    .{ .call = "EditPos2D", .kind = "pos2d" },   .{ .call = "EditRGBA", .kind = "rgba" },         .{ .call = "EditCycle", .kind = "cycle" },
    .{ .call = "EditBool", .kind = "boolean" },  .{ .call = "EditMask", .kind = "mask" },         .{ .call = "EditFlags", .kind = "flags" },
    .{ .call = "EditLink", .kind = "link" },     .{ .call = "EditLinkI", .kind = "link" },        .{ .call = "EditString", .kind = "string" },
    .{ .call = "EditFileName", .kind = "file" }, .{ .call = "EditText", .kind = "text" },         .{ .call = "EditSpline", .kind = "spline" },
    .{ .call = "EditGroup", .kind = "group" },   .{ .call = "EditSpacer", .kind = "group" },      .{ .call = "EditBlobSpline", .kind = "blob" },
    .{ .call = "EditBlobPipe", .kind = "blob" }, .{ .call = "AddBox", .kind = "button" },         .{ .call = "AddSpecial", .kind = "button" },
};

var edit_start: std.StringHashMapUnmanaged(usize) = .empty; // Edit_X -> first parameter
var edit_count: std.StringHashMapUnmanaged(usize) = .empty;
var param_total: usize = 0;
var default_total: usize = 0;

fn emitEditFunctions(w3: []const u8) void {
    var args: std.ArrayList([]const u8) = .empty;
    put("pub const params = [_]Param{{\n", .{});
    var at: usize = 0;
    while (std.mem.indexOfPos(u8, w3, at, "\nvoid Edit_")) |i| {
        const name_from = i + 6;
        var e = name_from;
        while (e < w3.len and isIdent(w3[e])) e += 1;
        const fname = w3[name_from..e];
        const open = std.mem.indexOfScalarPos(u8, w3, e, '{') orelse die("{s} has no body", .{fname});
        const semi = std.mem.indexOfScalarPos(u8, w3, e, ';') orelse w3.len;
        if (semi < open) { // a declaration
            at = e;
            continue;
        }
        const close = matchClose(w3, open);
        const body = w3[open + 1 .. close];
        at = close;
        const first = param_total;
        var p: usize = 0;
        while (std.mem.indexOfPos(u8, body, p, "ParaWin->")) |j| {
            var k = j + 9;
            while (k < body.len and isIdent(body[k])) k += 1;
            const call = body[j + 9 .. k];
            while (k < body.len and (body[k] == ' ' or body[k] == '\t')) k += 1;
            p = k;
            if (k >= body.len or body[k] != '(') continue;
            const cl = matchClose(body, k);
            splitArgs(body[k + 1 .. cl], &args);
            p = cl;
            const a = args.items;
            if (std.mem.eql(u8, call, "DefaultF2") or std.mem.eql(u8, call, "DefaultF3")) {
                // DefaultF2(offset, control, x, y): the words offset.. take these values in a new operator
                if (a.len < 4) die("{s}: {s} with {d} arguments", .{ fname, call, a.len });
                put("    .{{ .kind = .defaults, .label = \"\", .offset = {d}, .zones = {d}, .def = &.{{", .{ mustInt(a[0], "the word", fname), a.len - 2 });
                for (a[2..], 0..) |x, n| {
                    if (n != 0) put(", ", .{});
                    putF(evalFloat(x));
                }
                put("}}, .def_text = ", .{});
                putStr(body[k + 1 .. cl]);
                put(" }},\n", .{});
                param_total += 1;
                default_total += 1;
                continue;
            }
            var kind: ?[]const u8 = null;
            for (kinds) |kd| if (std.mem.eql(u8, kd.call, call)) {
                kind = kd.kind;
            };
            const kn = kind orelse continue; // EditOp, EditSetGray, Space, Label: nothing a parameter is made of
            var label: []const u8 = "";
            if (a.len > 0) label = cString(a[0]) orelse "";
            var offset: i64 = -1;
            var zones: i64 = 1;
            var def: [4]?f64 = .{ null, null, null, null };
            var def_n: usize = 0;
            var def_text: []const u8 = "";
            var lo: ?f64 = null;
            var hi: ?f64 = null;
            var step: ?f64 = null;
            var choices: []const u8 = "";
            const is = struct {
                fn f(x: []const u8, y: []const u8) bool {
                    return std.mem.eql(u8, x, y);
                }
            }.f;
            if (is(kn, "int") or is(kn, "float") or is(kn, "angles") or is(kn, "pos2d")) {
                if (a.len < 6) die("{s}: {s} with {d} arguments", .{ fname, call, a.len });
                offset = mustInt(a[1], "the word", fname);
                zones = mustInt(a[2], "the zones", fname);
                def[0] = evalFloat(a[3]);
                def_n = 1;
                def_text = a[3];
                lo = evalFloat(a[4]);
                hi = evalFloat(a[5]);
                step = if (a.len > 6) evalFloat(a[6]) else if (is(kn, "int")) 0.25 else 0.01;
            } else if (is(kn, "rgba") or is(kn, "boolean")) {
                if (a.len < 3) die("{s}: {s} with {d} arguments", .{ fname, call, a.len });
                offset = mustInt(a[1], "the word", fname);
                def[0] = evalFloat(a[2]);
                def_n = 1;
                def_text = a[2];
            } else if (is(kn, "cycle") or is(kn, "flags")) {
                if (a.len < 4) die("{s}: {s} with {d} arguments", .{ fname, call, a.len });
                offset = mustInt(a[1], "the word", fname);
                def[0] = evalFloat(a[2]);
                def_n = 1;
                def_text = a[2];
                choices = cString(a[3]) orelse "";
            } else if (is(kn, "mask")) {
                if (a.len < 5) die("{s}: {s} with {d} arguments", .{ fname, call, a.len });
                offset = mustInt(a[1], "the word", fname);
                def[0] = evalFloat(a[2]);
                def_n = 1;
                def_text = a[2];
                zones = mustInt(a[3], "the zones", fname);
                choices = cString(a[4]) orelse "";
            } else if (is(kn, "link") or is(kn, "string") or is(kn, "file") or is(kn, "text") or is(kn, "spline")) {
                if (a.len < 2) die("{s}: {s} with {d} arguments", .{ fname, call, a.len });
                offset = mustInt(a[1], "the index", fname);
                if (is(kn, "file") and a.len > 2) choices = cString(a[2]) orelse "";
            } else if (is(kn, "button")) {
                label = if (a.len > 0) (cString(a[0]) orelse if (a.len > 3) (cString(a[3]) orelse "") else "") else "";
            }
            put("    .{{ .kind = .{s}, .label = ", .{kn});
            putStr(label);
            put(", .offset = {d}, .zones = {d}, .def = &.{{", .{ offset, zones });
            for (0..def_n) |n| putF(def[n]);
            put("}}", .{});
            if (def_text.len != 0) {
                put(", .def_text = ", .{});
                putStr(def_text);
            }
            if (lo != null or hi != null) {
                put(", .min = ", .{});
                putF(lo);
                put(", .max = ", .{});
                putF(hi);
                put(", .step = ", .{});
                putF(step);
            }
            if (choices.len != 0) {
                put(", .choices = ", .{});
                putStr(choices);
            }
            put(" }},\n", .{});
            param_total += 1;
        }
        edit_start.put(alloc, fname, first) catch die("out of memory", .{});
        edit_count.put(alloc, fname, param_total - first) catch die("out of memory", .{});
    }
    put("}};\n\n", .{});
}

// ---- werkkzeug3: WerkClasses[] ----------------------------------------------------------------------------------
var class_total: usize = 0;

fn emitClasses(w3: []const u8) void {
    const head = "WerkClass WerkClasses[]";
    const at = std.mem.indexOf(u8, w3, head) orelse die("werkops.cpp has no {s}", .{head});
    const open = std.mem.indexOfScalarPos(u8, w3, at, '{') orelse die("the table has no body", .{});
    const close = matchClose(w3, open);
    const body = w3[open + 1 .. close];
    var f: std.ArrayList([]const u8) = .empty;
    var sub: std.ArrayList([]const u8) = .empty;
    put("pub const classes = [_]Class{{\n", .{});
    var p: usize = 0;
    while (std.mem.indexOfScalarPos(u8, body, p, '{')) |i| {
        const j = matchClose(body, i);
        p = j + 1;
        splitArgs(body[i + 1 .. j], &f);
        const a = f.items;
        if (a.len == 0) continue;
        const name = cString(a[0]) orelse {
            if (evalInt(a[0]) == 0) continue; // the row of zeros that ends the table
            die("a row of the table starts with {s}", .{a[0]});
        };
        if (a.len < 8) die("the row {s} has {d} fields", .{ name, a.len });
        put("    .{{ .name = ", .{});
        putStr(name);
        put(", .id = 0x{x}, .output = {d}, .min_inputs = {d}, .max_inputs = {d}, .conv = 0x{x:0>8}, .column = 0x{x}, .shortcut = 0x{x}", .{
            @as(u32, @intCast(mustInt(a[1], "the id", name))),       mustInt(a[2], "the output", name),
            mustInt(a[3], "the least inputs", name),                 mustInt(a[4], "the most inputs", name),
            @as(u32, @intCast(mustInt(a[5], "the convention", name))), @as(u32, @intCast(mustInt(a[6], "the column", name))),
            @as(u32, @intCast(mustInt(a[7], "the shortcut", name))),
        });
        if (a.len > 8) {
            put(", .packing = ", .{});
            putStr(cString(a[8]) orelse die("the packing of {s} is {s}", .{ name, a[8] }));
        }
        if (a.len > 9) {
            put(", .edit = ", .{});
            putStr(a[9]);
            if (edit_start.get(a[9])) |s| {
                put(", .first_param = {d}, .param_count = {d}", .{ s, edit_count.get(a[9]).? });
            } else die("the row {s} names {s}, which werkops.cpp does not define", .{ name, a[9] });
        }
        if (a.len > 10) {
            put(", .init = ", .{});
            putStr(a[10]);
        }
        if (a.len > 11) {
            put(", .exec = ", .{});
            putStr(a[11]);
        }
        for ([_]usize{ 12, 13 }, [_][]const u8{ "inputs", "links" }) |n, field| {
            if (a.len <= n) continue;
            if (a[n].len < 2 or a[n][0] != '{') die("the {s} of {s} are {s}", .{ field, name, a[n] });
            splitArgs(a[n][1 .. a[n].len - 1], &sub);
            put(", .{s} = &.{{", .{field});
            for (sub.items, 0..) |x, k| {
                if (k != 0) put(", ", .{});
                put("{d}", .{mustInt(x, "a kind", name)});
            }
            put("}}", .{});
        }
        put(" }},\n", .{});
        class_total += 1;
    }
    put("}};\n\n", .{});
}

// ---- Werkkzeug4: the .ops file -----------------------------------------------------------------------------------
var wz4_total: usize = 0;

fn emitOps(ops: []const u8) void {
    put("pub const wz4_params = [_]Wz4Param{{\n", .{});
    const Rec = struct { name: []const u8, output: []const u8, inputs: []const u8, shortcut: []const u8, column: []const u8, flags: []const u8, first: usize, count: usize };
    var recs: std.ArrayList(Rec) = .empty;
    var total: usize = 0;
    var at: usize = 0;
    while (std.mem.indexOfPos(u8, ops, at, "\noperator ")) |i| {
        var p = i + 10;
        const line_end = std.mem.indexOfScalarPos(u8, ops, p, '\n') orelse ops.len;
        const paren = std.mem.indexOfScalarPos(u8, ops, p, '(') orelse die("an operator line without (", .{});
        if (paren > line_end) die("an operator line without (", .{});
        var it = std.mem.tokenizeAny(u8, ops[p..paren], " \t");
        const output = it.next() orelse die("an operator line without a type", .{});
        const name = it.next() orelse die("an operator line without a name", .{});
        const pclose = matchClose(ops, paren);
        const inputs = std.mem.trim(u8, ops[paren + 1 .. pclose], " \t\n");
        const open = std.mem.indexOfScalarPos(u8, ops, pclose, '{') orelse die("operator {s} has no body", .{name});
        const close = matchClose(ops, open);
        const body = ops[open + 1 .. close];
        at = close;
        p = 0;
        var rec: Rec = .{ .name = name, .output = output, .inputs = inputs, .shortcut = "", .column = "", .flags = "", .first = total, .count = 0 };
        // the statements of the body, at its top level
        while (p < body.len) {
            while (p < body.len and (body[p] == ' ' or body[p] == '\t' or body[p] == '\n')) p += 1;
            if (p >= body.len) break;
            var e = p;
            while (e < body.len and isIdent(body[e])) e += 1;
            const word = body[p..e];
            var q = e;
            while (q < body.len and (body[q] == ' ' or body[q] == '\t' or body[q] == '\n')) q += 1;
            if (std.mem.eql(u8, word, "parameter") and q < body.len and body[q] == '{') {
                const pc = matchClose(body, q);
                var s = q + 1;
                while (s < pc) {
                    while (s < pc and (body[s] == ' ' or body[s] == '\t' or body[s] == '\n')) s += 1;
                    if (s >= pc) break;
                    // one statement: up to the ; outside brackets and strings (a block in braces is one statement too)
                    var t = s;
                    var depth: usize = 0;
                    while (t < pc) : (t += 1) {
                        const ch = body[t];
                        if (ch == '"' or ch == '\'') {
                            t += 1;
                            while (t < pc and body[t] != ch) : (t += 1) {
                                if (body[t] == '\\') t += 1;
                            }
                        } else if (ch == '(' or ch == '{' or ch == '[') {
                            depth += 1;
                        } else if (ch == ')' or ch == ']') {
                            depth -= 1;
                        } else if (ch == '}') {
                            depth -= 1;
                            if (depth == 0) {
                                t += 1;
                                break;
                            }
                        } else if (ch == ';' and depth == 0) break;
                    }
                    const stmt = std.mem.trim(u8, body[s..@min(t, pc)], " \t\n");
                    s = t + 1;
                    if (stmt.len == 0) continue;
                    // "type Name (spec) = default"
                    var type_text: []const u8 = "";
                    var pname: []const u8 = "";
                    var spec: []const u8 = "";
                    var def: []const u8 = "";
                    const lp = std.mem.indexOfScalar(u8, stmt, '(');
                    const eq = std.mem.lastIndexOfScalar(u8, stmt, '=');
                    const head_end = lp orelse (eq orelse stmt.len);
                    var hw = std.mem.tokenizeAny(u8, stmt[0..head_end], " \t\n");
                    var last: []const u8 = "";
                    var before: usize = 0;
                    while (hw.next()) |x| {
                        before = @intFromPtr(x.ptr) - @intFromPtr(stmt.ptr);
                        last = x;
                    }
                    pname = last;
                    type_text = std.mem.trim(u8, stmt[0..before], " \t\n");
                    if (lp) |l| {
                        const rc = matchClose(stmt, l);
                        spec = cString(stmt[l + 1 .. rc]) orelse std.mem.trim(u8, stmt[l + 1 .. rc], " \t\n");
                        if (eq) |x| if (x > rc) {
                            def = std.mem.trim(u8, stmt[x + 1 ..], " \t\n");
                        };
                    } else if (eq) |x| def = std.mem.trim(u8, stmt[x + 1 ..], " \t\n");
                    put("    .{{ .type = ", .{});
                    putStr(type_text);
                    put(", .name = ", .{});
                    putStr(pname);
                    put(", .spec = ", .{});
                    putStr(spec);
                    put(", .default = ", .{});
                    putStr(def);
                    put(" }},\n", .{});
                    total += 1;
                    rec.count += 1;
                }
                p = pc + 1;
            } else if (q < body.len and body[q] == '{') {
                p = matchClose(body, q) + 1; // code, new, helper and the like
            } else {
                const semi = std.mem.indexOfScalarPos(u8, body, p, ';') orelse body.len;
                const stmt = body[p..semi];
                if (std.mem.indexOfScalar(u8, stmt, '=')) |x| {
                    const val = std.mem.trim(u8, stmt[x + 1 ..], " \t\n");
                    if (std.mem.eql(u8, word, "shortcut")) rec.shortcut = val;
                    if (std.mem.eql(u8, word, "column")) rec.column = val;
                    if (std.mem.eql(u8, word, "flags")) rec.flags = val;
                }
                p = semi + 1;
            }
        }
        recs.append(alloc, rec) catch die("out of memory", .{});
    }
    put("}};\n\npub const wz4_ops = [_]Wz4Op{{\n", .{});
    for (recs.items) |r| {
        put("    .{{ .name = ", .{});
        putStr(r.name);
        put(", .output = ", .{});
        putStr(r.output);
        put(", .inputs = ", .{});
        putStr(r.inputs);
        put(", .shortcut = ", .{});
        putStr(r.shortcut);
        put(", .column = ", .{});
        putStr(r.column);
        put(", .flags = ", .{});
        putStr(r.flags);
        put(", .first_param = {d}, .param_count = {d} }},\n", .{ r.first, r.count });
        wz4_total += 1;
    }
    put("}};\n", .{});
}

pub export fn main(argc: c_int, argv: [*]const [*:0]const u8) c_int {
    if (argc != 3) die("usage: gen_optable FR_PUBLIC_DIR OUT.zig", .{});
    const fr = std.mem.sliceTo(argv[1], 0);
    const w3 = clean(readFile(fr, "werkkzeug3/werkops.cpp"));
    for ([_][]const u8{ "werkkzeug3/werkops.cpp", "werkkzeug3/kdoc.hpp", "werkkzeug3/_start.hpp", "werkkzeug3/_types.hpp", "werkkzeug3/werkkzeug.hpp" }) |f|
        collectDefines(clean(readFile(fr, f)));
    // TEXTSIZEX and TEXTSIZEY read the editor's default texture size, which werkkzeug.cpp sets to 0x909 (512 by 512)
    const app = clean(readFile(fr, "werkkzeug3/werkkzeug.cpp"));
    if (std.mem.indexOf(u8, app, "DefaultTexSize = 0x909;") == null) die("werkkzeug.cpp no longer sets DefaultTexSize = 0x909", .{});
    defines.put(alloc, "TEXTSIZEX", "9") catch die("out of memory", .{});
    defines.put(alloc, "TEXTSIZEY", "9") catch die("out of memory", .{});
    const ops = clean(readFile(fr, "altona_wz4/wz4/wz4frlib/wz3_bitmap_ops.ops"));

    gen.appendSlice(alloc,
        \\//! Made by tools/gen_optable.zig from Farbrausch's fr_public; do not edit.
        \\//!   classes, params      werkkzeug3/werkops.cpp: WerkClasses[] and the Edit_* functions
        \\//!   wz4_ops, wz4_params  altona_wz4/wz4/wz4frlib/wz3_bitmap_ops.ops
        \\//! Both files are BSD 2-clause, Copyright (c) 2002-2012 Dierk Ohlerich, Fabian Giesen, Thomas Mahlke,
        \\//! Christoph Muetze, Tammo Hinrichs, Bastian Zuehlke (and 49Games GmbH for Altona).
        \\const nan = @import("std").math.nan(f64);
        \\
        \\pub const ParamKind = enum(u8) { int, float, angles, pos2d, rgba, cycle, boolean, mask, flags, link, string, file, text, spline, group, blob, button, defaults };
        \\
        \\/// One line of an operator's parameter panel. For the number kinds `offset` is the first parameter word and
        \\/// `zones` how many words it covers; for link, string, file, text and spline it is that list's index.
        \\/// `defaults` rows are werkkzeug3's DefaultF2 and DefaultF3: the values a new operator gets in those words.
        \\/// nan stands for a value the source gives as an expression (kept in def_text).
        \\pub const Param = struct {
        \\    kind: ParamKind,
        \\    label: []const u8,
        \\    offset: i32,
        \\    zones: i32,
        \\    def: []const f64,
        \\    def_text: []const u8 = "",
        \\    min: f64 = nan,
        \\    max: f64 = nan,
        \\    step: f64 = nan,
        \\    choices: []const u8 = "",
        \\};
        \\
        \\pub const Class = struct {
        \\    name: []const u8,
        \\    id: u32,
        \\    output: u8,
        \\    min_inputs: u16,
        \\    max_inputs: u16,
        \\    conv: u32,
        \\    column: u32,
        \\    shortcut: u32,
        \\    packing: []const u8 = "",
        \\    edit: []const u8 = "",
        \\    init: []const u8 = "",
        \\    exec: []const u8 = "",
        \\    first_param: u32 = 0,
        \\    param_count: u32 = 0,
        \\    inputs: []const u8 = &.{},
        \\    links: []const u8 = &.{},
        \\};
        \\
        \\pub const Wz4Param = struct { type: []const u8, name: []const u8, spec: []const u8, default: []const u8 };
        \\pub const Wz4Op = struct { name: []const u8, output: []const u8, inputs: []const u8, shortcut: []const u8, column: []const u8, flags: []const u8, first_param: u32, param_count: u32 };
        \\
        \\
    ) catch die("out of memory", .{});
    emitEditFunctions(w3);
    emitClasses(w3);
    emitOps(ops);
    put("\npub const counts = .{{ .classes = {d}, .params = {d}, .wz4_ops = {d} }};\n", .{ class_total, param_total, wz4_total });

    const f = fopen(argv[2], "wb") orelse die("cannot write {s}", .{std.mem.sliceTo(argv[2], 0)});
    if (fwrite(gen.items.ptr, 1, gen.items.len, f) != gen.items.len) die("cannot write {s}", .{std.mem.sliceTo(argv[2], 0)});
    if (fclose(f) != 0) die("cannot write {s}", .{std.mem.sliceTo(argv[2], 0)});
    var b: [200]u8 = undefined;
    const s = std.fmt.bufPrintZ(&b, "gen_optable: {d} classes, {d} parameter lines, {d} Werkkzeug4 operators\n", .{ class_total, param_total, wz4_total }) catch unreachable;
    _ = fputs(s.ptr, stderr);
    return 0;
}
