import 'package:code_assets/code_assets.dart';

extension CodeConfigMapping on CodeConfig {
  LinkMode get linkMode {
    return switch (linkModePreference) {
      LinkModePreference.dynamic ||
      LinkModePreference.preferDynamic => DynamicLoadingBundled(),
      LinkModePreference.static ||
      LinkModePreference.preferStatic => StaticLinking(),
      _ => throw UnsupportedError(
        'Unsupported link mode: $linkModePreference.',
      ),
    };
  }

  /// Zig `(arch, os, abi)` target triple for this config, or `null` if the
  /// target platform is not supported by `native_toolchain_zig`.
  (String, String, String?)? get tryTargetTriple {
    return tryMapOsAndArch(
      targetOS,
      targetArchitecture,
      targetOS == OS.iOS ? iOS.targetSdk : null,
    );
  }

  /// Zig `(arch, os, abi)` target triple for this config.
  ///
  /// Throws [UnsupportedError] if the target platform is not supported.
  (String, String, String?) get targetTriple {
    return mapOsAndArch(
      targetOS,
      targetArchitecture,
      targetOS == OS.iOS ? iOS.targetSdk : null,
    );
  }
}

/// Maps Dart's [os], [arch], and optional [iOSTarget] to a Zig
/// `(arch, os, abi)` tuple, or returns `null` when unsupported.
(String, String, String?)? tryMapOsAndArch(
  OS os,
  Architecture arch, [
  IOSSdk? iOSTarget,
]) {
  return switch ((os, arch)) {
    // Android
    (OS.android, Architecture.arm64) => ('aarch64', 'linux', 'android'),
    (OS.android, Architecture.arm) => ('arm', 'linux', 'androideabi'),
    (OS.android, Architecture.x64) => ('x86_64', 'linux', 'android'),
    (OS.android, Architecture.ia32) => ('x86', 'linux', 'android'),
    (OS.android, Architecture.riscv64) => ('riscv64', 'linux', 'android'),

    // iOS
    (OS.iOS, Architecture.arm64) => switch (iOSTarget) {
      IOSSdk.iPhoneOS || null => ('aarch64', 'ios', null),
      IOSSdk.iPhoneSimulator => ('aarch64', 'ios', 'simulator'),
      _ => null,
    },
    (OS.iOS, Architecture.x64) => switch (iOSTarget) {
      IOSSdk.iPhoneSimulator || null => ('x86_64', 'ios', 'simulator'),
      _ => null,
    },

    // Windows
    (OS.windows, Architecture.arm64) => ('aarch64', 'windows', 'gnu'),
    (OS.windows, Architecture.x64) => ('x86_64', 'windows', 'gnu'),
    (OS.windows, Architecture.ia32) => ('x86', 'windows', 'gnu'),

    // Linux
    (OS.linux, Architecture.arm64) => ('aarch64', 'linux', 'gnu'),
    (OS.linux, Architecture.x64) => ('x86_64', 'linux', 'gnu'),
    (OS.linux, Architecture.arm) => ('arm', 'linux', 'gnueabihf'),
    (OS.linux, Architecture.ia32) => ('x86', 'linux', 'gnu'),
    (OS.linux, Architecture.riscv32) => ('riscv32', 'linux', 'gnu'),
    (OS.linux, Architecture.riscv64) => ('riscv64', 'linux', 'gnu'),

    // macOS
    (OS.macOS, Architecture.arm64) => ('aarch64', 'macos', null),
    (OS.macOS, Architecture.x64) => ('x86_64', 'macos', null),

    (_, _) => null,
  };
}

/// Maps Dart's [os], [arch], and optional [iOSTarget] to a Zig
/// `(arch, os, abi)` tuple.
///
/// Throws [UnsupportedError] if the combination is not supported.
(String, String, String?) mapOsAndArch(
  OS os,
  Architecture arch, [
  IOSSdk? iOSTarget,
]) {
  (String, String, String?)? mapped = tryMapOsAndArch(os, arch, iOSTarget);

  if (mapped != null) {
    return mapped;
  }

  if (os == OS.iOS && iOSTarget != null) {
    throw UnsupportedError('Unsupported iOS target: $arch with $iOSTarget.');
  }

  throw UnsupportedError('Unsupported target: $os on $arch.');
}
