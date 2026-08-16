const std = @import("std");
const Io = std.Io;
const Allocator = std.mem.Allocator;

const build_your_own_database = @import("build_your_own_database");

pub fn main(init: std.process.Init) !void {
    std.debug.print("hello world\n", .{});
    try saveData2(init.io, "hello.txt", "hell");
}

pub fn saveData(io: Io, path: []const u8, data: []const u8) !void {
    const cwd = std.Io.Dir.cwd();
    const file = try cwd.createFile(io, path, .{ .truncate = true });
    defer file.close(io);
    try file.writeStreamingAll(io, data);
    try file.sync(io);
}

pub fn saveData2(io: Io, path: []const u8, data: []const u8) !void {
    const cwd = std.Io.Dir.cwd();
    var buf: [256]u8 = undefined;
    const random_source: std.Random.IoSource = .{ .io = io };
    const random = random_source.interface();
    const tmp_file_name = try std.fmt.bufPrint(&buf, "{s}.tmp.{d}", .{ path, random.int(u64) });
    const tmp = try cwd.createFile(io, tmp_file_name, .{ .truncate = true });

    defer tmp.close(io);

    errdefer cwd.deleteFile(io, tmp_file_name) catch {};

    try tmp.writeStreamingAll(io, data);
    try tmp.sync(io);

    try cwd.rename(tmp_file_name, cwd, path, io);

    // open a dir as a file
    const dir = try cwd.openFile(io, ".", .{});
    defer dir.close(io);

    try dir.sync(io);
}
