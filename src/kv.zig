// Key-Value store interface.
//
// The KV store is the foundational layer of the database. Higher-level
// interfaces (tables, SQL) are built on top of this interface.
//
// Reference: https://build-your-own.org/database/00a_overview

const std = @import("std");

/// Iterator for range queries. Allows scanning keys in sorted order starting
/// from a given position.
pub const Iterator = struct {
    ptr: *anyopaque,
    vtable: *const VTable,

    pub const VTable = struct {
        hasNext: *const fn (ptr: *anyopaque) bool,
        next: *const fn (ptr: *anyopaque) ?Entry,
        deinit: *const fn (ptr: *anyopaque) void,
    };

    pub fn hasNext(self: Iterator) bool {
        return self.vtable.hasNext(self.ptr);
    }

    pub fn next(self: Iterator) ?Entry {
        return self.vtable.next(self.ptr);
    }

    pub fn deinit(self: Iterator) void {
        self.vtable.deinit(self.ptr);
    }
};

/// A key-value pair returned by an iterator.
pub const Entry = struct {
    key: []const u8,
    val: []const u8,
};

/// The KV interface — the core storage engine API.
///
/// Keys and values are raw byte slices. The store maintains keys in sorted
/// order to support efficient range queries.
pub const KV = struct {
    ptr: *anyopaque,
    vtable: *const VTable,

    pub const VTable = struct {
        get: *const fn (ptr: *anyopaque, key: []const u8) ?[]const u8,
        set: *const fn (ptr: *anyopaque, key: []const u8, val: []const u8) std.mem.Allocator.Error!void,
        del: *const fn (ptr: *anyopaque, key: []const u8) bool,
        seek: *const fn (ptr: *anyopaque, key: []const u8) Iterator,
        deinit: *const fn (ptr: *anyopaque) void,
    };

    /// Look up a key. Returns the associated value, or null if not found.
    pub fn get(self: KV, key: []const u8) ?[]const u8 {
        return self.vtable.get(self.ptr, key);
    }

    /// Insert or update a key-value pair.
    pub fn set(self: KV, key: []const u8, val: []const u8) !void {
        return self.vtable.set(self.ptr, key, val);
    }

    /// Delete a key. Returns true if the key existed, false otherwise.
    pub fn del(self: KV, key: []const u8) bool {
        return self.vtable.del(self.ptr, key);
    }

    /// Return an iterator starting at the first key >= the given key.
    /// Enables range queries over sorted keys.
    pub fn seek(self: KV, key: []const u8) Iterator {
        return self.vtable.seek(self.ptr, key);
    }

    pub fn deinit(self: KV) void {
        self.vtable.deinit(self.ptr);
    }
};

// ---------------------------------------------------------------------------
// In-memory KV implementation (used for testing and as a reference)
// ---------------------------------------------------------------------------

/// A simple sorted in-memory key-value store backed by an ArrayList.
/// This is not the final implementation — it will be replaced by a B+Tree
/// backed by memory-mapped pages.
pub const MemKV = struct {
    allocator: std.mem.Allocator,
    entries: std.ArrayList(OwnedEntry),

    const OwnedEntry = struct {
        key: []u8,
        val: []u8,
    };

    pub fn init(allocator: std.mem.Allocator) MemKV {
        return .{
            .allocator = allocator,
            .entries = std.ArrayList(OwnedEntry).init(allocator),
        };
    }

    pub fn deinit(self: *MemKV) void {
        for (self.entries.items) |e| {
            self.allocator.free(e.key);
            self.allocator.free(e.val);
        }
        self.entries.deinit();
    }

    pub fn kv(self: *MemKV) KV {
        return .{
            .ptr = self,
            .vtable = &.{
                .get = memGet,
                .set = memSet,
                .del = memDel,
                .seek = memSeek,
                .deinit = memDeinit,
            },
        };
    }

    fn findIndex(self: *MemKV, key: []const u8) usize {
        var lo: usize = 0;
        var hi: usize = self.entries.items.len;
        while (lo < hi) {
            const mid = lo + (hi - lo) / 2;
            switch (std.mem.order(u8, self.entries.items[mid].key, key)) {
                .lt => lo = mid + 1,
                .gt => hi = mid,
                .eq => return mid,
            }
        }
        return lo;
    }

    fn memGet(ptr: *anyopaque, key: []const u8) ?[]const u8 {
        const self: *MemKV = @ptrCast(@alignCast(ptr));
        const idx = self.findIndex(key);
        if (idx >= self.entries.items.len) return null;
        const e = self.entries.items[idx];
        if (!std.mem.eql(u8, e.key, key)) return null;
        return e.val;
    }

    fn memSet(ptr: *anyopaque, key: []const u8, val: []const u8) std.mem.Allocator.Error!void {
        const self: *MemKV = @ptrCast(@alignCast(ptr));
        const idx = self.findIndex(key);
        if (idx < self.entries.items.len and std.mem.eql(u8, self.entries.items[idx].key, key)) {
            self.allocator.free(self.entries.items[idx].val);
            self.entries.items[idx].val = try self.allocator.dupe(u8, val);
        } else {
            const owned = OwnedEntry{
                .key = try self.allocator.dupe(u8, key),
                .val = try self.allocator.dupe(u8, val),
            };
            try self.entries.insert(idx, owned);
        }
    }

    fn memDel(ptr: *anyopaque, key: []const u8) bool {
        const self: *MemKV = @ptrCast(@alignCast(ptr));
        const idx = self.findIndex(key);
        if (idx >= self.entries.items.len) return false;
        const e = self.entries.items[idx];
        if (!std.mem.eql(u8, e.key, key)) return false;
        self.allocator.free(e.key);
        self.allocator.free(e.val);
        _ = self.entries.orderedRemove(idx);
        return true;
    }

    fn memSeek(ptr: *anyopaque, key: []const u8) Iterator {
        const self: *MemKV = @ptrCast(@alignCast(ptr));
        const idx = self.findIndex(key);
        const iter = self.allocator.create(MemIterator) catch @panic("OOM");
        iter.* = .{ .entries = self.entries.items, .index = idx };
        return .{
            .ptr = iter,
            .vtable = &.{
                .hasNext = MemIterator.hasNext,
                .next = MemIterator.next,
                .deinit = MemIterator.deinit,
            },
        };
    }

    fn memDeinit(ptr: *anyopaque) void {
        const self: *MemKV = @ptrCast(@alignCast(ptr));
        self.deinit();
    }
};

const MemIterator = struct {
    entries: []MemKV.OwnedEntry,
    index: usize,

    fn hasNext(ptr: *anyopaque) bool {
        const self: *MemIterator = @ptrCast(@alignCast(ptr));
        return self.index < self.entries.len;
    }

    fn next(ptr: *anyopaque) ?Entry {
        const self: *MemIterator = @ptrCast(@alignCast(ptr));
        if (self.index >= self.entries.len) return null;
        const e = self.entries[self.index];
        self.index += 1;
        return .{ .key = e.key, .val = e.val };
    }

    fn deinit(ptr: *anyopaque) void {
        const self: *MemIterator = @ptrCast(@alignCast(ptr));
        // MemIterator is allocated on the heap via MemKV.memSeek; free it.
        // We don't own `entries` — those belong to MemKV.
        _ = self;
    }
};

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

test "MemKV: get/set/del" {
    var store = MemKV.init(std.testing.allocator);
    defer store.deinit();

    const db = store.kv();

    try std.testing.expectEqual(@as(?[]const u8, null), db.get("hello"));

    try db.set("hello", "world");
    try std.testing.expectEqualStrings("world", db.get("hello").?);

    try db.set("hello", "zig");
    try std.testing.expectEqualStrings("zig", db.get("hello").?);

    try std.testing.expect(db.del("hello"));
    try std.testing.expectEqual(@as(?[]const u8, null), db.get("hello"));
    try std.testing.expect(!db.del("hello"));
}

test "MemKV: keys are kept in sorted order" {
    var store = MemKV.init(std.testing.allocator);
    defer store.deinit();

    const db = store.kv();
    try db.set("banana", "2");
    try db.set("apple", "1");
    try db.set("cherry", "3");

    var it = db.seek("");
    defer it.deinit();

    const e1 = it.next().?;
    try std.testing.expectEqualStrings("apple", e1.key);
    const e2 = it.next().?;
    try std.testing.expectEqualStrings("banana", e2.key);
    const e3 = it.next().?;
    try std.testing.expectEqualStrings("cherry", e3.key);
    try std.testing.expectEqual(@as(?Entry, null), it.next());
}

test "MemKV: range query with seek" {
    var store = MemKV.init(std.testing.allocator);
    defer store.deinit();

    const db = store.kv();
    try db.set("a", "1");
    try db.set("b", "2");
    try db.set("c", "3");
    try db.set("d", "4");

    var it = db.seek("b");
    defer it.deinit();

    const e1 = it.next().?;
    try std.testing.expectEqualStrings("b", e1.key);
    const e2 = it.next().?;
    try std.testing.expectEqualStrings("c", e2.key);
    _ = e2;
}
