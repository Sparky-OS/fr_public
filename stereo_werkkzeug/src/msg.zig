//! The one place a refusal is said: every function that cannot do what it is for returns error.Refused
//! and leaves a plain sentence here. Nothing in the core prints, and nothing fails without a sentence.
const std = @import("std");

pub const Refused = error{Refused};

threadlocal var buf: [1024]u8 = undefined;
threadlocal var len: usize = 0;

pub fn set(comptime fmt: []const u8, args: anytype) void {
    const s = std.fmt.bufPrint(&buf, fmt, args) catch blk: {
        const cut = "(the message was cut) ";
        @memcpy(buf[0..cut.len], cut);
        break :blk buf[0..buf.len];
    };
    len = s.len;
}

pub fn refuse(comptime fmt: []const u8, args: anytype) Refused {
    set(fmt, args);
    return error.Refused;
}

pub fn oom(comptime what: []const u8) Refused {
    return refuse("out of memory for " ++ what, .{});
}

pub fn text() []const u8 {
    return buf[0..len];
}

pub fn clear() void {
    len = 0;
}
