//! Format drawing note records with the editor's catalogue in a stand-alone server.
const std = @import("std");
const catalogue = @import("note_translations");
const Allocator = std.mem.Allocator;

pub fn language(code: []const u8) ?usize {
    for (catalogue.languages, 0..) |name, index| {
        if (std.mem.eql(u8, name, code)) return index;
    }
    return null;
}

fn byNumber(number: u32) ?catalogue.Row {
    var low: usize = 0;
    var high: usize = catalogue.rows.len;
    while (low < high) {
        const mid = low + (high - low) / 2;
        const row = catalogue.rows[mid];
        if (number == row.number) return row;
        if (number < row.number) high = mid else low = mid + 1;
    }
    return null;
}

fn appendSentence(a: Allocator, out: *std.ArrayList(u8), text: []const u8, values: []const []const u8) !void {
    var start: usize = 0;
    var i: usize = 0;
    while (i + 1 < text.len) : (i += 1) {
        if (text[i] != '%' or text[i + 1] < '1' or text[i + 1] > '9') continue;
        var end = i + 2;
        while (end < text.len and std.ascii.isDigit(text[end])) : (end += 1) {}
        const place = try std.fmt.parseInt(usize, text[i + 1 .. end], 10);
        if (place > values.len) return error.WrongNumberOfValues;
        try out.appendSlice(a, text[start..i]);
        try out.appendSlice(a, values[place - 1]);
        start = end;
        i = end - 1;
    }
    try out.appendSlice(a, text[start..]);
}

fn valueShown(a: Allocator, lang: usize, value: []const u8) ![]const u8 {
    for (catalogue.values) |word| {
        if (std.mem.eql(u8, value, word.raw)) return word.text[lang];
    }
    const suffix = " (machine)";
    if (!std.mem.endsWith(u8, value, suffix)) return value;
    var shown: std.ArrayList(u8) = .empty;
    try appendSentence(a, &shown, catalogue.machine_font[lang], &.{value[0 .. value.len - suffix.len]});
    return shown.items;
}

pub fn format(a: Allocator, lang: usize, records: []const u8) ?[]const u8 {
    var out: std.ArrayList(u8) = .empty;
    var lines = std.mem.tokenizeScalar(u8, records, '\n');
    while (lines.next()) |line| {
        var fields = std.mem.splitScalar(u8, line, '\t');
        const number = std.fmt.parseInt(u32, fields.next() orelse return null, 10) catch return null;
        const row = byNumber(number) orelse return null;
        var values: [8][]const u8 = undefined;
        var count: usize = 0;
        while (fields.next()) |field| {
            if (count == values.len) return null;
            values[count] = valueShown(a, lang, field) catch return null;
            count += 1;
        }
        if (out.items.len != 0) out.append(a, '\n') catch return null;
        appendSentence(a, &out, row.text[lang], values[0..count]) catch return null;
    }
    return if (out.items.len == 0) null else out.items;
}
