//! Asynchronous / Deferred Ownership Byte Slice (`OwnedBytes`).
//!
//! Solves the cross-thread and OS-callback lifetime problem without extra copies:
//! - Static string/asset literals (`OwnedBytes.static("...")`) incur **0 allocations** and a no-op release.
//! - Zig-allocated slices (`OwnedBytes.fromOwnedSlice(alloc, buf)` / `dupe`) carry their exact
//!   `std.mem.Allocator` inline (zero extra heap header) and free cleanly on any thread.
//! - `intoCToken` / `destroyFromC` pack ownership into a single `*anyopaque` pointer directly
//!   compatible with generic C destruction callbacks of the form `void (*)(void *user_data)`.

const std = @import("std");
const Allocator = std.mem.Allocator;

/// A byte buffer plus its destructor, so the same value can carry bytes from Zig or a generic C callback (`void (*)(void *user_data)`) without the consumer knowing which.
/// `.empty` is a valid, allocation-free value.
pub const OwnedBytes = struct {
    /// The payload. Empty means "nothing to free".
    bytes: []const u8 = "",
    /// Opaque owner (allocator pointer, pool slot, library handle).
    ctx_ptr: ?*anyopaque = null,
    /// Allocator vtable or other type metadata the release function needs.
    ctx_meta: ?*const anyopaque = null,
    /// Called by `deinit()`; `null` for static memory, which must not be freed.
    release_fn: ?ReleaseFn = null,

    /// Frees the payload. `ctx_ptr` / `ctx_meta` are whatever the owner stashed.
    pub const ReleaseFn = *const fn (bytes: []const u8, ctx_ptr: ?*anyopaque, ctx_meta: ?*const anyopaque) void;

    /// Nothing to send and nothing to free.
    pub const empty: OwnedBytes = .{};

    /// Wraps compile-time or externally outliving immutable memory with zero overhead.
    pub inline fn static(bytes: []const u8) OwnedBytes {
        return .{ .bytes = bytes };
    }

    /// Takes ownership of `buf` allocated from `allocator` with zero heap overhead.
    pub inline fn fromOwnedSlice(allocator: Allocator, buf: []u8) OwnedBytes {
        if (buf.len == 0) return .empty;
        return .{
            .bytes = buf,
            .ctx_ptr = allocator.ptr,
            .ctx_meta = @ptrCast(allocator.vtable),
            .release_fn = releaseZigAllocator,
        };
    }

    /// Copies `src` into fresh `allocator`-backed memory managed by `OwnedBytes`.
    pub fn dupe(allocator: Allocator, src: []const u8) Allocator.Error!OwnedBytes {
        if (src.len == 0) return .empty;
        const copy = try allocator.dupe(u8, src);
        return fromOwnedSlice(allocator, copy);
    }

    /// Wraps foreign memory (e.g. slab pool slot, mmap, or C library buffer) with a custom deleter.
    pub inline fn initCustom(
        bytes: []const u8,
        ctx_ptr: ?*anyopaque,
        ctx_meta: ?*const anyopaque,
        release_fn: ReleaseFn,
    ) OwnedBytes {
        return .{
            .bytes = bytes,
            .ctx_ptr = ctx_ptr,
            .ctx_meta = ctx_meta,
            .release_fn = release_fn,
        };
    }

    /// The raw bytes.
    pub inline fn slice(self: *const OwnedBytes) []const u8 {
        return self.bytes;
    }

    /// Length in bytes.
    pub inline fn len(self: *const OwnedBytes) usize {
        return self.bytes.len;
    }

    /// Transfers ownership out of `self`, leaving `self.*` safely inert (`.empty`) so a `defer`
    /// in the caller becomes a harmless no-op.
    pub inline fn move(self: *OwnedBytes) OwnedBytes {
        const out = self.*;
        self.* = .empty;
        return out;
    }

    /// Releases underlying storage if owned and resets `self.*` to `.empty` (idempotent).
    pub inline fn deinit(self: *OwnedBytes) void {
        if (self.release_fn) |f| {
            f(self.bytes, self.ctx_ptr, self.ctx_meta);
        }
        self.* = .empty;
    }

    fn releaseZigAllocator(bytes: []const u8, ctx_ptr: ?*anyopaque, ctx_meta: ?*const anyopaque) void {
        const vtable: *const Allocator.VTable = @ptrCast(@alignCast(ctx_meta.?));
        // `Allocator.ptr` is documented as possibly `undefined` for stateless allocators
        // (`std.heap.wasm_allocator`, `std.heap.smp_allocator`, `std.heap.page_allocator`, ...).
        // Storing it through `?*anyopaque` can therefore legally observe `null` on some targets
        // (`wasm32-freestanding`, ReleaseFast/Small), so it MUST NOT be force-unwrapped here:
        // the allocator's vtable is fully self-contained and ignores `ptr` in those cases.
        const allocator: Allocator = .{
            .ptr = if (ctx_ptr) |p| p else undefined,
            .vtable = vtable,
        };
        const mut_ptr: [*]u8 = @constCast(bytes.ptr);
        allocator.free(mut_ptr[0..bytes.len]);
    }

    // ------------------------------------------------------------------------
    // Single-pointer C callback bridge (e.g. `GDestroyNotify` / Win32 stream)
    // ------------------------------------------------------------------------

    const CBox = struct {
        payload: OwnedBytes,
        box_alloc: Allocator,
    };

    /// A borrowed view of the payload, shaped for a C ABI (`ptr` + `len` + `user_data`).
    pub const CParts = struct {
        /// Pointer to the first byte (may be `null` for an empty payload).
        ptr: ?[*]const u8,
        /// Length in bytes.
        len: usize,
        /// Pass to C `user_data`; invoke `OwnedBytes.destroyFromC(token)` when C finishes reading `ptr[0..len]`.
        /// May be `null` when the slice requires no destruction (static/empty), in which case `destroyFromC(null)` is also safe.
        token: ?*anyopaque,
    };

    /// Converts `self` into `(ptr, len, user_data_token)` for C APIs whose completion callback
    /// only accepts a single `void* user_data` argument. Static slices allocate **0 bytes**.
    pub fn intoCParts(self: *OwnedBytes, box_alloc: Allocator) Allocator.Error!CParts {
        if (self.release_fn == null) {
            const p: ?[*]const u8 = if (self.bytes.len > 0) self.bytes.ptr else null;
            const n = self.bytes.len;
            self.* = .empty;
            return .{ .ptr = p, .len = n, .token = null };
        }
        const box = try box_alloc.create(CBox);
        box.* = .{
            .payload = self.move(),
            .box_alloc = box_alloc,
        };
        return .{
            .ptr = box.payload.bytes.ptr,
            .len = box.payload.bytes.len,
            .token = box,
        };
    }

    /// C-ABI compatible destruction callback matching `void (*)(void *user_data)`.
    pub fn destroyFromC(token: ?*anyopaque) callconv(.c) void {
        const ptr = token orelse return;
        const box: *CBox = @ptrCast(@alignCast(ptr));
        const alloc = box.box_alloc;
        box.payload.deinit();
        alloc.destroy(box);
    }
};

// ============================================================================
// Unit & Ownership Transfer Tests
// ============================================================================

test "OwnedBytes: static, allocator-backed, idempotent deinit, move, and C callback bridge" {
    const alloc = std.testing.allocator;

    // 1. Static literal requires zero heap allocations and double-deinit is safe
    var s = OwnedBytes.static("hello static");
    try std.testing.expectEqualStrings("hello static", s.slice());
    s.deinit();
    s.deinit();
    try std.testing.expectEqual(@as(usize, 0), s.len());

    // 2. Heap allocation + move semantics ensure zero double-free & zero leak
    var original = try OwnedBytes.dupe(alloc, "payload from worker thread");
    defer original.deinit(); // Will be a safe no-op after `.move()`
    var transferred = original.move();
    try std.testing.expectEqual(@as(usize, 0), original.len());
    try std.testing.expectEqualStrings("payload from worker thread", transferred.slice());

    // 3. Round-trip through C single-pointer callback (generic C callback simulation)
    const c_parts = try transferred.intoCParts(alloc);
    try std.testing.expect(c_parts.token != null);
    try std.testing.expectEqualStrings("payload from worker thread", c_parts.ptr.?[0..c_parts.len]);
    OwnedBytes.destroyFromC(c_parts.token);

    // Static CParts allocates nothing and tolerates null token destruction
    var static_bytes = OwnedBytes.static("zero-alloc asset");
    const static_parts = try static_bytes.intoCParts(alloc);
    try std.testing.expect(static_parts.token == null);
    OwnedBytes.destroyFromC(static_parts.token);
}

test "OwnedBytes: static and move operations remain allocation-free" {
    const harness = @import("test_harness.zig");
    var guard: harness.ZeroAllocGuard = .init(std.testing.allocator);
    const allocator = guard.allocator();
    var static_bytes = OwnedBytes.static("static payload");
    const moved_static = static_bytes.move();
    try std.testing.expectEqualStrings("static payload", moved_static.slice());
    const owned_buf = try allocator.dupe(u8, "owned");
    guard.deny_alloc = true;
    const before = guard.alloc_count;
    static_bytes.deinit();
    var owned = OwnedBytes.fromOwnedSlice(allocator, owned_buf);
    const moved = owned.move();
    try std.testing.expectEqualStrings("owned", moved.slice());
    var release = moved;
    release.deinit();
    var static_c = OwnedBytes.static("c payload");
    const parts = try static_c.intoCParts(allocator);
    try std.testing.expect(parts.token == null);
    try std.testing.expectEqualStrings("c payload", parts.ptr.?[0..parts.len]);
    OwnedBytes.destroyFromC(parts.token);
    try std.testing.expectEqual(before, guard.alloc_count);
}

const ReleaseProbe = struct {
    calls: usize = 0,
    bytes_seen: []const u8 = "",
    meta_seen: ?*const anyopaque = null,

    fn record(bytes: []const u8, ctx: ?*anyopaque, meta: ?*const anyopaque) void {
        const self: *@This() = @ptrCast(@alignCast(ctx.?));
        self.calls += 1;
        self.bytes_seen = bytes;
        self.meta_seen = meta;
    }
};

test "OwnedBytes calls a custom destructor exactly once with or without move" {
    var direct: ReleaseProbe = .{};
    var owned = OwnedBytes.initCustom("direct", &direct, null, ReleaseProbe.record);
    owned.deinit();
    owned.deinit();
    try std.testing.expectEqual(@as(usize, 1), direct.calls);
    try std.testing.expectEqualStrings("direct", direct.bytes_seen);

    const metadata: u8 = 0x42;
    var transferred: ReleaseProbe = .{};
    var original = OwnedBytes.initCustom("moved", &transferred, &metadata, ReleaseProbe.record);
    var moved = original.move();
    defer moved.deinit();
    original.deinit();
    original.deinit();
    try std.testing.expectEqual(@as(usize, 0), transferred.calls);
    try std.testing.expectEqualStrings("moved", moved.slice());

    moved.deinit();
    moved.deinit();
    try std.testing.expectEqual(@as(usize, 1), transferred.calls);
    try std.testing.expectEqualStrings("moved", transferred.bytes_seen);
    try std.testing.expectEqual(@as(?*const anyopaque, &metadata), transferred.meta_seen);
}

test "OwnedBytes C parts transfer custom ownership without copying the payload" {
    const payload: []const u8 = "foreign\x00buffer";
    const metadata: u8 = 0x73;
    var probe: ReleaseProbe = .{};
    var owner = OwnedBytes.initCustom(payload, &probe, &metadata, ReleaseProbe.record);
    defer owner.deinit();

    // A failed box allocation must leave the Zig owner intact.
    try std.testing.expectError(error.OutOfMemory, owner.intoCParts(.failing));
    try std.testing.expectEqualStrings(payload, owner.slice());
    try std.testing.expectEqual(@as(usize, 0), probe.calls);

    const destroy: *const fn (?*anyopaque) callconv(.c) void = OwnedBytes.destroyFromC;
    {
        const parts = try owner.intoCParts(std.testing.allocator);
        defer destroy(parts.token);
        try std.testing.expect(parts.token != null);
        try std.testing.expectEqual(@as(?[*]const u8, payload.ptr), parts.ptr);
        try std.testing.expectEqual(payload.len, parts.len);
        try std.testing.expectEqualStrings(payload, parts.ptr.?[0..parts.len]);
        try std.testing.expectEqual(@as(usize, 0), owner.len());
        owner.deinit();
        try std.testing.expectEqual(@as(usize, 0), probe.calls);
    }
    try std.testing.expectEqual(@as(usize, 1), probe.calls);
    try std.testing.expectEqualStrings(payload, probe.bytes_seen);
    try std.testing.expectEqual(@as(?*const anyopaque, &metadata), probe.meta_seen);

    const empty_parts = try owner.intoCParts(.failing);
    try std.testing.expectEqual(OwnedBytes.CParts{ .ptr = null, .len = 0, .token = null }, empty_parts);
    destroy(empty_parts.token);
}
