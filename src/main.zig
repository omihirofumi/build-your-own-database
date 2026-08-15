// Build Your Own Database — entry point.
//
// Reference: https://build-your-own.org/database/00a_overview

const std = @import("std");
const kv = @import("kv.zig");

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    const stdout = std.io.getStdOut().writer();

    try stdout.print("Build Your Own Database\n", .{});
    try stdout.print("=======================\n\n", .{});

    // Demonstrate the KV interface with an in-memory store.
    var store = kv.MemKV.init(allocator);
    defer store.deinit();

    const db = store.kv();

    try db.set("name", "byodb");
    try db.set("lang", "zig");
    try db.set("chapter", "overview");

    try stdout.print("KV store demo:\n", .{});

    var it = db.seek("");
    defer it.deinit();
    while (it.next()) |entry| {
        try stdout.print("  {s} = {s}\n", .{ entry.key, entry.val });
    }
}

test {
    // Pull in all tests from kv.zig.
    _ = @import("kv.zig");
}
