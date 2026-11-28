//! Small stdlib compatibility wrappers shared across Zig 0.15, 0.16, and 0.17.
const std = @import("std");
const Allocator = std.mem.Allocator;

pub fn parseZigAst(
    allocator: Allocator,
    source: [:0]const u8,
) Allocator.Error!std.zig.Ast {
    if (comptime @hasDecl(std.zig.Ast, "ParseOptions")) {
        return std.zig.Ast.parse(allocator, source, .{ .mode = .zig });
    }
    return std.zig.Ast.parse(allocator, source, .zig);
}

pub fn dupeZ(
    allocator: Allocator,
    comptime T: type,
    slice: []const T,
) Allocator.Error![:0]T {
    if (comptime @hasDecl(Allocator, "dupeZ")) {
        return allocator.dupeZ(T, slice);
    }
    return allocator.dupeSentinel(T, slice, 0);
}

pub fn indexOf(
    comptime T: type,
    haystack: []const T,
    needle: []const T,
) ?usize {
    if (comptime @hasDecl(std.mem, "indexOf")) {
        return std.mem.indexOf(T, haystack, needle);
    }
    return std.mem.find(T, haystack, needle);
}

pub fn indexOfScalar(
    comptime T: type,
    slice: []const T,
    value: T,
) ?usize {
    if (comptime @hasDecl(std.mem, "indexOfScalar")) {
        return std.mem.indexOfScalar(T, slice, value);
    }
    return std.mem.findScalar(T, slice, value);
}

pub fn indexOfScalarPos(
    comptime T: type,
    slice: []const T,
    start_index: usize,
    value: T,
) ?usize {
    if (comptime @hasDecl(std.mem, "indexOfScalarPos")) {
        return std.mem.indexOfScalarPos(T, slice, start_index, value);
    }
    return std.mem.findScalarPos(T, slice, start_index, value);
}

pub fn lastIndexOfScalar(
    comptime T: type,
    slice: []const T,
    value: T,
) ?usize {
    if (comptime @hasDecl(std.mem, "lastIndexOfScalar")) {
        return std.mem.lastIndexOfScalar(T, slice, value);
    }
    return std.mem.findScalarLast(T, slice, value);
}

pub fn trimStart(
    comptime T: type,
    slice: []const T,
    values_to_strip: []const T,
) []const T {
    if (comptime @hasDecl(std.mem, "trimStart")) {
        return std.mem.trimStart(T, slice, values_to_strip);
    }
    return std.mem.trimLeft(T, slice, values_to_strip);
}

pub fn trimEnd(
    comptime T: type,
    slice: []const T,
    values_to_strip: []const T,
) []const T {
    if (comptime @hasDecl(std.mem, "trimEnd")) {
        return std.mem.trimEnd(T, slice, values_to_strip);
    }
    return std.mem.trimRight(T, slice, values_to_strip);
}
