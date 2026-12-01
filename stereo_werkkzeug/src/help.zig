//! How each program is used: one table for wz, swz-mcp and the editor. `wz --help`, `wz help [COMMAND]`,
//! `wz COMMAND --help`, a wrong call and `swz-mcp --help` say it from here in the person's language, and
//! `wz help --manual PROGRAM` writes each program's manual page from the same table (in English).
//!
//! Every sentence wz and swz-mcp say here is a template of the core's catalogue (msg.zig), so `wz messages` lists
//! it, the editor's translators translate it with the rest (editor/po), and the build compiles the ten languages in
//! (editor/tools/gen-note-translations.py, which stops when a language lacks one). The command words, the option
//! names and the placeholders in capitals (FILE.k, NAME, OUT ...) are the programs' notation, the same in every
//! language; each description says what its placeholders are.
//!
//! The commands of wz are an enumeration, and the table holds one entry for each: a command added without an entry
//! does not compile, and tests/help-check.sh fails when wz dispatches a word, or reads an option, that the table
//! does not name.
//!
//! Licence: BSD 2-clause, see LICENSE.txt.
const std = @import("std");
const msg = @import("msg.zig");
const catalogue = @import("note_translations");

const A = std.mem.Allocator;

extern "c" fn getenv(name: [*:0]const u8) ?[*:0]const u8;

/// A sentence of the catalogue: its template as written, and its number there.
pub const Text = struct {
    template: [*:0]const u8,
    number: u32,
};

fn t(comptime s: []const u8) Text {
    @setEvalBranchQuota(1_000_000);
    return .{ .template = msg.keepTemplate(s), .number = msg.number(s) };
}

pub const Option = struct {
    /// The option as typed: its name and what follows it ("--mb N").
    form: []const u8,
    what: Text,
};

pub const Entry = struct {
    /// What follows the program's name ("info FILE.k").
    synopsis: []const u8,
    what: Text,
    options: []const Option = &.{},
    /// Takes the options of the commands that draw.
    draws: bool = false,
};

// ---- wz --------------------------------------------------------------------------------------------------------

pub const Command = enum { info, roundtrip, text, pack, textures, graph, draw, drawall, drawgraph, stereo, stereograph, material, place, pnscheck, convert, script, portable, manifest, verify, fontindex, fonts, font, glyphs, seed, classes, messages, partners, edits, help };

const eye_width = Option{ .form = "--eye-width N", .what = t("The width, in pixels, of the eye the picture is shown in: a relief's depth is drawn for it.") };
const png_eyes = Option{ .form = "--png", .what = t("OUT is a stereo PNG with the sTER mark. Without it OUT holds the eye's width and the height as two 32-bit numbers, then the RGBA bytes.") };
const drawings = Option{ .form = "--drawings", .what = t("Only the fonts whose glyphs are drawings.") };
const control = Option{ .form = "--control", .what = t("A control: one wrong change is made first, so that the check must fail.") };

pub const commands = std.enums.EnumArray(Command, Entry).init(.{
    .info = .{ .synopsis = "info FILE.k", .what = t("Says what the werkkzeug3 project FILE.k holds, and how it differs from what werkkzeug3 writes today.") },
    .roundtrip = .{ .synopsis = "roundtrip FILE.k...", .what = t("Reads each project and writes it again, also through its text form, and says IDENTICAL or DIFFERENT for each.") },
    .text = .{ .synopsis = "text FILE.k [--labels]", .what = t("Prints the whole project FILE.k as text on standard output."), .options = &.{
        .{ .form = "--labels", .what = t("Writes each parameter's name beside its value.") },
    } },
    .pack = .{ .synopsis = "pack FILE.txt OUT.k", .what = t("Turns a project's text, as wz text prints it, back into the project file OUT.k.") },
    .textures = .{ .synopsis = "textures FILE.k [--all]", .what = t("Lists the named textures of the project FILE.k: their operators, name and page."), .options = &.{
        .{ .form = "--all", .what = t("Also lists the operators that are not drawn, and why.") },
    } },
    .graph = .{ .synopsis = "graph FILE.k NAME [OUT.stg]", .what = t("Prints the operators of the texture NAME as typed text; with OUT.stg it also writes them there as a packed graph. In a stereo project it prints the picture with its relief and the stereo lines.") },
    .draw = .{ .synopsis = "draw FILE.k NAME OUT [OPTIONS]", .what = t("Draws the texture NAME of the project FILE.k into the picture file OUT."), .draws = true },
    .drawall = .{ .synopsis = "drawall FILE.k DIR [OPTIONS]", .what = t("Draws every named texture of the project FILE.k into the folder DIR, and lists them in DIR/index.tsv."), .draws = true },
    .drawgraph = .{ .synopsis = "drawgraph GRAPH OUT [OPTIONS]", .what = t("Draws a texture given as typed text or as a packed graph (GRAPH) into the picture file OUT."), .draws = true },
    .stereo = .{ .synopsis = "stereo FILE.k OUT [OPTIONS]", .what = t("Draws the two eyes of a stereo project into OUT, side by side, the left eye first."), .draws = true, .options = &.{
        eye_width,
        png_eyes,
    } },
    .stereograph = .{ .synopsis = "stereograph GRAPH OUT [OPTIONS]", .what = t("Draws the two eyes of a graph that carries the stereo texture lines (lit, height, depth, edge) into OUT, side by side, the left eye first."), .draws = true, .options = &.{
        eye_width,
        png_eyes,
    } },
    .material = .{ .synopsis = "material GRAPH OUT [OPTIONS]", .what = t("Draws the texture GRAPH on a lit sphere, plane or cube with its relief, with two cameras, one for each eye, into OUT, side by side, the left eye first."), .draws = true, .options = &.{
        .{ .form = "--shape sphere|plane|cube", .what = t("The object the texture is shown on; a sphere unless named.") },
        .{ .form = "--size N", .what = t("Each eye's picture is N by N pixels (512), or WIDTHxHEIGHT.") },
        .{ .form = "--yaw T", .what = t("Turns the object about its upright axis by T turns (0.08).") },
        .{ .form = "--pitch T", .what = t("Turns the object about the axis across by T turns (0.06).") },
        .{ .form = "--relief R", .what = t("How deep the relief goes, in parts of the object's radius (0.06).") },
        .{ .form = "--repeats N", .what = t("How often the texture repeats across a face, 1 to 16 (1).") },
        .{ .form = "--relief-from alpha|brightness", .what = t("Where the relief is read when the graph has no height line: the picture's alpha, or its brightness.") },
        .{ .form = "--quality 1|2", .what = t("1 draws faster; 2 draws finer edges.") },
        .{ .form = "--flat", .what = t("One camera in the middle: one picture, the same for both eyes.") },
        .{ .form = "--png", .what = t("OUT is a stereo PNG with the sTER mark.") },
    } },
    .place = .{ .synopsis = "place FILE.k|new OUT.k NAME=SCRIPT... [OPTIONS]", .what = t("Lays procedures that the fitter found on pages of their own, one step each, each page named like its procedure, and writes the project OUT.k. With new instead of FILE.k it starts from an empty project."), .options = &.{
        .{ .form = "--pair LEFT,RIGHT", .what = t("Names two of the procedures as the left and the right eye's.") },
        .{ .form = "--photograph FILE", .what = t("The stereo photograph the procedures were fitted from.") },
        .{ .form = "--relief NAME", .what = t("Makes the project a picture and its relief: the procedure NAME and the relief its fit laid beside it (NAME.relief).") },
        .{ .form = "--depth SUNK,POP", .what = t("The relief's levels in pixels for an eye 1920 wide (10,0).") },
        .{ .form = "--edge cut|wrap", .what = t("What the relief does at the picture's edges (wrap).") },
    } },
    .pnscheck = .{ .synopsis = "pnscheck FILE.pns", .what = t("Reads the chunks of a stereo PNG back: their checksums, the sTER mark in its place, and each eye's size.") },
    .convert = .{ .synopsis = "convert GRAPH OUT", .what = t("Turns typed text into a packed graph, or a packed graph into typed text.") },
    .script = .{ .synopsis = "script GRAPH OUT.script", .what = t("Writes typed text or a packed graph as the fitter's script, in hexadecimal words.") },
    .portable = .{ .synopsis = "portable FILE.k", .what = t("Takes every named texture of the project through both portable forms and back, and says whether each comes back the same.") },
    .manifest = .{ .synopsis = "manifest FILE.k [OPTIONS]", .what = t("Prints the checksum of every named texture of the project as this build draws it, on standard output."), .draws = true },
    .verify = .{ .synopsis = "verify FILE.k MANIFEST [OPTIONS]", .what = t("Draws every texture the manifest MANIFEST names and compares each picture's SHA-256 with it."), .draws = true, .options = &.{control} },
    .fontindex = .{ .synopsis = "fontindex [NAME=FOLDER...]", .what = t("Prints the font index: one line for every face of every font file under the folders. Without a folder it reads this machine's font folders.") },
    .fonts = .{ .synopsis = "fonts [--drawings]", .what = t("Lists the fonts of the font index in use: their key, their licence class as the font states it, and how much of the font is drawings."), .options = &.{drawings} },
    .font = .{ .synopsis = "font KEY", .what = t("Says what a project keeps about the font KEY: its PostScript name, its file's SHA-256, its licence class and whose work it is.") },
    .glyphs = .{ .synopsis = "glyphs KEY [OPTIONS]", .what = t("Lists the characters the font KEY maps, with the names the font gives their glyphs."), .options = &.{
        .{ .form = "--drawings", .what = t("Only the characters whose glyphs are drawings.") },
        .{ .form = "--from N", .what = t("Starts at the character with the number N.") },
        .{ .form = "--count N", .what = t("Lists at most N characters.") },
    } },
    .seed = .{ .synopsis = "seed KEY CHARACTER [OPTIONS]", .what = t("Makes a glyph of the font KEY into a seed: the typed graph of a Text operator that draws it centred, white on black, and what it costs in bytes. CHARACTER is U+2744, a number, or the character itself."), .options = &.{
        .{ .form = "--fill F", .what = t("The ink's share of the picture's side (0.75).") },
        .{ .form = "--form N", .what = t("0: the richest form the font holds; 1: its outline (1).") },
        .{ .form = "--side N", .what = t("The picture's side in pixels (512).") },
    } },
    .classes = .{ .synopsis = "classes", .what = t("Lists the operator table: every operator class, what it makes, its inputs and its parameters.") },
    .messages = .{ .synopsis = "messages", .what = t("Prints every sentence this program can say: its number, a tab, and its template with a numbered place for each value. Translations are made from this list.") },
    .partners = .{ .synopsis = "partners [CHOICE] [--settings FILE]", .what = t("Says or sets how AI partners work on the person's projects. Without CHOICE it says the kept choice and the three ways offered. CHOICE is apply-and-show, suggest-only, ask-each-time or forget. Only the person runs this; no partner tool does."), .options = &.{
        .{ .form = "--settings FILE", .what = t("The settings file to read and write, instead of the person's own.") },
    } },
    .edits = .{ .synopsis = "edits FILE.k SEED COUNT [--control]", .what = t("Makes COUNT random steps by a person and a partner on the project, from the number SEED: each written, undone and redone, and the project checked after each."), .options = &.{control} },
    .help = .{ .synopsis = "help [COMMAND]", .what = t("Says how wz is used, or how the command COMMAND is used. wz COMMAND --help says the same.") },
});

/// The options every command that draws takes.
pub const drawing_options = [_]Option{
    .{ .form = "--mb N", .what = t("The memory a drawing may take, in megabytes (256).") },
    .{ .form = "--seconds S", .what = t("The time a drawing may take, in seconds (30).") },
    .{ .form = "--apart", .what = t("Draws in a process of its own.") },
    .{ .form = "--canvas N", .what = t("The side, in pixels, at which operators without a size of their own are drawn (512).") },
    .{ .form = "--bits N", .what = t("8 or 16 bits a channel in the picture written (8).") },
    .{ .form = "--text-hands-on", .what = t("A Text operator hands its input on undrawn; the output says so.") },
    .{ .form = "--png", .what = t("OUT is a PNG. Without it OUT holds the width and the height as two 32-bit numbers, then the RGB bytes.") },
    .{ .form = "--fonts FILE", .what = t("The font index a Text operator draws with; SWZ_FONTINDEX in the environment says the same.") },
};

const wz_about = t("Stereo Werkkzeug's core on the command line: it reads, writes, draws and checks werkkzeug3 projects (.k files) and their textures. A refusal is a sentence on standard error with exit status 1; a call a command does not take shows that command's usage, with exit status 2.");

// ---- swz-mcp ---------------------------------------------------------------------------------------------------

pub const mcp_forms = [_]Entry{
    .{ .synopsis = "--project FILE.k [OPTIONS]", .what = t("The server holds the project FILE.k itself, with no window.") },
    .{ .synopsis = "--attach SOCKET [--calls-per-10s N]", .what = t("The person's editor holds the project: each tool call goes to the editor through its socket SOCKET, and the editor shows the change in its window.") },
};

pub const mcp_options = [_]Option{
    .{ .form = "--settings FILE", .what = t("The settings file that keeps how partners work; the person's own unless named.") },
    .{ .form = "--person-socket PATH", .what = t("The socket where the person's editor takes or drops a suggestion, undoes and saves.") },
    .{ .form = "--memory-mb N", .what = t("The memory a drawing may take, in megabytes, 1 to 65536 (256).") },
    .{ .form = "--seconds S", .what = t("The time a drawing may take, in seconds, at most a day (30).") },
    .{ .form = "--ask-seconds S", .what = t("How long a partner's call waits for the person's answer when they are asked each time, in seconds (120).") },
    .{ .form = "--calls-per-10s N", .what = t("How many tool calls a partner may make in ten seconds, 1 to 512 (120).") },
    .{ .form = "--help", .what = t("Says how swz-mcp is used.") },
};

const mcp_about = t("The partners' server: an AI partner reaches one werkkzeug3 project through the Model Context Protocol, one message a line on standard input and output. It reads and draws the project and changes it only by journalled steps signed with the partner's name, under the way of working the person chose.");

// ---- the editor (its own --help is Qt's and KDE's; this is for its manual page) ----------------------------------

const editor_about = "Stereo Werkkzeug, the editor: procedural textures built by people and AI partners together, on the operators of Farbrausch's werkkzeug. It opens the werkkzeug3 project FILE.k, or an empty project when none is named. Its preview shows the texture itself or on a lit sphere, plane or cube; on a 3D screen the preview is one picture of two eyes, side by side, that the desktop shows in 3D.";
const editor_options = [_][2][]const u8{
    .{ "-h, --help", "Shows the options." },
    .{ "--help-all", "Shows the options, Qt's own included." },
    .{ "-v, --version", "Shows the version." },
    .{ "--author", "Shows the authors." },
    .{ "--license", "Shows the licence." },
    .{ "--desktopfile NAME", "The base file name of the program's desktop entry." },
};

// ---- the headings and the sentences of a wrong call -------------------------------------------------------------

const usage_word = t("Usage:");
const commands_word = t("Commands:");
const options_word = t("Options:");
const drawing_word = t("Options of the commands that draw:");
const more_one = t("wz help COMMAND says more about one command.");
const more_this = t("{s} says more.");
const not_taken = t("{s} does not take these arguments.");
const not_command = t("{s} is not a command of wz.");
const not_option = t("{s} is not an option of {s}.");

// ---- the person's language ---------------------------------------------------------------------------------------

/// The catalogue language for the person's environment, as gettext chooses it: no translation in the C locale;
/// otherwise LANGUAGE's list, then LC_ALL, LC_MESSAGES and LANG; a language with a country (pt_BR, zh_CN, zh_TW)
/// by both, the others by the language alone (Spanish is one catalogue for every country). English (0) when none
/// of them is one of the ten.
pub fn language() usize {
    const locale = firstSet(&.{ "LC_ALL", "LC_MESSAGES", "LANG" }) orelse return 0;
    if (std.mem.eql(u8, locale, "C") or std.mem.eql(u8, locale, "POSIX") or std.mem.startsWith(u8, locale, "C.")) return 0;
    if (getenv("LANGUAGE")) |l| {
        var it = std.mem.splitScalar(u8, std.mem.span(l), ':');
        while (it.next()) |one| {
            if (pick(one)) |i| return i;
        }
    }
    return pick(locale) orelse 0;
}

fn firstSet(names: []const [*:0]const u8) ?[]const u8 {
    for (names) |n| {
        if (getenv(n)) |v| {
            const s = std.mem.span(v);
            if (s.len != 0) return s;
        }
    }
    return null;
}

fn pick(code: []const u8) ?usize {
    var end = code.len;
    for (code, 0..) |ch, i| {
        if (ch == '.' or ch == '@') {
            end = i;
            break;
        }
    }
    const full = code[0..end];
    if (full.len == 0) return null;
    for (catalogue.languages, 0..) |name, i| {
        if (std.mem.eql(u8, name, full)) return i;
    }
    const bare = full[0 .. std.mem.indexOfScalar(u8, full, '_') orelse full.len];
    for (catalogue.languages, 0..) |name, i| {
        if (std.mem.indexOfScalar(u8, name, '_') == null and std.mem.eql(u8, name, bare)) return i;
    }
    return null;
}

/// The sentence in language `lang`, its places (%1, %2 ...) filled with `values`.
pub fn say(a: A, lang: usize, text: Text, values: []const []const u8) ![]const u8 {
    var buf: [2048]u8 = undefined;
    const shown: []const u8 = blk: {
        var low: usize = 0;
        var high: usize = catalogue.rows.len;
        while (low < high) {
            const mid = low + (high - low) / 2;
            const row = catalogue.rows[mid];
            if (row.number == text.number) break :blk row.text[lang];
            if (text.number < row.number) high = mid else low = mid + 1;
        }
        // a template the catalogue does not hold yet (a build before po/core-catalogue.tsv was brought up to date):
        // its English, in the catalogue's form
        break :blk msg.portable(std.mem.span(text.template), &buf);
    };
    var out: std.ArrayList(u8) = .empty;
    var i: usize = 0;
    var start: usize = 0;
    while (i + 1 < shown.len) : (i += 1) {
        if (shown[i] != '%' or shown[i + 1] < '1' or shown[i + 1] > '9') continue;
        const place = shown[i + 1] - '1';
        try out.appendSlice(a, shown[start..i]);
        try out.appendSlice(a, if (place < values.len) values[place] else "");
        start = i + 2;
        i += 1;
    }
    try out.appendSlice(a, shown[start..]);
    return out.toOwnedSlice(a);
}

// ---- writing it out ----------------------------------------------------------------------------------------------

const width = 79;

fn wide(cp: u21) bool {
    return (cp >= 0x1100 and cp <= 0x115F) or (cp >= 0x2E80 and cp <= 0xA4CF) or (cp >= 0xAC00 and cp <= 0xD7A3) or
        (cp >= 0xF900 and cp <= 0xFAFF) or (cp >= 0xFE30 and cp <= 0xFE4F) or (cp >= 0xFF00 and cp <= 0xFF60) or (cp >= 0xFFE0 and cp <= 0xFFE6);
}

/// Ideographs and kana: a line may break between two of them. Hangul is wide but breaks only at spaces.
fn breaksBetween(cp: u21) bool {
    return (cp >= 0x2E80 and cp <= 0x9FFF and !(cp >= 0x3000 and cp <= 0x303F)) or (cp >= 0xF900 and cp <= 0xFAFF);
}

/// Punctuation that never starts a line (Japanese and Chinese).
fn closes(cp: u21) bool {
    return switch (cp) {
        0x3001, 0x3002, 0xFF0C, 0xFF0E, 0xFF09, 0x300D, 0x300F, 0xFF1A, 0xFF1B, 0xFF01, 0xFF1F, 0x30FC, 0x3011 => true,
        else => false,
    };
}

/// Appends `text` filled to the width, each line indented by `indent` spaces. A line breaks at a space, or between
/// two ideographs or kana (Japanese and Chinese are written without spaces; Korean breaks at its spaces); closing
/// punctuation stays with what it closes. A wide character counts as two columns.
fn fill(a: A, out: *std.ArrayList(u8), text: []const u8, indent: usize) !void {
    var f = Filler{ .a = a, .out = out, .indent = indent, .col = indent };
    try out.appendNTimes(a, ' ', indent);
    var start: usize = 0;
    var spaced = false;
    var i: usize = 0;
    while (i < text.len) {
        if (text[i] == ' ') {
            if (i > start) try f.put(text[start..i], spaced);
            while (i < text.len and text[i] == ' ') i += 1;
            start = i;
            spaced = true;
            continue;
        }
        const n = std.unicode.utf8ByteSequenceLength(text[i]) catch 1;
        const cp: u21 = if (i + n <= text.len) (std.unicode.utf8Decode(text[i .. i + n]) catch '?') else '?';
        if (!breaksBetween(cp)) {
            i += n;
            continue;
        }
        if (i > start) {
            try f.put(text[start..i], spaced);
            spaced = false;
        }
        var j = i + n;
        while (j < text.len) {
            const m = std.unicode.utf8ByteSequenceLength(text[j]) catch 1;
            const next: u21 = if (j + m <= text.len) (std.unicode.utf8Decode(text[j .. j + m]) catch '?') else '?';
            if (!closes(next)) break;
            j += m;
        }
        try f.put(text[i..j], spaced);
        spaced = false;
        i = j;
        start = j;
    }
    if (start < text.len) try f.put(text[start..], spaced);
    try out.append(a, '\n');
}

const Filler = struct {
    a: A,
    out: *std.ArrayList(u8),
    indent: usize,
    col: usize,

    fn put(f: *Filler, piece: []const u8, spaced: bool) !void {
        const w = columns(piece);
        if (f.col == f.indent) {
            // the line's first piece
        } else if (f.col + @intFromBool(spaced) + w > width) {
            try f.out.append(f.a, '\n');
            try f.out.appendNTimes(f.a, ' ', f.indent);
            f.col = f.indent;
        } else if (spaced) {
            try f.out.append(f.a, ' ');
            f.col += 1;
        }
        try f.out.appendSlice(f.a, piece);
        f.col += w;
    }
};

fn columns(s: []const u8) usize {
    var n: usize = 0;
    var it = (std.unicode.Utf8View.init(s) catch return s.len).iterator();
    while (it.nextCodepoint()) |cp| n += if (wide(cp)) 2 else 1;
    return n;
}

/// "Usage:" and what follows it on the same line: a space between them, unless the heading ends in a wide
/// character (Chinese "用法：" takes none).
fn headed(a: A, lang: usize, word: Text, rest: []const u8) ![]const u8 {
    const h = try say(a, lang, word, &.{});
    var last: u21 = ' ';
    var it = (std.unicode.Utf8View.init(h) catch return std.fmt.allocPrint(a, "{s} {s}", .{ h, rest })).iterator();
    while (it.nextCodepoint()) |cp| last = cp;
    return std.fmt.allocPrint(a, "{s}{s}{s}", .{ h, if (wide(last)) "" else " ", rest });
}

fn entryText(a: A, out: *std.ArrayList(u8), lang: usize, prog: []const u8, e: Entry, with_options: bool) !void {
    try out.print(a, "  {s} {s}\n", .{ prog, e.synopsis });
    try fill(a, out, try say(a, lang, e.what, &.{}), 6);
    if (!with_options) return;
    for (e.options) |o| {
        try out.print(a, "      {s}\n", .{o.form});
        try fill(a, out, try say(a, lang, o.what, &.{}), 10);
    }
}

fn optionList(a: A, out: *std.ArrayList(u8), lang: usize, list: []const Option) !void {
    for (list) |o| {
        try out.print(a, "  {s}\n", .{o.form});
        try fill(a, out, try say(a, lang, o.what, &.{}), 6);
    }
}

/// `wz --help` and `wz help`: every command with what it does and takes, then the options of the commands that draw.
pub fn wzOverview(a: A) ![]u8 {
    const lang = language();
    var out: std.ArrayList(u8) = .empty;
    try out.print(a, "{s}\n\n", .{try headed(a, lang, usage_word, "wz COMMAND [ARGUMENTS] [OPTIONS]")});
    try fill(a, &out, try say(a, lang, wz_about, &.{}), 0);
    try out.print(a, "\n{s}\n", .{try say(a, lang, commands_word, &.{})});
    for (std.enums.values(Command)) |c| try entryText(a, &out, lang, "wz", commands.get(c), true);
    try out.print(a, "\n{s}\n", .{try say(a, lang, drawing_word, &.{})});
    try optionList(a, &out, lang, &drawing_options);
    try out.append(a, '\n');
    try fill(a, &out, try say(a, lang, more_one, &.{}), 0);
    return out.toOwnedSlice(a);
}

/// `wz help COMMAND` and `wz COMMAND --help`.
pub fn wzCommand(a: A, c: Command) ![]u8 {
    const lang = language();
    const e = commands.get(c);
    var out: std.ArrayList(u8) = .empty;
    try out.print(a, "{s}\n\n", .{try headed(a, lang, usage_word, try std.fmt.allocPrint(a, "wz {s}", .{e.synopsis}))});
    try fill(a, &out, try say(a, lang, e.what, &.{}), 0);
    if (e.options.len != 0 or e.draws) {
        try out.print(a, "\n{s}\n", .{try say(a, lang, options_word, &.{})});
        try optionList(a, &out, lang, e.options);
        if (e.draws) {
            // an option the command names itself (--png) is said once, as the command says it
            for (drawing_options) |o| {
                var own = false;
                for (e.options) |mine| own = own or std.mem.eql(u8, mine.form, o.form);
                if (!own) try optionList(a, &out, lang, &.{o});
            }
        }
    }
    return out.toOwnedSlice(a);
}

/// A call the command does not take: which command, its usage, and where more is said (standard error).
pub fn wzWrongCall(a: A, c: Command) ![]u8 {
    const lang = language();
    const e = commands.get(c);
    var name_buf: [64]u8 = undefined;
    const name = std.fmt.bufPrint(&name_buf, "wz {s}", .{@tagName(c)}) catch "wz";
    var more_buf: [64]u8 = undefined;
    const more = std.fmt.bufPrint(&more_buf, "wz help {s}", .{@tagName(c)}) catch "wz help";
    var out: std.ArrayList(u8) = .empty;
    try out.print(a, "wz: {s}\n", .{try say(a, lang, not_taken, &.{name})});
    try out.print(a, "{s}\n", .{try headed(a, lang, usage_word, try std.fmt.allocPrint(a, "wz {s}", .{e.synopsis}))});
    try out.print(a, "{s}\n", .{try say(a, lang, more_this, &.{more})});
    return out.toOwnedSlice(a);
}

/// A word that is not a command: said, then every command's usage line (standard error).
pub fn wzNotCommand(a: A, word: []const u8) ![]u8 {
    const lang = language();
    var out: std.ArrayList(u8) = .empty;
    if (word.len != 0) try out.print(a, "wz: {s}\n", .{try say(a, lang, not_command, &.{word})});
    try out.print(a, "{s}\n", .{try say(a, lang, usage_word, &.{})});
    for (std.enums.values(Command)) |c| try out.print(a, "  wz {s}\n", .{commands.get(c).synopsis});
    try fill(a, &out, try say(a, lang, more_one, &.{}), 0);
    return out.toOwnedSlice(a);
}

/// An option a program does not have.
pub fn notOption(a: A, option: []const u8, program: []const u8) ![]u8 {
    return try std.fmt.allocPrint(a, "{s}: {s}\n", .{ program, try say(a, language(), not_option, &.{ option, program }) });
}

/// `swz-mcp --help`, and the usage a wrong call shows.
pub fn mcpOverview(a: A, full: bool) ![]u8 {
    const lang = language();
    var out: std.ArrayList(u8) = .empty;
    try out.print(a, "{s}\n", .{try say(a, lang, usage_word, &.{})});
    for (mcp_forms) |f| try entryText(a, &out, lang, "swz-mcp", f, false);
    if (!full) return out.toOwnedSlice(a);
    try out.append(a, '\n');
    try fill(a, &out, try say(a, lang, mcp_about, &.{}), 0);
    try out.print(a, "\n{s}\n", .{try say(a, lang, options_word, &.{})});
    try optionList(a, &out, lang, &mcp_options);
    return out.toOwnedSlice(a);
}

// ---- the manual pages (English) ----------------------------------------------------------------------------------

pub const Program = enum { wz, @"swz-mcp", stereowerkkzeug };

fn roff(a: A, out: *std.ArrayList(u8), s: []const u8) !void {
    for (s, 0..) |ch, i| {
        if (i == 0 and (ch == '.' or ch == '\'')) try out.appendSlice(a, "\\&");
        switch (ch) {
            '\\' => try out.appendSlice(a, "\\e"),
            '-' => try out.appendSlice(a, "\\-"),
            else => try out.append(a, ch),
        }
    }
}

fn roffLine(a: A, out: *std.ArrayList(u8), s: []const u8) !void {
    try roff(a, out, s);
    try out.append(a, '\n');
}

/// One option or command as a tagged paragraph: the form in bold, the placeholders in italics.
fn tagged(a: A, out: *std.ArrayList(u8), form: []const u8, what: []const u8) !void {
    try out.appendSlice(a, ".TP\n");
    var it = std.mem.splitScalar(u8, form, ' ');
    var first = true;
    while (it.next()) |word| {
        if (!first) try out.append(a, ' ');
        const placeholder = word.len != 0 and std.ascii.isUpper(word[0]) and !std.mem.startsWith(u8, word, "--");
        try out.appendSlice(a, if (placeholder) "\\fI" else "\\fB");
        try roff(a, out, word);
        try out.appendSlice(a, "\\fR");
        first = false;
    }
    try out.append(a, '\n');
    try roffLine(a, out, what);
}

fn english(a: A, text: Text) ![]const u8 {
    return say(a, 0, text, &.{});
}

/// The manual page of `program` in the man(7) macros, in English, from the same table as the help.
pub fn manual(a: A, program: Program) ![]u8 {
    var out: std.ArrayList(u8) = .empty;
    const name = @tagName(program);
    var upper: [32]u8 = undefined;
    const up = std.ascii.upperString(&upper, name);
    try out.print(a, ".TH {s} 1 \"\" \"Stereo Werkkzeug\" \"User Commands\"\n.SH NAME\n", .{up});
    switch (program) {
        .wz => {
            try roffLine(a, &out, "wz - Stereo Werkkzeug's core on the command line");
            try out.appendSlice(a, ".SH SYNOPSIS\n.B wz\n.I COMMAND\n[\\fIARGUMENTS\\fR] [\\fIOPTIONS\\fR]\n.SH DESCRIPTION\n");
            try roffLine(a, &out, try english(a, wz_about));
            try out.appendSlice(a, ".SH COMMANDS\n");
            for (std.enums.values(Command)) |c| {
                const e = commands.get(c);
                var syn: std.ArrayList(u8) = .empty;
                try syn.print(a, "wz {s}", .{e.synopsis});
                try tagged(a, &out, syn.items, try english(a, e.what));
                for (e.options) |o| {
                    try out.appendSlice(a, ".RS\n");
                    try tagged(a, &out, o.form, try english(a, o.what));
                    try out.appendSlice(a, ".RE\n");
                }
            }
            try out.appendSlice(a, ".SH OPTIONS OF THE COMMANDS THAT DRAW\n");
            for (drawing_options) |o| try tagged(a, &out, o.form, try english(a, o.what));
            try out.appendSlice(a, ".SH EXIT STATUS\n");
            try roffLine(a, &out, "0 when the command did what it is for; 1 when it refused, with a sentence on standard error that says why; 2 when the call is not one the command takes, with the command's usage.");
            try out.appendSlice(a, ".SH LANGUAGE\n");
            try roffLine(a, &out, "This page is in English. wz says its help, and a wrong call's usage, in the person's language when it is one of the ten the edition ships (English, Polish, Brazilian Portuguese, French, German, Spanish, Japanese, Korean, Simplified and Traditional Chinese), chosen as gettext chooses: LANGUAGE, then LC_ALL, LC_MESSAGES and LANG.");
            try out.appendSlice(a, ".SH SEE ALSO\n.BR stereowerkkzeug (1),\n.BR swz-mcp (1)\n");
        },
        .@"swz-mcp" => {
            try roffLine(a, &out, "swz-mcp - the partners' server of Stereo Werkkzeug");
            try out.appendSlice(a, ".SH SYNOPSIS\n");
            for (mcp_forms) |f| {
                try out.appendSlice(a, ".B swz-mcp\n");
                try roffLine(a, &out, f.synopsis);
                try out.appendSlice(a, ".br\n");
            }
            try out.appendSlice(a, ".SH DESCRIPTION\n");
            try roffLine(a, &out, try english(a, mcp_about));
            for (mcp_forms) |f| {
                var syn: std.ArrayList(u8) = .empty;
                try syn.print(a, "swz-mcp {s}", .{f.synopsis});
                try tagged(a, &out, syn.items, try english(a, f.what));
            }
            try out.appendSlice(a, ".SH OPTIONS\n");
            for (mcp_options) |o| try tagged(a, &out, o.form, try english(a, o.what));
            try out.appendSlice(a, ".SH LANGUAGE\n");
            try roffLine(a, &out, "This page is in English. swz-mcp says its help in the person's language when it is one of the ten the edition ships, chosen as gettext chooses: LANGUAGE, then LC_ALL, LC_MESSAGES and LANG.");
            try out.appendSlice(a, ".SH SEE ALSO\n.BR stereowerkkzeug (1),\n.BR wz (1)\n");
        },
        .stereowerkkzeug => {
            try roffLine(a, &out, "stereowerkkzeug - procedural textures with AI partners, on Farbrausch's werkkzeug");
            try out.appendSlice(a, ".SH SYNOPSIS\n.B stereowerkkzeug\n[\\fIOPTIONS\\fR] [\\fIFILE.k\\fR]\n.SH DESCRIPTION\n");
            try roffLine(a, &out, editor_about);
            try out.appendSlice(a, ".SH OPTIONS\n");
            for (editor_options) |o| try tagged(a, &out, o[0], o[1]);
            try roffLine(a, &out, "Qt's own options (for example -platform) are taken as in every Qt program.");
            try out.appendSlice(a, ".SH LANGUAGE\n");
            try roffLine(a, &out, "This page is in English. The program's window and its --help are in the person's language when it is one of the ten the edition ships.");
            try out.appendSlice(a, ".SH CREDITS\n");
            try roffLine(a, &out, "The texture operators and the werkkzeug3 project format are Farbrausch's: Dierk Ohlerich, Fabian Giesen, Thomas Mahlke, Christoph Muetze, Tammo Hinrichs, Bastian Zuehlke. Stereo Werkkzeug is the work of Sparky Stereo OS on Farbrausch's werkkzeug; it is not a Farbrausch release. Licence: BSD 2-clause, as Farbrausch's tree.");
            try out.appendSlice(a, ".SH SEE ALSO\n.BR wz (1),\n.BR swz-mcp (1)\n");
        },
    }
    return out.toOwnedSlice(a);
}
