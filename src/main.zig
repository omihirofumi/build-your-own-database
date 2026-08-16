const std = @import("std");
const Io = std.Io;
const Allocator = std.mem.Allocator;

const build_your_own_database = @import("build_your_own_database");

pub fn main(init: std.process.Init) !void {
    std.debug.print("hello world\n", .{});
    try saveData(init.io, "hello.txt", "hello");
}

pub fn saveData(io: Io, path: []const u8, data: []const u8) !void {
    const cwd = std.Io.Dir.cwd();
    const file = try cwd.createFile(io, path, .{ .truncate = true });
    try file.writeStreamingAll(io, data);
    try file.sync(io);
}
