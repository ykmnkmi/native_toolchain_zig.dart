import 'dart:io';

import 'package:hooks/hooks.dart';
import 'package:logging/logging.dart';
import 'package:native_toolchain_zig/src/toolchain.dart';
import 'package:path/path.dart' as path;

const ZigToolchainResolver _defaultResolver = ZigToolchainResolver();

/// Checks if Zig is installed and available in PATH.
Future<bool> isInstalled({ZigToolchainResolver? resolver}) async {
  return await (resolver ?? _defaultResolver).resolve() != null;
}

/// Returns the installed Zig version, or `null` if not installed.
Future<String?> version({ZigToolchainResolver? resolver}) async {
  return (await (resolver ?? _defaultResolver).resolve())?.rawVersion;
}

/// Validates that Zig is installed.
///
/// Throws [BuildError] if Zig is not found.
Future<void> ensureInstalled({
  Logger? logger,
  ZigToolchainResolver? resolver,
}) async {
  await (resolver ?? _defaultResolver).resolveOrThrow(logger: logger);
}

/// Checks if a directory contains a Zig project (has `build.zig`).
bool isZigProject(String directory) {
  return Directory(directory).existsSync() &&
      File(path.join(directory, 'build.zig')).existsSync();
}

/// Lists all `.zig` source files in a directory recursively.
Iterable<File> listZigFiles(String directory) sync* {
  Directory dir = Directory(directory);

  if (!dir.existsSync()) {
    return;
  }

  for (FileSystemEntity entity in dir.listSync(recursive: true)) {
    if (entity is File && entity.path.endsWith('.zig')) {
      yield entity;
    }
  }
}

/// Runs a Zig command and returns the result.
Future<ProcessResult> run(
  List<String> arguments, {
  String? executable,
  String? workingDirectory,
  Map<String, String>? environment,
  Logger? logger,
  ZigToolchainResolver? resolver,
}) async {
  return await (resolver ?? _defaultResolver).run(
    arguments,
    executableOverride: executable,
    workingDirectory: workingDirectory,
    environment: environment,
    logger: logger,
  );
}
