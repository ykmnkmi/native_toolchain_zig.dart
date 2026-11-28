import 'package:code_assets/code_assets.dart';
import 'package:hooks/hooks.dart';
import 'package:native_toolchain_zig/src/code_config_mapping.dart';

/// Zig build optimization levels.
enum Optimization {
  /// Debug mode with safety checks and debug info.
  debug('Debug'),

  /// Release mode with safety checks enabled.
  releaseSafe('ReleaseSafe'),

  /// Release mode optimized for runtime performance.
  releaseFast('ReleaseFast'),

  /// Release mode optimized for binary size.
  releaseSmall('ReleaseSmall');

  new(this.name);

  /// The option value passed to Zig, such as `ReleaseSafe`.
  final String name;
}

/// Represents a Zig cross-compilation target.
///
/// Maps between Dart's [OS]/[Architecture] and Zig's target triple format.
final class Target {
  /// Creates a [Target] from Dart's [BuildConfig].
  ///
  /// Throws [UnsupportedError] if the platform is not supported.
  factory fromBuildConfig(BuildConfig buildConfig) {
    var (archStr, osStr, abiStr) = buildConfig.code.targetTriple;
    return Target(
      arch: archStr,
      os: osStr,
      abi: abiStr,
      linkMode: buildConfig.code.linkMode,
    );
  }

  /// Creates a [Target] from Dart's [OS] and [Architecture].
  ///
  /// Throws [UnsupportedError] if the platform is not supported.
  factory from(
    Architecture arch,
    OS os,
    LinkMode linkMode, {
    IOSSdk? iOSTarget,
  }) {
    var (archStr, osStr, abiStr) = mapOsAndArch(os, arch, iOSTarget);
    return Target(arch: archStr, os: osStr, abi: abiStr, linkMode: linkMode);
  }

  /// Creates a [Target] from Dart's [OS] and [Architecture], or returns `null`
  /// if the platform is not supported.
  static Target? tryFrom(
    Architecture arch,
    OS os,
    LinkMode linkMode, {
    IOSSdk? iOSTarget,
  }) {
    (String, String, String?)? mapped = tryMapOsAndArch(os, arch, iOSTarget);
    if (mapped == null) {
      return null;
    }

    var (archStr, osStr, abiStr) = mapped;
    return Target(arch: archStr, os: osStr, abi: abiStr, linkMode: linkMode);
  }

  /// Creates a [Target] with explicit components.
  const new({
    required this.arch,
    required this.os,
    this.abi,
    required this.linkMode,
  });

  /// The architecture (e.g., 'aarch64', 'x86_64').
  final String arch;

  /// The operating system (e.g., 'linux', 'macos', 'windows').
  final String os;

  /// The ABI (e.g., 'android', 'gnu', 'musl'). May be null.
  final String? abi;

  /// The native linkage mode requested by the Dart build configuration.
  final LinkMode linkMode;

  /// The library file prefix for this target ('lib' or '').
  String get libraryPrefix {
    return switch (os) {
      'windows' => '',
      _ => 'lib',
    };
  }

  /// The library file extension for this target and [linkMode].
  String get libraryExtension {
    return switch (linkMode) {
      StaticLinking() => switch (os) {
        'windows' => '.lib',
        _ => '.a',
      },
      _ => switch (os) {
        'windows' => '.dll',
        'macos' || 'ios' => '.dylib',
        _ => '.so',
      },
    };
  }

  /// The full target triple string for Zig.
  ///
  /// Examples: `x86_64-linux-gnu`, `aarch64-macos`, `x86_64-windows-gnu`
  String get triple {
    return abi == null ? '$arch-$os' : '$arch-$os-$abi';
  }

  /// Returns the expected library file name for this target and [linkMode].
  String libraryFileName(String name) {
    return '$libraryPrefix$name$libraryExtension';
  }
}
