//! Wave 0 frozen contract: the single ABI shared by the CPU host and GPU shaders
//! (spirv32-vulkan) for every Agora consumer (Zelos and other Zig UI engines).
//!
//! This file is intentionally domain-agnostic. Application-specific quad kinds
//! must be mapped onto `custom_a` / `custom_b` by the consumer, never added here.
//! Any change requires a Wave 0 contract review and a synchronized update of all
//! shader modules.
const std = @import("std");

/// Shader dispatch kind. Stored in the low 4 bits of `QuadFlags`.
pub const QuadKind = enum(u4) {
    solid_sdf = 0,
    glyph_alpha = 1,
    rgba_image = 2,
    /// Reserved for consumer-defined pipelines (e.g. a custom plot renderer).
    custom_a = 3,
    /// Reserved for consumer-defined pipelines (e.g. a custom texture format).
    custom_b = 4,
};

pub const QuadFlags = packed struct(u32) {
    kind: QuadKind = .solid_sdf,
    has_border: bool = false,
    has_shadow: bool = false,
    is_opaque: bool = false,
    _pad: u25 = 0,

    pub inline fn raw(self: QuadFlags) u32 {
        return @backingInt(self);
    }
};

/// 64-byte GPU record (a 16-byte size multiple matching std430/std140 stride) — Set 0, Binding 0.
pub const QuadInstance = extern struct {
    /// 0..16 physical pixels (x, y, w, h)
    rect: [4]f32,
    /// 16..32 atlas UV or consumer-defined auxiliary data
    uv_or_aux: [4]f32,
    /// 32..36 premultiplied RGBA8 (top-left)
    color_tl: u32,
    /// 36..40 premultiplied RGBA8 (bottom-right)
    color_br: u32,
    /// 40..44 corner radii, u8 x 4
    radii_packed: u32,
    /// 44..48 border_w(u8) | shadow_blur(u8) | tex_layer(u16)
    border_shadow: u32,
    /// 48..50 index into ClipRect[]
    clip_id: u16,
    /// 50..52 0 = axis-aligned only, 1+ = R8 clip mask atlas
    mask_id: u16,
    /// 52..56 QuadFlags.raw()
    flags: u32,
    /// 56..64
    _pad: [2]u32 = @splat(0),
};

/// 16 bytes — Set 0, Binding 1 (ClipRect storage buffer).
pub const ClipRect = extern struct {
    x0: f32,
    y0: f32,
    x1: f32,
    y1: f32,
};

/// 32 bytes — Set 1, Binding 0 (vertex uniforms).
pub const VertexUniforms = extern struct {
    viewport_px: [2]f32,
    inv_viewport: [2]f32,
    pixel_density: f32,
    time_sec: f32,
    _pad: [2]f32 = @splat(0.0),
};

/// 32 bytes — Set 3, Binding 0 (fragment uniforms).
pub const FragmentUniforms = extern struct {
    /// 1 for SDR fallback, 0 for SDR_LINEAR swapchains
    apply_srgb_encode: u32,
    /// 0: BT.709, 1: BT.2020
    color_matrix_id: u32,
    aa_sharpness: f32,
    _pad: [5]f32 = @splat(0.0),
};

/// 64-bit sort key for the alpha pass. `seq` sits directly below `layer` so the
/// Painter's Algorithm order (layer, then submission order) can never be broken
/// by pipeline batching.
pub const AlphaDrawKey = packed struct(u64) {
    pipeline: u4,
    _pad: u20 = 0,
    seq: u32,
    layer: u8,

    pub inline fn sortValue(self: AlphaDrawKey) u64 {
        return @backingInt(self);
    }
};

/// Check GPU record layout: field alignment is at most 16 bytes and total size
/// is a 16-byte multiple matching std430/std140 array stride; this does not
/// require the Zig struct's @alignOf to be 16.
pub fn assertGpuStruct(comptime T: type, comptime expected_size: usize) void {
    const info = @typeInfo(T).@"struct";
    if (info.layout != .@"extern") @compileError(@typeName(T) ++ " must be extern struct");
    inline for (info.field_names, info.field_types) |name, FieldT| {
        if (@alignOf(FieldT) > 16) @compileError("Alignment > 16 on " ++ name);
    }
    if (@sizeOf(T) != expected_size) @compileError(@typeName(T) ++ " size mismatch");
    if (@sizeOf(T) % 16 != 0) @compileError(@typeName(T) ++ " must have a 16-byte size multiple");
}

comptime {
    assertGpuStruct(QuadInstance, 64);
    assertGpuStruct(ClipRect, 16);
    assertGpuStruct(VertexUniforms, 32);
    assertGpuStruct(FragmentUniforms, 32);
    std.debug.assert(@offsetOf(QuadInstance, "uv_or_aux") == 16);
    std.debug.assert(@offsetOf(QuadInstance, "color_tl") == 32);
    std.debug.assert(@offsetOf(QuadInstance, "clip_id") == 48);
}

const testing = std.testing;

test "gpu structs have frozen sizes" {
    try testing.expectEqual(@as(usize, 64), @sizeOf(QuadInstance));
    try testing.expectEqual(@as(usize, 16), @sizeOf(ClipRect));
    try testing.expectEqual(@as(usize, 32), @sizeOf(VertexUniforms));
    try testing.expectEqual(@as(usize, 32), @sizeOf(FragmentUniforms));
    try testing.expectEqual(@as(usize, 4), @sizeOf(QuadFlags));
    try testing.expectEqual(@as(usize, 8), @sizeOf(AlphaDrawKey));
}

test "QuadInstance field offsets are frozen" {
    try testing.expectEqual(@as(usize, 0), @offsetOf(QuadInstance, "rect"));
    try testing.expectEqual(@as(usize, 16), @offsetOf(QuadInstance, "uv_or_aux"));
    try testing.expectEqual(@as(usize, 32), @offsetOf(QuadInstance, "color_tl"));
    try testing.expectEqual(@as(usize, 36), @offsetOf(QuadInstance, "color_br"));
    try testing.expectEqual(@as(usize, 40), @offsetOf(QuadInstance, "radii_packed"));
    try testing.expectEqual(@as(usize, 44), @offsetOf(QuadInstance, "border_shadow"));
    try testing.expectEqual(@as(usize, 48), @offsetOf(QuadInstance, "clip_id"));
    try testing.expectEqual(@as(usize, 50), @offsetOf(QuadInstance, "mask_id"));
    try testing.expectEqual(@as(usize, 52), @offsetOf(QuadInstance, "flags"));
    try testing.expectEqual(@as(usize, 56), @offsetOf(QuadInstance, "_pad"));
}

test "uniform and clip offsets are frozen" {
    try testing.expectEqual(@as(usize, 8), @offsetOf(ClipRect, "x1"));
    try testing.expectEqual(@as(usize, 8), @offsetOf(VertexUniforms, "inv_viewport"));
    try testing.expectEqual(@as(usize, 16), @offsetOf(VertexUniforms, "pixel_density"));
    try testing.expectEqual(@as(usize, 20), @offsetOf(VertexUniforms, "time_sec"));
    try testing.expectEqual(@as(usize, 8), @offsetOf(FragmentUniforms, "aa_sharpness"));
    try testing.expectEqual(@as(usize, 12), @offsetOf(FragmentUniforms, "_pad"));
}

test "gpu structs never exceed 16-byte alignment" {
    try testing.expect(@alignOf(QuadInstance) <= 16);
    try testing.expect(@alignOf(ClipRect) <= 16);
    try testing.expect(@alignOf(VertexUniforms) <= 16);
    try testing.expect(@alignOf(FragmentUniforms) <= 16);
}

test "QuadKind backing ints are frozen" {
    try testing.expectEqual(@as(u4, 0), @backingInt(QuadKind.solid_sdf));
    try testing.expectEqual(@as(u4, 1), @backingInt(QuadKind.glyph_alpha));
    try testing.expectEqual(@as(u4, 2), @backingInt(QuadKind.rgba_image));
    try testing.expectEqual(@as(u4, 3), @backingInt(QuadKind.custom_a));
    try testing.expectEqual(@as(u4, 4), @backingInt(QuadKind.custom_b));
    try testing.expectEqual(QuadKind.custom_b, @as(QuadKind, @fromBackingInt(@as(u4, 4))));
}

test "QuadFlags.raw packs kind and bits" {
    try testing.expectEqual(@as(u32, 0), (QuadFlags{}).raw());
    try testing.expectEqual(@as(u32, 2), (QuadFlags{ .kind = .rgba_image }).raw());
    try testing.expectEqual(@as(u32, 0x10), (QuadFlags{ .has_border = true }).raw());
    try testing.expectEqual(@as(u32, 0x20), (QuadFlags{ .has_shadow = true }).raw());
    try testing.expectEqual(@as(u32, 0x40), (QuadFlags{ .is_opaque = true }).raw());
    const all: QuadFlags = .{ .kind = .custom_b, .has_border = true, .has_shadow = true, .is_opaque = true };
    try testing.expectEqual(@as(u32, 0x74), all.raw());
}

test "defaults zero padding" {
    const q: QuadInstance = .{
        .rect = .{ 1, 2, 3, 4 },
        .uv_or_aux = @splat(0),
        .color_tl = 0xffffffff,
        .color_br = 0,
        .radii_packed = 0,
        .border_shadow = 0,
        .clip_id = 0,
        .mask_id = 0,
        .flags = (QuadFlags{ .kind = .glyph_alpha }).raw(),
    };
    try testing.expectEqual([2]u32{ 0, 0 }, q._pad);
    const vu: VertexUniforms = .{ .viewport_px = .{ 800, 600 }, .inv_viewport = .{ 1.0 / 800.0, 1.0 / 600.0 }, .pixel_density = 1, .time_sec = 0 };
    try testing.expectEqual([2]f32{ 0, 0 }, vu._pad);
    const fu: FragmentUniforms = .{ .apply_srgb_encode = 1, .color_matrix_id = 0, .aa_sharpness = 1 };
    for (fu._pad) |p| try testing.expectEqual(@as(f32, 0), p);
    const k: AlphaDrawKey = .{ .pipeline = 0, .seq = 0, .layer = 0 };
    try testing.expectEqual(@as(u64, 0), k.sortValue());
}

test "AlphaDrawKey layer dominates seq and pipeline" {
    const low: AlphaDrawKey = .{ .pipeline = 15, .seq = std.math.maxInt(u32), .layer = 0 };
    const high: AlphaDrawKey = .{ .pipeline = 0, .seq = 0, .layer = 1 };
    try testing.expect(low.sortValue() < high.sortValue());
}

test "AlphaDrawKey seq dominates pipeline within a layer" {
    const first: AlphaDrawKey = .{ .pipeline = 15, .seq = 10, .layer = 3 };
    const second: AlphaDrawKey = .{ .pipeline = 0, .seq = 11, .layer = 3 };
    try testing.expect(first.sortValue() < second.sortValue());
    const a: AlphaDrawKey = .{ .pipeline = 1, .seq = 10, .layer = 3 };
    try testing.expect(a.sortValue() < first.sortValue());
}

test "AlphaDrawKey sorting yields painter order" {
    var keys = [_]AlphaDrawKey{
        .{ .pipeline = 2, .seq = 5, .layer = 2 },
        .{ .pipeline = 0, .seq = 9, .layer = 1 },
        .{ .pipeline = 3, .seq = 1, .layer = 2 },
        .{ .pipeline = 1, .seq = 2, .layer = 1 },
    };
    const S = struct {
        fn lessThan(_: void, x: AlphaDrawKey, y: AlphaDrawKey) bool {
            return x.sortValue() < y.sortValue();
        }
    };
    std.mem.sort(AlphaDrawKey, &keys, {}, S.lessThan);
    const expected = [_][2]u32{ .{ 1, 2 }, .{ 1, 9 }, .{ 2, 1 }, .{ 2, 5 } };
    for (keys, expected) |k, e| {
        try testing.expectEqual(e[0], @as(u32, k.layer));
        try testing.expectEqual(e[1], k.seq);
    }
    try testing.expectEqual(@as(u64, 1) << 56, (AlphaDrawKey{ .pipeline = 0, .seq = 0, .layer = 1 }).sortValue());
    try testing.expectEqual(@as(u64, 1) << 24, (AlphaDrawKey{ .pipeline = 0, .seq = 1, .layer = 0 }).sortValue());
}

test "QuadFlags round-trip every kind and flag combination at padding boundaries" {
    const kinds = [_]QuadKind{ .solid_sdf, .glyph_alpha, .rgba_image, .custom_a, .custom_b };
    const paddings = [_]u25{ 0, 1, 1 << 24, std.math.maxInt(u25) };
    for (kinds, 0..) |kind, ordinal| {
        for (0..8) |bits| {
            for (paddings) |pad| {
                const flags: QuadFlags = .{
                    .kind = kind,
                    .has_border = bits & 1 != 0,
                    .has_shadow = bits & 2 != 0,
                    .is_opaque = bits & 4 != 0,
                    ._pad = pad,
                };
                const expected: u32 = @as(u32, @intCast(ordinal | (bits << 4))) | (@as(u32, pad) << 7);
                try testing.expectEqual(expected, flags.raw());
                try testing.expectEqual(flags, @as(QuadFlags, @fromBackingInt(expected)));
            }
        }
    }
}

test "AlphaDrawKey stable sort matches painter order across 256 seeded keys with ties" {
    const Entry = struct {
        key: AlphaDrawKey,
        input_index: usize,

        fn lessPacked(_: void, lhs: @This(), rhs: @This()) bool {
            return lhs.key.sortValue() < rhs.key.sortValue();
        }

        fn lessReference(_: void, lhs: @This(), rhs: @This()) bool {
            const a = lhs.key;
            const b = rhs.key;
            if (a.layer != b.layer) return a.layer < b.layer;
            if (a.seq != b.seq) return a.seq < b.seq;
            if (a.pipeline != b.pipeline) return a.pipeline < b.pipeline;
            // The original position is the tie-break only in the reference order.
            return lhs.input_index < rhs.input_index;
        }
    };

    // Only 64 distinct tuples are possible, so equal keys are guaranteed.
    const layers = [_]u8{ 0, 1, 127, 255 };
    const seqs = [_]u32{ 0, 1, 1 << 31, std.math.maxInt(u32) };
    const pipelines = [_]u4{ 0, 1, 8, 15 };
    var prng = std.Random.DefaultPrng.init(0x57415545);
    const random = prng.random();
    var entries: [256]Entry = undefined;
    for (&entries, 0..) |*entry, i| {
        entry.* = .{
            .key = .{
                .layer = layers[random.int(u2)],
                .seq = seqs[random.int(u2)],
                .pipeline = pipelines[random.int(u2)],
            },
            .input_index = i,
        };
    }

    var expected = entries;
    std.mem.sortUnstable(Entry, &expected, {}, Entry.lessReference);
    std.mem.sort(Entry, &entries, {}, Entry.lessPacked);
    try testing.expectEqualSlices(Entry, &expected, &entries);
}

test "QuadInstance serializes to the frozen byte layout and round-trips" {
    const quad: QuadInstance = .{
        .rect = .{ -1.5, -0.0, 3.25, 4.5 },
        .uv_or_aux = .{ 0.125, 0.25, 0.5, 1.0 },
        .color_tl = 0x4433_2211,
        .color_br = 0x8877_6655,
        .radii_packed = 0xbbaa_9988,
        .border_shadow = 0xddcc_bbaa,
        .clip_id = 0xfedc,
        .mask_id = 0x1234,
        .flags = (QuadFlags{ .kind = .custom_b, .has_border = true, .has_shadow = true, .is_opaque = true }).raw(),
    };

    // Independent native-endian fixture, including IEEE 754 encodings and default pad bytes.
    const endian = std.lang.Endian.native;
    var expected: [64]u8 = @splat(0);
    const words = [_]u32{
        0xbfc0_0000, 0x8000_0000, 0x4050_0000, 0x4090_0000,
        0x3e00_0000, 0x3e80_0000, 0x3f00_0000, 0x3f80_0000,
        0x4433_2211, 0x8877_6655, 0xbbaa_9988, 0xddcc_bbaa,
    };
    for (words, 0..) |word, i| std.mem.writeInt(u32, expected[i * 4 ..][0..4], word, endian);
    std.mem.writeInt(u16, expected[48..50], 0xfedc, endian);
    std.mem.writeInt(u16, expected[50..52], 0x1234, endian);
    std.mem.writeInt(u32, expected[52..56], 0x74, endian);

    const serialized = std.mem.asBytes(&quad).*;
    try testing.expectEqualSlices(u8, &expected, &serialized);
    const restored = std.mem.bytesToValue(QuadInstance, &serialized);
    try testing.expectEqual(quad, restored);
    try testing.expectEqualSlices(u8, &serialized, std.mem.asBytes(&restored));
}
