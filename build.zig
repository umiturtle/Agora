const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    // Leave stripping at Zig's default rather than forcing -fno-strip on wasm32.
    const strip: ?bool = if (optimize == .small or optimize == .fast) true else null;
    // Keep Windows' default unwind tables for structured exception handling.
    const unwind_tables: ?std.lang.UnwindTables = if (optimize == .small and target.result.os.tag != .windows) .none else null;

    // Pure generic UI core: std/builtin only, no libc, no SDL3.
    const core_mod = b.addModule("agora_core", .{
        .root_source_file = b.path("src/core/root.zig"),
        .target = target,
        .optimize = optimize,
        .strip = strip,
        .unwind_tables = unwind_tables,
        .link_libc = false,
    });

    // Public library facade re-exporting the core.
    const agora_mod = b.addModule("agora", .{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
        .strip = strip,
        .unwind_tables = unwind_tables,
        .link_libc = false,
        .imports = &.{
            .{ .name = "agora_core", .module = core_mod },
        },
    });

    const test_step = b.step("test", "Run agora_core and agora unit tests");
    const core_tests = b.addTest(.{ .root_module = core_mod });
    test_step.dependOn(&b.addRunArtifact(core_tests).step);
    const agora_tests = b.addTest(.{ .root_module = agora_mod });
    test_step.dependOn(&b.addRunArtifact(agora_tests).step);

    const bench_mod = b.createModule(.{
        .root_source_file = b.path("src/bench_main.zig"),
        .target = target,
        .optimize = optimize,
        .strip = strip,
        .unwind_tables = unwind_tables,
        .link_libc = false,
        .imports = &.{
            .{ .name = "agora_core", .module = core_mod },
        },
    });
    const bench_exe = b.addExecutable(.{ .name = "agora-bench", .root_module = bench_mod });
    const bench_step = b.step("bench", "Run 120Hz zero-alloc steady-state benchmark");
    bench_step.dependOn(&b.addRunArtifact(bench_exe).step);
}
