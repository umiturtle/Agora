//! agora_core: pure generic UI common core (std/builtin only, no libc).
const std = @import("std");

pub const gpu_abi = @import("gpu_abi.zig");
pub const test_harness = @import("test_harness.zig");

pub const QuadKind = gpu_abi.QuadKind;
pub const QuadFlags = gpu_abi.QuadFlags;
pub const QuadInstance = gpu_abi.QuadInstance;
pub const ClipRect = gpu_abi.ClipRect;
pub const VertexUniforms = gpu_abi.VertexUniforms;
pub const FragmentUniforms = gpu_abi.FragmentUniforms;
pub const AlphaDrawKey = gpu_abi.AlphaDrawKey;
pub const ZeroAllocGuard = test_harness.ZeroAllocGuard;

test {
    std.testing.refAllDecls(@This());
    _ = gpu_abi;
    _ = test_harness;
}

test "core re-exports are identical types" {
    try std.testing.expect(QuadInstance == gpu_abi.QuadInstance);
    try std.testing.expect(ZeroAllocGuard == test_harness.ZeroAllocGuard);
}
