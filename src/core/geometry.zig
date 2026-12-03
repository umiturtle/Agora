//! Type-Safe Coordinate Spaces (`LogicalPx` vs `PhysicalPx`), DPI Scaling,
//! coordinate transforms, and packed color conversion.
//!
//! Enforces the coordinate-space contract:
//! - Logical coordinates are top-left-origin and independent of display density.
//! - Physical coordinates represent device pixels; coordinate conversion is explicit.
//! - Distinct logical and physical types prevent accidental unit mixing at compile time.

const std = @import("std");

pub const GeometryError = error{
    InvalidScaleFactor,
    InvalidDimension,
    InvalidCssColor,
};

/// Logical DPI-independent pixel value (`f64`, e.g. `800.0`).
pub const LogicalPx = struct {
    /// The value in logical DPI-independent pixels.
    v: f64,

    /// Wraps a raw value.
    pub inline fn init(val: f64) LogicalPx {
        return .{ .v = val };
    }

    /// Scales up and rounds to whole device pixels.
    pub fn toPhysical(self: LogicalPx, scale: ScaleFactor) PhysicalPx {
        return .{ .v = @intFromFloat(@round(self.v * scale.v)) };
    }
};

/// Raw hardware framebuffer pixel coordinate (`i32`, e.g. `1600` at 200% Windows DPI).
pub const PhysicalPx = struct {
    /// The value in device pixels.
    v: i32,

    /// Wraps a raw value.
    pub inline fn init(val: i32) PhysicalPx {
        return .{ .v = val };
    }

    /// Divides by the scale factor, back to logical DPI-independent pixels.
    pub fn toLogical(self: PhysicalPx, scale: ScaleFactor) LogicalPx {
        return .{ .v = @as(f64, @floatFromInt(self.v)) / scale.v };
    }
};

/// Validated positive finite HiDPI scale factor (`window.devicePixelRatio`, e.g. `1.0`, `2.0`).
pub const ScaleFactor = struct {
    /// The multiplier (`window.devicePixelRatio`).
    v: f64 = 1.0,

    /// The `1.0` factor of a non-HiDPI display.
    pub const standard: ScaleFactor = .{ .v = 1.0 };

    /// Validates that the factor is finite and positive.
    pub fn init(factor: f64) GeometryError!ScaleFactor {
        if (!std.math.isFinite(factor) or factor <= 0.0) return error.InvalidScaleFactor;
        return .{ .v = factor };
    }
};

/// A point in logical DPI-independent pixels, Y-down from the top-left corner. Multiply by a
/// `ScaleFactor` to reach device pixels.
pub const LogicalPoint = struct {
    /// X in logical DPI-independent pixels, from the left edge.
    x: LogicalPx,
    /// Y in logical DPI-independent pixels, from the top edge (Y-down, like the page).
    y: LogicalPx,

    /// Builds a point from two raw values.
    pub inline fn xy(x: f64, y: f64) LogicalPoint {
        return .{ .x = .init(x), .y = .init(y) };
    }

    /// Converts both axes to device pixels.
    pub fn toPhysical(self: LogicalPoint, scale: ScaleFactor) PhysicalPoint {
        return .{
            .x = self.x.toPhysical(scale),
            .y = self.y.toPhysical(scale),
        };
    }

    /// Converts between Top-Left Y-down (logical) and Bottom-Left Y-up (macOS Cocoa point).
    pub inline fn flipY(self: LogicalPoint, container_height: LogicalPx) LogicalPoint {
        return .{
            .x = self.x,
            .y = .init(container_height.v - self.y.v),
        };
    }
};

/// A point in **physical (device) pixels**, Y-down. This is what Win32 and X11 report, and what a
/// screenshot's pixel coordinates mean.
pub const PhysicalPoint = struct {
    /// X in device pixels.
    x: PhysicalPx,
    /// Y in device pixels.
    y: PhysicalPx,

    /// Builds a point from two raw values.
    pub inline fn xy(x: i32, y: i32) PhysicalPoint {
        return .{ .x = .init(x), .y = .init(y) };
    }

    /// Converts both axes to logical DPI-independent pixels.
    pub fn toLogical(self: PhysicalPoint, scale: ScaleFactor) LogicalPoint {
        return .{
            .x = self.x.toLogical(scale),
            .y = self.y.toLogical(scale),
        };
    }
};

/// Width/height in logical DPI-independent pixels; the same value has the same meaning at any
/// display scale.
pub const LogicalSize = struct {
    /// Width in logical DPI-independent pixels.
    width: LogicalPx,
    /// Height in logical DPI-independent pixels.
    height: LogicalPx,

    /// Builds a size from two raw values.
    pub inline fn wh(w: f64, h: f64) LogicalSize {
        return .{ .width = .init(w), .height = .init(h) };
    }

    /// Converts both axes to device pixels.
    pub fn toPhysical(self: LogicalSize, scale: ScaleFactor) PhysicalSize {
        return .{
            .width = self.width.toPhysical(scale),
            .height = self.height.toPhysical(scale),
        };
    }
};

/// Width/height in physical (device) pixels, as reported by the OS window manager.
pub const PhysicalSize = struct {
    /// Width in device pixels.
    width: PhysicalPx,
    /// Height in device pixels.
    height: PhysicalPx,

    /// Builds a size from two raw values.
    pub inline fn wh(w: i32, h: i32) PhysicalSize {
        return .{ .width = .init(w), .height = .init(h) };
    }

    /// Converts both axes to logical DPI-independent pixels.
    pub fn toLogical(self: PhysicalSize, scale: ScaleFactor) LogicalSize {
        return .{
            .width = self.width.toLogical(scale),
            .height = self.height.toLogical(scale),
        };
    }
};

/// A rectangle in logical pixels: origin is the top-left corner. `flipY` converts to and from the
/// Bottom-Left Y-up system AppKit uses (the mapping is its own inverse).
pub const LogicalRect = struct {
    /// Top-left corner in logical DPI-independent pixels.
    origin: LogicalPoint,
    /// Extent in logical DPI-independent pixels.
    size: LogicalSize,

    /// Builds a rect from four raw values.
    pub inline fn xywh(x: f64, y: f64, w: f64, h: f64) LogicalRect {
        return .{ .origin = .xy(x, y), .size = .wh(w, h) };
    }

    /// Involution mapping a rectangle between Top-Left Y-down (top-left-origin coordinates) and
    /// Bottom-Left Y-up (`NSRect` in macOS AppKit): `new_y = container_h - (y + rect_h)`.
    /// Applying `flipY` twice returns the exact original rectangle.
    pub inline fn flipY(self: LogicalRect, container_height: LogicalPx) LogicalRect {
        return .{
            .origin = .{
                .x = self.origin.x,
                .y = .init(container_height.v - self.origin.y.v - self.size.height.v),
            },
            .size = self.size,
        };
    }

    /// Converts the corner and the extent to device pixels.
    pub fn toPhysical(self: LogicalRect, scale: ScaleFactor) PhysicalRect {
        return .{
            .origin = self.origin.toPhysical(scale),
            .size = self.size.toPhysical(scale),
        };
    }
};

/// A rectangle in physical pixels, used for capture regions and hit testing.
pub const PhysicalRect = struct {
    /// Top-left corner in device pixels.
    origin: PhysicalPoint,
    /// Extent in device pixels.
    size: PhysicalSize,

    /// Clips each axis to the zero-based viewport of the given size.
    /// Nonpositive extents are empty on that axis; negative viewport dimensions count as zero.
    pub fn clampTo(self: PhysicalRect, bounds: PhysicalSize) PhysicalRect {
        const x = clampAxis(self.origin.x.v, self.size.width.v, bounds.width.v);
        const y = clampAxis(self.origin.y.v, self.size.height.v, bounds.height.v);
        return .{ .origin = .xy(x.start, y.start), .size = .wh(x.extent, y.extent) };
    }

    fn clampAxis(origin: i32, extent: i32, bound: i32) struct { start: i32, extent: i32 } {
        const limit = @max(bound, 0);
        const start = std.math.clamp(origin, 0, limit);
        // Widen before adding: the far edge may exceed i32 even though both inputs fit.
        const end: i32 = @intCast(std.math.clamp(@as(i64, origin) + @max(extent, 0), 0, limit));
        return .{ .start = start, .extent = end - start };
    }

    /// Converts the corner and the extent back to logical DPI-independent pixels.
    pub fn toLogical(self: PhysicalRect, scale: ScaleFactor) LogicalRect {
        return .{
            .origin = self.origin.toLogical(scale),
            .size = self.size.toLogical(scale),
        };
    }
};

/// Straight (unpremultiplied) sRGB color with 8-bit red, green, blue, and alpha channels.
pub const Color = packed struct(u32) {
    r: u8 = 0,
    g: u8 = 0,
    b: u8 = 0,
    a: u8 = 255,

    pub const transparent: Color = .{ .r = 0, .g = 0, .b = 0, .a = 0 };
    pub const black: Color = .{ .r = 0, .g = 0, .b = 0, .a = 255 };
    pub const white: Color = .{ .r = 255, .g = 255, .b = 255, .a = 255 };

    pub inline fn rgba(r: u8, g: u8, b: u8, a: u8) Color {
        return .{ .r = r, .g = g, .b = b, .a = a };
    }

    /// Parses hexadecimal color strings: `#RGB`, `#RGBA`, `#RRGGBB`, or `#RRGGBBAA` (leading `#` optional).
    pub fn parseCssHex(input: []const u8) GeometryError!Color {
        const hex = if (std.mem.startsWith(u8, input, "#")) input[1..] else input;
        return switch (hex.len) {
            3 => .{
                .r = (try nibble(hex[0])) * 17,
                .g = (try nibble(hex[1])) * 17,
                .b = (try nibble(hex[2])) * 17,
                .a = 255,
            },
            4 => .{
                .r = (try nibble(hex[0])) * 17,
                .g = (try nibble(hex[1])) * 17,
                .b = (try nibble(hex[2])) * 17,
                .a = (try nibble(hex[3])) * 17,
            },
            6 => .{
                .r = try byteHex(hex[0..2]),
                .g = try byteHex(hex[2..4]),
                .b = try byteHex(hex[4..6]),
                .a = 255,
            },
            8 => .{
                .r = try byteHex(hex[0..2]),
                .g = try byteHex(hex[2..4]),
                .b = try byteHex(hex[4..6]),
                .a = try byteHex(hex[6..8]),
            },
            else => error.InvalidCssColor,
        };
    }

    /// Converts Straight RGBA to exact rounded Premultiplied `[4]u8` in `[B, G, R, A]` byte order
    /// required by Cairo (`CAIRO_FORMAT_ARGB32` little-endian) and Win32 DWM / DirectComposition.
    pub inline fn toPremultipliedBgra(self: Color) [4]u8 {
        return .{
            premulChannel(self.b, self.a),
            premulChannel(self.g, self.a),
            premulChannel(self.r, self.a),
            self.a,
        };
    }

    /// Converts Straight RGBA to Premultiplied `[R, G, B, A]`.
    pub inline fn toPremultipliedRgba(self: Color) [4]u8 {
        return .{
            premulChannel(self.r, self.a),
            premulChannel(self.g, self.a),
            premulChannel(self.b, self.a),
            self.a,
        };
    }

    /// Packs premultiplied RGBA8 into little-endian channel order for GPU quad colors.
    pub fn toPremultipliedRgbaU32(self: Color) u32 {
        const channels = self.toPremultipliedRgba();
        return @as(u32, channels[0]) | (@as(u32, channels[1]) << 8) |
            (@as(u32, channels[2]) << 16) | (@as(u32, channels[3]) << 24);
    }

    /// Backwards-compatible name for hexadecimal color parsing.
    pub const parseHex = parseCssHex;

    inline fn premulChannel(c: u8, a: u8) u8 {
        return @intCast((@as(u16, c) * @as(u16, a) + 127) / 255);
    }

    inline fn nibble(ch: u8) GeometryError!u8 {
        return std.fmt.charToDigit(ch, 16) catch error.InvalidCssColor;
    }

    inline fn byteHex(pair: *const [2]u8) GeometryError!u8 {
        return (@as(u8, try nibble(pair[0])) << 4) | (try nibble(pair[1]));
    }
};

// ============================================================================
// Unit & Property Tests
// ============================================================================

test "Geometry: HiDPI scaling, macOS Y-axis flip involution, and color conversion" {
    try std.testing.expectError(error.InvalidScaleFactor, ScaleFactor.init(0.0));
    try std.testing.expectError(error.InvalidScaleFactor, ScaleFactor.init(-2.0));
    try std.testing.expectError(error.InvalidScaleFactor, ScaleFactor.init(std.math.nan(f64)));

    const retina = try ScaleFactor.init(2.0);
    const logical = LogicalSize.wh(1024, 768);
    const physical = logical.toPhysical(retina);
    try std.testing.expectEqual(@as(i32, 2048), physical.width.v);
    try std.testing.expectEqual(@as(i32, 1536), physical.height.v);

    const back = physical.toLogical(retina);
    try std.testing.expectEqual(@as(f64, 1024.0), back.width.v);
    try std.testing.expectEqual(@as(f64, 768.0), back.height.v);

    // Top-left window `(100, 50, 800x600)` on a `1080p` screen -> Cocoa bottom-left y = 1080 - 50 - 600 = 430
    const screen_h = LogicalPx.init(1080.0);
    const logical_rect = LogicalRect.xywh(100.0, 50.0, 800.0, 600.0);
    const cocoa_rect = logical_rect.flipY(screen_h);
    try std.testing.expectEqual(@as(f64, 430.0), cocoa_rect.origin.y.v);
    // Double flip must be an exact identity
    const roundtrip_rect = cocoa_rect.flipY(screen_h);
    try std.testing.expectEqual(logical_rect.origin.x.v, roundtrip_rect.origin.x.v);
    try std.testing.expectEqual(logical_rect.origin.y.v, roundtrip_rect.origin.y.v);

    // Hex parser + premultiplied BGRA accuracy
    try std.testing.expectEqual(Color.rgba(0x11, 0x22, 0x33, 0xff), try Color.parseCssHex("#123"));
    try std.testing.expectEqual(Color.rgba(0xaa, 0xbb, 0xcc, 0xdd), try Color.parseCssHex("#abcd"));
    try std.testing.expectEqual(Color.rgba(0x1e, 0x29, 0x3b, 0xff), try Color.parseCssHex("#1E293B"));
    const semi = try Color.parseCssHex("#ff800080");
    const bgra = semi.toPremultipliedBgra();
    try std.testing.expectEqual([4]u8{ 0, 64, 128, 128 }, bgra);
    try std.testing.expectEqual([4]u8{ 0, 0, 0, 0 }, Color.transparent.toPremultipliedBgra());
    try std.testing.expectEqual([4]u8{ 255, 255, 255, 255 }, Color.white.toPremultipliedBgra());
    try std.testing.expectError(error.InvalidCssColor, Color.parseCssHex("#12345"));
    try std.testing.expectError(error.InvalidCssColor, Color.parseCssHex("#zzzzzz"));

    // Little-endian GPU packing is R | (G << 8) | (B << 16) | (A << 24).
    try std.testing.expectEqual(@as(u32, 0x8000_4080), semi.toPremultipliedRgbaU32());
    try std.testing.expectEqual(@as(u32, 0x0000_0000), Color.transparent.toPremultipliedRgbaU32());
    try std.testing.expectEqual(@as(u32, 0xffff_ffff), Color.white.toPremultipliedRgbaU32());
    try std.testing.expectEqual(try Color.parseCssHex("#123"), try Color.parseHex("#123"));
}

test "LogicalRect rounds fractional HiDPI factors with signed coordinates" {
    const rect = LogicalRect.xywh(-2.0, 1.0, 3.0, 2.5);
    const cases = [_]struct { scale: f64, pixels: [4]i32 }{
        .{ .scale = 1.25, .pixels = .{ -3, 1, 4, 3 } },
        .{ .scale = 1.5, .pixels = .{ -3, 2, 5, 4 } },
        .{ .scale = 2.0, .pixels = .{ -4, 2, 6, 5 } },
        .{ .scale = 3.0, .pixels = .{ -6, 3, 9, 8 } },
    };
    for (cases) |case| {
        const scale = try ScaleFactor.init(case.scale);
        const actual = rect.toPhysical(scale);
        const px = case.pixels;
        try std.testing.expectEqual(PhysicalRect{ .origin = .xy(px[0], px[1]), .size = .wh(px[2], px[3]) }, actual);
        try std.testing.expectEqual(actual, actual.toLogical(scale).toPhysical(scale));
    }
}

test "PhysicalRect clamps zero, negative, and overflowing edges to the viewport" {
    const cases = [_]struct { rect: [4]i32, bounds: [2]i32 = .{ 20, 15 }, clipped: [4]i32 }{
        .{ .rect = .{ -5, -3, 12, 10 }, .clipped = .{ 0, 0, 7, 7 } },
        .{ .rect = .{ -5, -3, 5, 2 }, .clipped = .{ 0, 0, 0, 0 } },
        .{ .rect = .{ 17, 14, -9, 0 }, .clipped = .{ 17, 14, 0, 0 } },
        .{ .rect = .{ 16, 13, 8, 4 }, .clipped = .{ 16, 13, 4, 2 } },
        .{ .rect = .{ 27, 22, 5, 9 }, .clipped = .{ 20, 15, 0, 0 } },
        .{ .rect = .{ 10, -5, 20, 10 }, .bounds = .{ 0, -1 }, .clipped = .{ 0, 0, 0, 0 } },
        .{ .rect = .{ 10, 10, std.math.maxInt(i32), std.math.maxInt(i32) }, .clipped = .{ 10, 10, 10, 5 } },
    };
    for (cases) |case| {
        const r = case.rect;
        const bounds = PhysicalSize.wh(case.bounds[0], case.bounds[1]);
        const rect: PhysicalRect = .{ .origin = .xy(r[0], r[1]), .size = .wh(r[2], r[3]) };
        const clipped = rect.clampTo(bounds);
        const want = case.clipped;
        try std.testing.expectEqual(PhysicalRect{ .origin = .xy(want[0], want[1]), .size = .wh(want[2], want[3]) }, clipped);
        try std.testing.expectEqual(clipped, clipped.clampTo(bounds));
    }
}

test "Color.parseHex rejects invalid lengths, prefixes, and digits" {
    const invalid = [_][]const u8{
        "",     "#",      "#1",   "12",    "#12345", "1234567",  "#123456789",
        "##12", "0x1234", "#12g", "#123g", "11223z", "1122334Z", "#12\x00",
        "123 ", " 12345",
    };
    for (invalid) |input| try std.testing.expectError(error.InvalidCssColor, Color.parseHex(input));
}

test "Color RGBA8 packing rounds every channel at edge alpha values" {
    for ([_]u8{ 0, 127, 128, 255 }) |alpha| {
        const coverage = @as(f64, @floatFromInt(alpha)) / 255.0;
        for (0..256) |value| {
            const r: u8 = @intCast(value);
            const color = Color.rgba(r, 255 - r, r ^ 0x55, alpha);
            var expected = [4]u8{ 0, 0, 0, alpha };
            // Independent nearest-integer reference; packing must keep RGBA in little-endian byte order.
            for ([_]u8{ color.r, color.g, color.b }, expected[0..3]) |channel, *out| {
                out.* = @intFromFloat(@round(@as(f64, @floatFromInt(channel)) * coverage));
            }
            try std.testing.expectEqual(std.mem.readInt(u32, &expected, .little), color.toPremultipliedRgbaU32());
        }
    }
}
