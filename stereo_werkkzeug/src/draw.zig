//! swz-draw: one drawing in a process of its own, for a front end's live preview.
//!
//!   swz-draw [--mb N] [--seconds S] [--canvas N] [--bits 8|16] [--text-hands-on]
//!
//! Reads one graph from standard input (the packed form, or typed text), or one stereo job (swz_stereo_job: the
//! answer's picture is then the two eyes side by side, the left eye first), and writes one answer to standard
//! output. --canvas is the side operators without a size of their own are drawn at (512). The front end starts it for each picture it wants and may end it at any moment: a newer picture is
//! wanted, or the time is up while an operator still runs. A crash of the operator code ends this process and
//! harms nobody.
//!
//!   drawn     "SWZP", width, height, operators, Text operators that handed their input on (four 32-bit numbers),
//!             the seconds it took (64-bit float), the most bytes the pictures held (64-bit), then width * height
//!             * 4 bytes, RGBA. Exit status 0.
//!   two eyes  "SWZS", then as "SWZP", with four more numbers before the bytes: the eye's width, the columns cut
//!             from each side of each eye (32-bit), the parallax in pixels of the deepest and of the highest point
//!             (32-bit floats). The picture is 2 * eye width wide, the left eye first. Exit status 0.
//!   16 bits   with --bits 16 the marks are "SWP6" and "SWS6" and every sample is two bytes, the low byte first
//!             (width * height * 8 bytes).
//!   notes     after a picture's bytes, when the drawing has something to say beside it (the fonts that drew its
//!             texts, a font that stood in for a name): "SWZN", a length (32-bit), that many bytes, one sentence
//!             a line in English; then "SWZR", a length, that many bytes: the same notes without a language, one
//!             record a line (the sentence's number in the catalogue, then its values, each after a tab);
//!             per line.
//!   refused   "SWZR", the sentence's number, how many values, each value (length, bytes), the inner sentence's
//!             number (0 for none), how many values, each value, then the sentence in English (length, bytes).
//!             Exit status 1. All numbers are 32-bit, least significant byte first.
//!
//! Through the core's C interface only. Licence: BSD 2-clause, see LICENSE.txt. The operators are Farbrausch's.
const std = @import("std");
const c = @cImport({
    @cInclude("stereo_werkkzeug.h");
});

extern "c" fn read(fd: c_int, buf: [*]u8, n: usize) isize;
extern "c" fn write(fd: c_int, buf: [*]const u8, n: usize) isize;

const gpa = std.heap.c_allocator;

fn writeAll(b: []const u8) void {
    var done: usize = 0;
    while (done < b.len) {
        const r = write(1, b.ptr + done, b.len - done);
        if (r <= 0) return;
        done += @intCast(r);
    }
}

fn u32le(v: u32) [4]u8 {
    var b: [4]u8 = undefined;
    std.mem.writeInt(u32, &b, v, .little);
    return b;
}

fn piece(text: []const u8) void {
    writeAll(&u32le(@intCast(text.len)));
    writeAll(text);
}

/// The core's last refusal, whole.
fn refusedByCore() u8 {
    writeAll("SWZR");
    writeAll(&u32le(c.swz_message_number()));
    const n = c.swz_message_values();
    writeAll(&u32le(n));
    var i: u32 = 0;
    while (i < n) : (i += 1) piece(std.mem.sliceTo(c.swz_message_value(i), 0));
    writeAll(&u32le(c.swz_message_inner_number()));
    const m = c.swz_message_inner_values();
    writeAll(&u32le(m));
    i = 0;
    while (i < m) : (i += 1) piece(std.mem.sliceTo(c.swz_message_inner_value(i), 0));
    piece(std.mem.sliceTo(c.swz_message(), 0));
    return 1;
}

pub fn main(init: std.process.Init.Minimal) u8 {
    const argv = init.args.vector;
    var limits: c.swz_limits_t = .{ .memory_mb = 256, .seconds = 30, .text_rule = 0, .apart = 0 };
    var i: usize = 1;
    while (i < argv.len) : (i += 1) {
        const arg = std.mem.sliceTo(argv[i], 0);
        if (std.mem.eql(u8, arg, "--text-hands-on")) {
            limits.text_rule = 1;
        } else if (std.mem.eql(u8, arg, "--mb") and i + 1 < argv.len) {
            i += 1;
            limits.memory_mb = std.fmt.parseInt(u32, std.mem.sliceTo(argv[i], 0), 10) catch 0;
        } else if (std.mem.eql(u8, arg, "--seconds") and i + 1 < argv.len) {
            i += 1;
            limits.seconds = std.fmt.parseFloat(f64, std.mem.sliceTo(argv[i], 0)) catch 0;
        } else if (std.mem.eql(u8, arg, "--bits") and i + 1 < argv.len) {
            i += 1;
            // a number the core refuses comes back as the core's sentence
            limits.bits = std.fmt.parseInt(u32, std.mem.sliceTo(argv[i], 0), 10) catch 1;
        } else if (std.mem.eql(u8, arg, "--canvas") and i + 1 < argv.len) {
            i += 1;
            // a number the core refuses comes back as the core's sentence
            limits.canvas = std.fmt.parseInt(u32, std.mem.sliceTo(argv[i], 0), 10) catch 1;
        } else {
            const usage = "swz-draw: usage: swz-draw [--mb N] [--seconds S] [--canvas N] [--bits 8|16] [--text-hands-on] < GRAPH > ANSWER\n";
            _ = write(2, usage, usage.len);
            return 2;
        }
    }
    var graph: std.ArrayList(u8) = .empty;
    var chunk: [65536]u8 = undefined;
    while (true) {
        const r = read(0, &chunk, chunk.len);
        if (r <= 0) break;
        graph.appendSlice(gpa, chunk[0..@intCast(r)]) catch {
            _ = write(2, "swz-draw: out of memory for the graph\n", 38);
            return 2;
        };
    }
    var pic: c.swz_picture_t = undefined;
    var pair: c.swz_pair_t = undefined;
    const stereo = c.swz_is_stereo_job(graph.items.ptr, graph.items.len) != 0;
    if (stereo) {
        // a stereo job: the answer's picture is the pair, full side by side, the left eye first
        if (c.swz_draw_stereo_job(graph.items.ptr, graph.items.len, &limits, &pair) != 0) return refusedByCore();
        pic = pair.pair;
    } else
    // a limit the core refuses, an empty graph, a graph that does not read: each comes back as the core's sentence
    if (c.swz_draw_graph(graph.items.ptr, graph.items.len, &limits, &pic) != 0) return refusedByCore();
    const deep = pic.bits == 16;
    writeAll(if (deep) (if (stereo) "SWS6" else "SWP6") else if (stereo) "SWZS" else "SWZP");
    writeAll(&u32le(pic.width));
    writeAll(&u32le(pic.height));
    writeAll(&u32le(pic.ops));
    writeAll(&u32le(pic.text_handed_on));
    writeAll(std.mem.asBytes(&pic.seconds));
    writeAll(std.mem.asBytes(&pic.peak_bytes));
    if (stereo) {
        writeAll(&u32le(pair.eye_width));
        writeAll(&u32le(pair.cut));
        writeAll(std.mem.asBytes(&pair.behind_px));
        writeAll(std.mem.asBytes(&pair.front_px));
    }
    writeAll(pic.rgba[0 .. @as(usize, pic.width) * pic.height * (if (deep) @as(usize, 8) else 4)]);
    // what the drawing said beside its picture (the fonts that drew its texts): "SWZN", a length, the lines
    var nl: u32 = 0;
    const notes = c.swz_draw_notes(&nl);
    if (nl != 0) {
        writeAll("SWZN");
        writeAll(&u32le(nl));
        writeAll(notes[0..nl]);
        // and once more without a language: "SWZR", a length, one record a line (number, tab, values)
        var rl: u32 = 0;
        const recs = c.swz_draw_note_records(&rl);
        writeAll("SWZR");
        writeAll(&u32le(rl));
        writeAll(recs[0..rl]);
    }
    return 0;
}
