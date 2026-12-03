//! Test-only allocator wrapper that detects hidden heap allocations in
//! steady-state (e.g. 120Hz frame) code paths.
const std = @import("std");

pub const ZeroAllocGuard = struct {
    backing: std.mem.Allocator,
    /// Number of `alloc` attempts and growing `resize`/`remap` attempts (allowed or denied).
    alloc_count: usize = 0,
    /// When true, `alloc` and growing `resize`/`remap` fail; `free` and shrinking `resize`/`remap` still work.
    deny_alloc: bool = false,

    pub fn init(backing: std.mem.Allocator) ZeroAllocGuard {
        return .{ .backing = backing };
    }

    pub fn allocator(self: *ZeroAllocGuard) std.mem.Allocator {
        return .{
            .ptr = self,
            .vtable = &.{
                .alloc = allocFn,
                .resize = resizeFn,
                .remap = remapFn,
                .free = freeFn,
            },
        };
    }

    fn allocFn(ctx: *anyopaque, len: usize, alignment: std.mem.Alignment, ret_addr: usize) ?[*]u8 {
        const self: *ZeroAllocGuard = @ptrCast(@alignCast(ctx));
        self.alloc_count += 1;
        if (self.deny_alloc) return null;
        return self.backing.rawAlloc(len, alignment, ret_addr);
    }

    fn resizeFn(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, new_len: usize, ret_addr: usize) bool {
        const self: *ZeroAllocGuard = @ptrCast(@alignCast(ctx));
        if (new_len > memory.len) {
            self.alloc_count += 1;
            if (self.deny_alloc) return false;
        }
        return self.backing.rawResize(memory, alignment, new_len, ret_addr);
    }

    fn remapFn(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, new_len: usize, ret_addr: usize) ?[*]u8 {
        const self: *ZeroAllocGuard = @ptrCast(@alignCast(ctx));
        if (new_len > memory.len) {
            self.alloc_count += 1;
            if (self.deny_alloc) return null;
        }
        return self.backing.rawRemap(memory, alignment, new_len, ret_addr);
    }

    fn freeFn(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, ret_addr: usize) void {
        const self: *ZeroAllocGuard = @ptrCast(@alignCast(ctx));
        self.backing.rawFree(memory, alignment, ret_addr);
    }
};

const testing = std.testing;

test "allow mode forwards alloc and counts" {
    var guard: ZeroAllocGuard = .init(testing.allocator);
    const a = guard.allocator();
    const buf = try a.alloc(u8, 32);
    defer a.free(buf);
    try testing.expectEqual(@as(usize, 1), guard.alloc_count);
    try testing.expectEqual(@as(usize, 32), buf.len);
}

test "deny mode rejects alloc" {
    var guard: ZeroAllocGuard = .init(testing.allocator);
    guard.deny_alloc = true;
    try testing.expectError(error.OutOfMemory, guard.allocator().alloc(u8, 16));
    try testing.expectEqual(@as(usize, 1), guard.alloc_count);
}

test "deny mode rejects ArrayList growth" {
    var guard: ZeroAllocGuard = .init(testing.allocator);
    const a = guard.allocator();
    var list: std.ArrayList(u32) = .empty;
    defer list.deinit(a);
    try list.ensureTotalCapacityPrecise(a, 4);
    guard.deny_alloc = true;
    for (0..4) |i| try list.append(a, @intCast(i));
    try testing.expectError(error.OutOfMemory, list.append(a, 99));
    try testing.expectEqual(@as(usize, 4), list.items.len);
}

test "deny mode allows free and buffer reuse" {
    var guard: ZeroAllocGuard = .init(testing.allocator);
    const a = guard.allocator();
    var list: std.ArrayList(u8) = .empty;
    try list.ensureTotalCapacity(a, 64);
    const before = guard.alloc_count;
    guard.deny_alloc = true;
    for (0..3) |_| {
        list.clearRetainingCapacity();
        try list.appendSlice(a, "steady-state frame");
    }
    try testing.expectEqual(before, guard.alloc_count);
    list.deinit(a); // free must still succeed while denying
}

test "deny mode allows non-growing resize" {
    var guard: ZeroAllocGuard = .init(testing.allocator);
    const a = guard.allocator();
    const buf = try a.alloc(u8, 64);
    guard.deny_alloc = true;
    const before = guard.alloc_count;
    // Shrinking is forwarded to the backing allocator (which may or may not succeed in place).
    const live = if (a.resize(buf, 16)) buf[0..16] else buf;
    try testing.expectEqual(before, guard.alloc_count);
    a.free(live);
}

test "remap growth denied, shrink allowed" {
    var guard: ZeroAllocGuard = .init(testing.allocator);
    const a = guard.allocator();
    var buf = try a.alloc(u8, 32);
    guard.deny_alloc = true;
    try testing.expect(a.remap(buf, 4096) == null);
    try testing.expect(!a.resize(buf, 4096));
    if (a.remap(buf, 8)) |shrunk| buf = shrunk;
    a.free(buf);
}

test "toggling deny off restores allocation" {
    var guard: ZeroAllocGuard = .init(testing.allocator);
    const a = guard.allocator();
    guard.deny_alloc = true;
    try testing.expectError(error.OutOfMemory, a.create(u64));
    guard.deny_alloc = false;
    const p = try a.create(u64);
    defer a.destroy(p);
    p.* = 42;
    try testing.expectEqual(@as(usize, 2), guard.alloc_count);
}
