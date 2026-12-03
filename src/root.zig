//! agora: public facade of the Agora generic UI common core.
const std = @import("std");

pub const core = @import("agora_core");

pub const version = std.SemanticVersion{ .major = 0, .minor = 1, .patch = 0 };

test "version is 0.1.0" {
    try std.testing.expectEqual(@as(usize, 0), version.major);
    try std.testing.expectEqual(@as(usize, 1), version.minor);
    try std.testing.expectEqual(@as(usize, 0), version.patch);
}

test "integration: build a quad instance through the facade" {
    const abi = core.gpu_abi;
    const clips = [_]abi.ClipRect{.{ .x0 = 0, .y0 = 0, .x1 = 100, .y1 = 100 }};
    const q: abi.QuadInstance = .{
        .rect = .{ 10, 10, 20, 20 },
        .uv_or_aux = @splat(0),
        .color_tl = 0xff0000ff,
        .color_br = 0xff0000ff,
        .radii_packed = 0x04040404,
        .border_shadow = 0,
        .clip_id = 0,
        .mask_id = 0,
        .flags = (abi.QuadFlags{ .kind = .solid_sdf, .is_opaque = true }).raw(),
    };
    try std.testing.expect(q.rect[0] >= clips[q.clip_id].x0);
    const bytes = std.mem.asBytes(&q);
    try std.testing.expectEqual(@as(usize, 64), bytes.len);
}

test "integration: zero-alloc steady-state frame via facade" {
    var guard: core.ZeroAllocGuard = .init(std.testing.allocator);
    const a = guard.allocator();
    var quads: std.ArrayList(core.QuadInstance) = .empty;
    defer quads.deinit(a);
    try quads.ensureTotalCapacity(a, 8);
    guard.deny_alloc = true;
    const baseline = guard.alloc_count;
    for (0..4) |frame| {
        quads.clearRetainingCapacity();
        for (0..8) |i| {
            try quads.append(a, .{
                .rect = .{ @floatFromInt(i), @floatFromInt(frame), 1, 1 },
                .uv_or_aux = @splat(0),
                .color_tl = 0,
                .color_br = 0,
                .radii_packed = 0,
                .border_shadow = 0,
                .clip_id = 0,
                .mask_id = 0,
                .flags = 0,
            });
        }
    }
    try std.testing.expectEqual(baseline, guard.alloc_count);
}

test {
    std.testing.refAllDecls(@This());
}
