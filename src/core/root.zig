//! agora_core: pure generic UI common core (std/builtin only, no libc).
const std = @import("std");

pub const gpu_abi = @import("gpu_abi.zig");
pub const test_harness = @import("test_harness.zig");
pub const handle_pool = @import("handle_pool.zig");
pub const queue = @import("queue.zig");
pub const geometry = @import("geometry.zig");
pub const owned_bytes = @import("owned_bytes.zig");

pub const QuadKind = gpu_abi.QuadKind;
pub const QuadFlags = gpu_abi.QuadFlags;
pub const QuadInstance = gpu_abi.QuadInstance;
pub const ClipRect = gpu_abi.ClipRect;
pub const VertexUniforms = gpu_abi.VertexUniforms;
pub const FragmentUniforms = gpu_abi.FragmentUniforms;
pub const AlphaDrawKey = gpu_abi.AlphaDrawKey;
pub const ZeroAllocGuard = test_harness.ZeroAllocGuard;
pub const Handle = handle_pool.Handle;
pub const HandlePool = handle_pool.HandlePool;
pub const RingQueue = queue.RingQueue;
pub const OwnedBytes = owned_bytes.OwnedBytes;
pub const Color = geometry.Color;
pub const LogicalPx = geometry.LogicalPx;
pub const PhysicalPx = geometry.PhysicalPx;
pub const ScaleFactor = geometry.ScaleFactor;
pub const LogicalPoint = geometry.LogicalPoint;
pub const PhysicalPoint = geometry.PhysicalPoint;
pub const LogicalSize = geometry.LogicalSize;
pub const PhysicalSize = geometry.PhysicalSize;
pub const LogicalRect = geometry.LogicalRect;
pub const PhysicalRect = geometry.PhysicalRect;

test {
    std.testing.refAllDecls(@This());
    _ = gpu_abi;
    _ = test_harness;
    _ = handle_pool;
    _ = queue;
    _ = geometry;
    _ = owned_bytes;
}

test "core re-exports are identical types" {
    try std.testing.expect(QuadInstance == gpu_abi.QuadInstance);
    try std.testing.expect(ZeroAllocGuard == test_harness.ZeroAllocGuard);
    try std.testing.expect(HandlePool == handle_pool.HandlePool);
    try std.testing.expect(RingQueue == queue.RingQueue);
    try std.testing.expect(Color == geometry.Color);
    try std.testing.expect(OwnedBytes == owned_bytes.OwnedBytes);
}
