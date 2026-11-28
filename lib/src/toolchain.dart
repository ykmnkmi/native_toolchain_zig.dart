import 'dart:convert';
import 'dart:io';

import 'package:hooks/hooks.dart';
import 'package:logging/logging.dart';
import 'package:native_toolchain_zig/src/zon_parser.dart';
import 'package:path/path.dart' as path;

/// Callback signature matching [Process.run], injectable for tests.
typedef ProcessRunner = Future<ProcessResult> Function(
  String executable,
  List<String> arguments, {
  String? workingDirectory,
  Map<String, String>? environment,
});

/// Compatibility status of an installed Zig version with this package.
enum ZigVersionCompatibility {
  /// Within the CI-tested compatibility range (Zig 0.15.2 through 0.17.x).
  supported,

  /// Older than the minimum supported Zig version (0.15.2).
  tooOld,

  /// Newer than the tested Zig minor series (0.18.0+).
  untested,
}

/// Parsed semantic version of a Zig toolchain installation.
final class ZigVersion implements Comparable<ZigVersion> {
  /// Creates a [ZigVersion].
  const new({
    required this.major,
    required this.minor,
    required this.patch,
    required this.raw,
    this.preRelease,
  });

  /// Minimum Zig version supported by this package.
  static const ZigVersion minimumSupported = ZigVersion(
    major: 0,
    minor: 15,
    patch: 2,
    raw: '0.15.2',
  );

  /// Highest tested minor version in the 0.x release series.
  static const int maximumTestedZeroMinor = 17;

  /// Parses a Zig version string such as `0.15.2`, `0.16.0`, or
  /// `0.17.0-dev.1234+abcdef`, returning `null` if malformed.
  static ZigVersion? tryParse(String raw) {
    String trimmed = raw.trim();
    RegExpMatch? match = RegExp(
      r'^(\d+)\.(\d+)\.(\d+)(?:-([0-9A-Za-z.-]+))?(?:\+[0-9A-Za-z.-]+)?$',
    ).firstMatch(trimmed);

    if (match == null) {
      return null;
    }

    int? major = int.tryParse(match.group(1)!);
    int? minor = int.tryParse(match.group(2)!);
    int? patch = int.tryParse(match.group(3)!);

    if (major == null || minor == null || patch == null) {
      return null;
    }

    return ZigVersion(
      major: major,
      minor: minor,
      patch: patch,
      preRelease: match.group(4),
      raw: trimmed,
    );
  }

  /// Major version number.
  final int major;

  /// Minor version number.
  final int minor;

  /// Patch version number.
  final int patch;

  /// Optional pre-release tag (e.g., `dev.1234`), without leading `-`.
  final String? preRelease;

  /// Original raw version string reported by Zig.
  final String raw;

  /// Returns `true` if this version's `major.minor.patch` is at least
  /// `[minMajor].[minMinor].[minPatch]`.
  bool isAtLeast(int minMajor, int minMinor, int minPatch) {
    if (major != minMajor) {
      return major > minMajor;
    }

    if (minor != minMinor) {
      return minor > minMinor;
    }

    return patch >= minPatch;
  }

  /// Compatibility status relative to the CI-tested Zig versions.
  ZigVersionCompatibility get compatibility {
    if (compareTo(minimumSupported) < 0) {
      return ZigVersionCompatibility.tooOld;
    }

    if (major > 0 || minor > maximumTestedZeroMinor) {
      return ZigVersionCompatibility.untested;
    }

    return ZigVersionCompatibility.supported;
  }

  @override
  int compareTo(ZigVersion other) {
    int majorDiff = major.compareTo(other.major);
    if (majorDiff != 0) {
      return majorDiff;
    }

    int minorDiff = minor.compareTo(other.minor);
    if (minorDiff != 0) {
      return minorDiff;
    }

    int patchDiff = patch.compareTo(other.patch);
    if (patchDiff != 0) {
      return patchDiff;
    }

    String? thisPre = preRelease;
    String? otherPre = other.preRelease;

    if (thisPre == null && otherPre == null) {
      return 0;
    }

    if (thisPre == null) {
      return 1;
    }

    if (otherPre == null) {
      return -1;
    }

    return thisPre.compareTo(otherPre);
  }

  @override
  bool operator ==(Object other) {
    return other is ZigVersion &&
        major == other.major &&
        minor == other.minor &&
        patch == other.patch &&
        preRelease == other.preRelease;
  }

  @override
  int get hashCode => Object.hash(major, minor, patch, preRelease);

  @override
  String toString() => raw;
}

/// Resolved metadata for a discovered Zig installation.
final class ZigInstallation {
  /// Creates a [ZigInstallation].
  const new({
    required this.executable,
    required this.rawVersion,
    this.executableUri,
    this.version,
    this.libDir,
    this.stdDir,
    this.globalCacheDir,
    this.hostTarget,
  });

  /// Executable command or path used to invoke Zig.
  final String executable;

  /// Resolved absolute file URI of `zig`, when reported by `zig env` or
  /// provided as an absolute path.
  final Uri? executableUri;

  /// Raw version string reported by Zig (e.g., `0.17.1`).
  final String rawVersion;

  /// Parsed semantic version, or `null` if [rawVersion] could not be parsed.
  final ZigVersion? version;

  /// Zig library directory (`lib_dir`) reported by `zig env`, if available.
  final String? libDir;

  /// Zig standard library directory (`std_dir`) reported by `zig env`, if
  /// available.
  final String? stdDir;

  /// Zig global cache directory (`global_cache_dir`) reported by `zig env`, if
  /// available.
  final String? globalCacheDir;

  /// Host target triple (`target`) reported by `zig env`, if available.
  final String? hostTarget;

  /// Compatibility status of this installation's [version], if parsed.
  ZigVersionCompatibility? get compatibility => version?.compatibility;
}

/// Discovers and probes a Zig toolchain installation.
///
/// Designed to be shared across build hooks, binding generation, CLI tooling,
/// and doctor hooks with injectable process execution for unit tests.
final class ZigToolchainResolver {
  /// Creates a [ZigToolchainResolver].
  const new({
    this.executable = 'zig',
    this.runProcess = Process.run,
    this.environment,
  });

  /// Executable name or path to probe (defaults to `zig` on `PATH`).
  final String executable;

  /// Process runner used to invoke Zig, injectable for tests.
  final ProcessRunner runProcess;

  /// Optional environment passed to spawned Zig processes.
  final Map<String, String>? environment;

  /// Resolves the Zig installation, or returns `null` if Zig is not available.
  ///
  /// Prefers `zig env` (single subprocess returning executable path, version,
  /// and directories in ZON on Zig 0.14+, or JSON on older releases) and falls
  /// back to `zig version` if `zig env` fails or returns unexpected output.
  Future<ZigInstallation?> resolve() async {
    ProcessResult envResult;
    try {
      envResult = await runProcess(executable, const <String>[
        'env',
      ], environment: environment);
    } on ProcessException {
      return null;
    }

    if (envResult.exitCode == 0) {
      ZigInstallation? parsed = _parseZigEnv(
        '${envResult.stdout}',
        fallbackExecutable: executable,
      );
      if (parsed != null) {
        return parsed;
      }
    }

    ProcessResult versionResult;
    try {
      versionResult = await runProcess(executable, const <String>[
        'version',
      ], environment: environment);
    } on ProcessException {
      return null;
    }

    if (versionResult.exitCode != 0) {
      return null;
    }

    String rawVersion = '${versionResult.stdout}'.trim();
    if (rawVersion.isEmpty) {
      return null;
    }

    return ZigInstallation(
      executable: executable,
      executableUri: _tryAbsoluteFileUri(executable),
      rawVersion: rawVersion,
      version: ZigVersion.tryParse(rawVersion),
    );
  }

  /// Resolves Zig or throws [BuildError] if it is not installed.
  Future<ZigInstallation> resolveOrThrow({Logger? logger}) async {
    ZigInstallation? installation = await resolve();

    if (installation == null) {
      throw BuildError(
        message:
            'Zig is not installed or not in PATH.\n'
            'Install Zig from https://ziglang.org/download/',
      );
    }

    logger?.info('Using Zig ${installation.rawVersion}');

    if (installation.executableUri != null) {
      logger?.fine('  executable: ${installation.executable}');
    }

    return installation;
  }

  /// Runs a Zig subcommand using [runProcess].
  Future<ProcessResult> run(
    List<String> arguments, {
    String? executableOverride,
    String? workingDirectory,
    Map<String, String>? environment,
    Logger? logger,
  }) async {
    String binary = executableOverride ?? executable;
    logger?.fine('$binary ${arguments.join(' ')}');

    if (workingDirectory != null) {
      logger?.finer('  cwd: $workingDirectory');
    }

    return await runProcess(
      binary,
      arguments,
      workingDirectory: workingDirectory,
      environment: environment ?? this.environment,
    );
  }
}

ZigInstallation? _parseZigEnv(
  String rawOutput, {
  required String fallbackExecutable,
}) {
  String trimmed = rawOutput.trim();
  if (trimmed.isEmpty) {
    return null;
  }

  Object? decoded;
  try {
    if (trimmed.startsWith('.{')) {
      decoded = parseZon(trimmed);
    } else if (trimmed.startsWith('{')) {
      decoded = jsonDecode(trimmed);
    } else {
      return null;
    }
  } on FormatException {
    return null;
  }

  if (decoded is! Map<String, Object?>) {
    return null;
  }

  Object? versionField = decoded['version'];
  if (versionField is! String || versionField.trim().isEmpty) {
    return null;
  }

  String rawVersion = versionField.trim();
  String? zigExe = _nonEmptyString(decoded['zig_exe']);
  String resolvedExecutable = zigExe ?? fallbackExecutable;

  return ZigInstallation(
    executable: resolvedExecutable,
    executableUri: _tryAbsoluteFileUri(resolvedExecutable),
    rawVersion: rawVersion,
    version: ZigVersion.tryParse(rawVersion),
    libDir: _nonEmptyString(decoded['lib_dir']),
    stdDir: _nonEmptyString(decoded['std_dir']),
    globalCacheDir: _nonEmptyString(decoded['global_cache_dir']),
    hostTarget: _nonEmptyString(decoded['target']),
  );
}

String? _nonEmptyString(Object? value) {
  if (value is! String) {
    return null;
  }

  String trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

Uri? _tryAbsoluteFileUri(String filePath) {
  if (path.isAbsolute(filePath)) {
    return Uri.file(filePath);
  }

  if (path.windows.isAbsolute(filePath)) {
    return Uri.file(filePath, windows: true);
  }

  return null;
}
