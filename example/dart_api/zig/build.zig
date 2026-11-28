const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const c_import = b.addTranslateC(.{
        .root_source_file = b.path("include/dart_api_dl.h"),
        .target = target,
        .optimize = optimize,
        .link_libc = true,
    });
    c_import.addIncludePath(b.path("include"));

    const root_module = b.createModule(.{
        .root_source_file = b.path("src/lib.zig"),
        .target = target,
        .optimize = optimize,
        .link_libc = true,
        .pic = true,
        .imports = &.{
            .{ .name = "c", .module = c_import.createModule() },
        },
    });

    root_module.addIncludePath(b.path("include"));

    root_module.addCSourceFile(.{
        .file = b.path("include/dart_api_dl.c"),
        .flags = &.{"-fPIC"},
    });

    const dynamic_lib = b.addLibrary(.{
        .name = "dart_api",
        .linkage = .dynamic,
        .root_module = root_module,
    });

    b.installArtifact(dynamic_lib);

    const static_lib = b.addLibrary(.{
        .name = "dart_api",
        .linkage = .static,
        .root_module = root_module,
    });

    b.installArtifact(static_lib);
}
