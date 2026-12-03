//! Simulates 120Hz frame workloads back-to-back without sleeping or requiring a GPU.
const std = @import("std");
const core = @import("agora_core");

const target_hz = 120;
const frame_count = 1_000;
const quads_per_frame = 256;
const scales = [_]f64{ 1.25, 1.5, 2.0, 3.0 };

const Draw = struct {
    rect: core.LogicalRect,
    color: core.Color,
    layer: u8,
    pipeline: u4,
};

const Pool = core.HandlePool(Draw, .bench_draw);
const FrameWork = struct {
    pool: Pool = .empty,
    queue: core.RingQueue(Pool.HandleType) = .empty,
    quads: []core.QuadInstance,
    keys: []core.AlphaDrawKey,

    fn run(self: *FrameWork, allocator: std.mem.Allocator, io: std.Io, frame: usize) !void {
        const scale = try core.ScaleFactor.init(scales[frame % scales.len]);
        for (0..self.quads.len) |i| {
            const id = frame * quads_per_frame + i;
            const x: f64 = @floatFromInt(i);
            const y: f64 = @floatFromInt((frame + i * 3) % 128);
            const handle = try self.pool.acquire(allocator, .{
                .rect = .xywh(x + 0.25, y + 0.5, 18.5, 9.75),
                .color = .rgba(@truncate(id), @truncate(id >> 3), @truncate(id >> 6), @truncate(id * 29 + 13)),
                .layer = @intCast((i * 17 + frame * 3) % 12),
                .pipeline = @truncate(i ^ frame),
            });
            _ = try self.queue.push(allocator, io, handle);
        }

        var batch: [quads_per_frame]Pool.HandleType = undefined;
        const drained = self.queue.drain(io, &batch);
        if (drained != self.quads.len) return error.IncompleteFrame;
        for (batch[0..drained], self.quads, self.keys, 0..) |handle, *quad, *key, seq| {
            const draw = try self.pool.release(handle);
            const rect = draw.rect.toPhysical(scale);
            const color = draw.color.toPremultipliedRgbaU32();
            quad.* = .{
                .rect = .{
                    @floatFromInt(rect.origin.x.v),   @floatFromInt(rect.origin.y.v),
                    @floatFromInt(rect.size.width.v), @floatFromInt(rect.size.height.v),
                },
                .uv_or_aux = @splat(0),
                .color_tl = color,
                .color_br = color,
                .radii_packed = 0,
                .border_shadow = 0,
                .clip_id = 0,
                .mask_id = 0,
                .flags = (core.QuadFlags{ .is_opaque = draw.color.a == 255 }).raw(),
            };
            key.* = .{ .layer = draw.layer, .seq = @intCast(seq), .pipeline = draw.pipeline };
        }
        std.mem.sort(core.AlphaDrawKey, self.keys, {}, keyLessThan);
    }

    fn keyLessThan(_: void, lhs: core.AlphaDrawKey, rhs: core.AlphaDrawKey) bool {
        return lhs.sortValue() < rhs.sortValue();
    }
};

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    var guard: core.ZeroAllocGuard = .init(init.gpa);
    const allocator = guard.allocator();
    const quads = try allocator.alloc(core.QuadInstance, quads_per_frame);
    defer allocator.free(quads);
    const keys = try allocator.alloc(core.AlphaDrawKey, quads_per_frame);
    defer allocator.free(keys);
    var work: FrameWork = .{ .quads = quads, .keys = keys };
    defer work.pool.deinit(allocator);
    defer work.queue.deinit(allocator);
    try work.pool.ensureTotalCapacity(allocator, quads_per_frame);
    try work.queue.ensureTotalCapacity(io, allocator, quads_per_frame);
    // Touch both buffers and populate the pool's free list before measuring.
    try work.run(allocator, io, 0);

    var digest = std.hash.XxHash64.init(0);
    const baseline = guard.alloc_count;
    guard.deny_alloc = true;
    const start = std.Io.Clock.awake.now(io);
    for (0..frame_count) |frame| {
        try work.run(allocator, io, frame);
        // Consume every GPU record in painter order, including the packed sort key.
        for (keys) |key| {
            const value = key.sortValue();
            digest.update(std.mem.asBytes(&value));
            digest.update(std.mem.asBytes(&quads[key.seq]));
        }
    }
    const elapsed_ns = start.durationTo(std.Io.Clock.awake.now(io)).nanoseconds;
    const steady_allocs = guard.alloc_count - baseline;
    // Unlike a debug assertion, this also fails the CI run in ReleaseFast.
    if (steady_allocs != 0) return error.SteadyStateAllocation;

    var stdout_buf: [256]u8 = undefined;
    var stdout = std.Io.File.stdout().writer(io, &stdout_buf);
    try stdout.interface.print(
        "{d}Hz zero-alloc: frames={d} quads/frame={d} quads/s@target={d} steady_allocs={d} checksum=0x{x:0>16}\n",
        .{ target_hz, frame_count, quads_per_frame, target_hz * quads_per_frame, steady_allocs, digest.final() },
    );
    try stdout.interface.flush();

    // Keep machine-dependent timing separate from the deterministic stdout summary.
    std.debug.print("bench timing: ns/frame={d} budget_ns/frame={d} measured_frames/s={d}\n", .{
        @divTrunc(elapsed_ns, frame_count),
        @divTrunc(std.time.ns_per_s, target_hz),
        @divTrunc(frame_count * std.time.ns_per_s, @max(elapsed_ns, 1)),
    });
}
