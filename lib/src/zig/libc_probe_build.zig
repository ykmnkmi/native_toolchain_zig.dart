//! Build-wrapper template used to compile a libc probe with the selected module.
//! The Dart launcher appends `project_build`, `selected_root`, and `zig_dir`
//! declarations.
const std = @import("std");

fn runProjectBuild(b: *std.Build) !void {
    if (comptime @hasDecl(std.Build, "runBuild")) {
        try b.runBuild(project_build);
    } else {
        b.runPackageScript(project_build);
    }
}

fn resolveLazyPath(b: *std.Build, lazy_path: std.Build.LazyPath) !?[]const u8 {
    switch (lazy_path) {
        .src_path, .cwd_relative => {},
        else => return null,
    }
    if (comptime @hasDecl(std.Build.LazyPath, "getPath")) {
        return try std.fs.path.resolve(b.allocator, &.{lazy_path.getPath(b)});
    }
    return switch (lazy_path) {
        .src_path => |sp| blk: {
            const joined = try sp.owner.root.joinString(b.allocator, sp.sub_path);
            if (std.fs.path.isAbsolute(joined)) {
                break :blk try std.fs.path.resolve(b.allocator, &.{joined});
            }
            break :blk try std.fs.path.resolve(b.allocator, &.{ zig_dir, joined });
        },
        .cwd_relative => |rel| if (std.fs.path.isAbsolute(rel))
            try std.fs.path.resolve(b.allocator, &.{rel})
        else
            try std.fs.path.resolve(b.allocator, &.{ zig_dir, rel }),
        else => null,
    };
}

pub fn build(b: *std.Build) !void {
    try runProjectBuild(b);

    var pending: std.ArrayList(*std.Build.Step) = .empty;
    var visited = std.AutoHashMap(*std.Build.Step, void).init(b.allocator);
    var modules = std.AutoHashMap(*std.Build.Module, void).init(b.allocator);
    for (b.top_level_steps.values()) |top| {
        try pending.append(b.allocator, &top.step);
    }
    while (pending.pop()) |step| {
        const entry = try visited.getOrPut(step);
        if (entry.found_existing) continue;
        try pending.appendSlice(b.allocator, step.dependencies.items);
        if (step.cast(std.Build.Step.Compile)) |compile| {
            const module = compile.root_module;
            const source = module.root_source_file orelse continue;
            const resolved = (try resolveLazyPath(b, source)) orelse continue;
            if (std.mem.eql(u8, resolved, selected_root)) {
                try modules.put(module, {});
            }
        }
    }
    if (modules.count() == 0) {
        std.debug.panic("No build artifact matches {s}; pass --link-libc or --no-link-libc explicitly", .{selected_root});
    }

    const check = b.step("zigchain-libc-probe", "Check libc at compile time");
    const files = b.addWriteFiles();
    // Return the comptime result as a recognizable compiler diagnostic. The
    // launcher consumes this expected failure, so no target binary is run.
    const probe_source = files.add("libc_probe.zig",
        \\comptime {
        \\    @compileError("ZIGCHAIN_LINK_LIBC=" ++ if (@import("builtin").link_libc) "true" else "false");
        \\}
    );
    var iterator = modules.keyIterator();
    var index: usize = 0;
    while (iterator.next()) |original| : (index += 1) {
        // Copy the configured module, including its imports and linker settings.
        // Replace only the source and clear the graph cache for the new root.
        const probe = try b.allocator.create(std.Build.Module);
        probe.* = original.*.*;
        probe.root_source_file = probe_source;
        probe.cached_graph = .{ .modules = &.{}, .names = &.{} };
        const object = b.addObject(.{
            .name = b.fmt("zigchain-libc-probe-{d}", .{index}),
            .root_module = probe,
        });
        check.dependOn(&object.step);
    }

    const resolve_imports = b.step(
        "zigchain-resolve-imports",
        "Resolve imported Zig modules for bindings generation",
    );
    var seen_imports = std.StringHashMap(void).init(b.allocator);
    var manifest_contents: std.ArrayList(u8) = .empty;
    var import_modules_iter = modules.keyIterator();
    while (import_modules_iter.next()) |original| {
        const mod = original.*;
        for (mod.import_table.keys(), mod.import_table.values()) |import_name, imported_mod| {
            if (seen_imports.contains(import_name)) continue;
            const source_file = imported_mod.root_source_file orelse continue;
            try seen_imports.put(import_name, {});

            if (try resolveLazyPath(b, source_file)) |resolved_path| {
                try manifest_contents.appendSlice(b.allocator, import_name);
                try manifest_contents.append(b.allocator, '\t');
                try manifest_contents.appendSlice(b.allocator, resolved_path);
                try manifest_contents.append(b.allocator, '\n');
            } else {
                const installed_name = b.fmt("{s}.zig", .{import_name});
                const install = b.addInstallFile(source_file, installed_name);
                resolve_imports.dependOn(&install.step);

                try manifest_contents.appendSlice(b.allocator, import_name);
                try manifest_contents.appendSlice(b.allocator, "\t@installed/");
                try manifest_contents.appendSlice(b.allocator, installed_name);
                try manifest_contents.append(b.allocator, '\n');
            }
        }
    }

    const manifest_files = b.addWriteFiles();
    const manifest_file = manifest_files.add("manifest.txt", manifest_contents.items);
    const install_manifest = b.addInstallFile(manifest_file, "manifest.txt");
    resolve_imports.dependOn(&install_manifest.step);
}
