## 0.4.0

### Breaking changes

- Raise minimum Dart SDK constraint to `^3.14.0` and `code_assets` to `^2.2.0`.

### Changes

- Support Zig 0.17.1 alongside Zig 0.15.2 and 0.16.0:
  - Pass `ZIG_GLOBAL_CACHE_DIR` via environment instead of the removed
    `--global-cache-dir` flag.
  - Add Zig 0.17 stdlib compatibility shims to the bindings extractor.
  - Resolve `b.addTranslateC` and build-graph module imports (`@import("c")`)
    during binding generation.
  - Migrate the `cimport` and `dart_api` examples to `b.addTranslateC` and use
    `NativeCallable.isolateLocal` for synchronous callbacks.
- Fix static library filenames and extensions in `Target` (`.lib` on Windows,
  `.a` on Unix for `StaticLinking`).
- Expand supported target triples in `Target` (Android `riscv64`, Linux
  `ia32`/`riscv32`/`riscv64`, Windows `arm64`/`ia32`, and iOS `x64` simulator).
- Track Zig source directories themselves in `build.zig.zon` dependencies and
  remove the `native_toolchain_zig` package-name skip in `ZigBuilder`.
- Resolve the Zig toolchain via a single `zig env` invocation instead of
  repeated `zig version` calls.
- Fix a `LazyPath.getPath` panic on generated build paths in the libc probe on
  Zig 0.15 and 0.16.
- Exclude local build outputs (`zig-out/`, `.zig-cache/`, etc.) in `.pubignore`.
- Bump `test` dev dependency to `^1.33.0`.

## 0.3.0

### Breaking changes

Generated bindings can differ from 0.2.x in type selection, callback signatures,
and array layouts. Packed structs and ambiguous type matches now fail generation.

### Changes

- Prefer exact ABI type names and reject ambiguous suffix matches.
- Reject Zig packed structs rather than emit incompatible Dart layouts.
- Include sentinel storage in array dimensions, including nested arrays.
- Translate multiple C includes on the same source line correctly.
- Prevent generated files and nested Zig caches from retriggering watch mode.
- Detect libc header support for C imports with a Zig comptime check using the
  selected build module's configuration, with CLI and Dart API overrides.
- Stop tracking generated `.zigchain_cimport` intermediate files.
- Add `@cImport` bindings support, including local header discovery and resolution
  of translated C types used by exported Zig declarations.
- Add `--target` and `--sysroot` CLI options and matching `ZigBindingsOptions`
  fields for target-specific C translation.
- Support C function pointer callbacks, including callbacks returning `void`.
- Fix fixed-size array field emission and support multidimensional arrays.
- Reject unsupported callback calling conventions and packed struct bit layouts
  with explicit errors.
- Add the cImport stress example covering nested headers, structs, unions,
  arrays, pointer chains, and callable/listener callbacks.
- Split the Dart generator and Zig extractor into focused modules and expand
  generator API documentation.
- Make the Zig test fixtures compatible with Zig 0.15 and 0.16, and run CI on
  Zig 0.15.2 and 0.16.0.

## 0.2.0

- Add a Zig source generator that emits Dart `@Native` FFI bindings from
  exported Zig declarations.
- Add a `dart run native_toolchain_zig:zig bindings` CLI with optional watch
  mode.
- Bundle a Zig metadata dumper used by the generator instead of relying on
  Zig's currently unavailable header emission.
- Bump SDK version to 3.13.0.
- Bump dependencies.

## 0.1.1

- Fix `FormatException: Positive input exceeds the limit of integer` when
  parsing `.fingerprint` in `build.zig.zon`.

## 0.1.0

- Initial version.
