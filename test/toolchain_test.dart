import 'dart:io';

import 'package:hooks/hooks.dart';
import 'package:native_toolchain_zig/src/toolchain.dart';
import 'package:test/test.dart';

bool _isZigAvailable() {
  try {
    ProcessResult result = Process.runSync('zig', <String>['version']);
    return result.exitCode == 0;
  } on ProcessException {
    return false;
  }
}

void main() {
  Object? zigSkip = _isZigAvailable() || Platform.environment['CI'] == 'true'
      ? false
      : 'zig is not installed on PATH';

  group('ZigVersion', () {
    test('parses release and pre-release versions', () {
      ZigVersion? release = ZigVersion.tryParse('0.17.1');
      expect(release, isNotNull);
      expect(release!.major, equals(0));
      expect(release.minor, equals(17));
      expect(release.patch, equals(1));
      expect(release.preRelease, isNull);
      expect(release.raw, equals('0.17.1'));

      ZigVersion? dev = ZigVersion.tryParse('0.17.0-dev.1234+abcdef');
      expect(dev, isNotNull);
      expect(dev!.major, equals(0));
      expect(dev.minor, equals(17));
      expect(dev.patch, equals(0));
      expect(dev.preRelease, equals('dev.1234'));
      expect(dev.raw, equals('0.17.0-dev.1234+abcdef'));
    });

    test('returns null for malformed version strings', () {
      expect(ZigVersion.tryParse(''), isNull);
      expect(ZigVersion.tryParse('zig'), isNull);
      expect(ZigVersion.tryParse('0.16'), isNull);
      expect(ZigVersion.tryParse('v0.16.0'), isNull);
    });

    test('compares versions and checks isAtLeast', () {
      ZigVersion v0152 = ZigVersion.tryParse('0.15.2')!;
      ZigVersion v0160 = ZigVersion.tryParse('0.16.0')!;
      ZigVersion v0170Dev = ZigVersion.tryParse('0.17.0-dev.1')!;
      ZigVersion v0170 = ZigVersion.tryParse('0.17.0')!;
      ZigVersion v0171 = ZigVersion.tryParse('0.17.1')!;

      expect(v0152.compareTo(v0160), isNegative);
      expect(v0170Dev.compareTo(v0170), isNegative);
      expect(v0171.compareTo(v0170), isPositive);
      expect(v0160.compareTo(ZigVersion.tryParse('0.16.0')!), equals(0));

      expect(v0152.isAtLeast(0, 15, 2), isTrue);
      expect(v0152.isAtLeast(0, 16, 0), isFalse);
      expect(v0160.isAtLeast(0, 16, 0), isTrue);
      expect(v0171.isAtLeast(0, 16, 0), isTrue);
    });

    test('classifies compatibility across versions', () {
      expect(
        ZigVersion.tryParse('0.14.1')!.compatibility,
        equals(ZigVersionCompatibility.tooOld),
      );
      expect(
        ZigVersion.tryParse('0.15.1')!.compatibility,
        equals(ZigVersionCompatibility.tooOld),
      );
      expect(
        ZigVersion.tryParse('0.15.2-dev.1')!.compatibility,
        equals(ZigVersionCompatibility.tooOld),
      );
      expect(
        ZigVersion.tryParse('0.15.2')!.compatibility,
        equals(ZigVersionCompatibility.supported),
      );
      expect(
        ZigVersion.tryParse('0.16.0')!.compatibility,
        equals(ZigVersionCompatibility.supported),
      );
      expect(
        ZigVersion.tryParse('0.17.1')!.compatibility,
        equals(ZigVersionCompatibility.supported),
      );
      expect(
        ZigVersion.tryParse('0.18.0-dev.1')!.compatibility,
        equals(ZigVersionCompatibility.untested),
      );
      expect(
        ZigVersion.tryParse('0.18.0')!.compatibility,
        equals(ZigVersionCompatibility.untested),
      );
      expect(
        ZigVersion.tryParse('1.0.0')!.compatibility,
        equals(ZigVersionCompatibility.untested),
      );
    });
  });

  group('ZigToolchainResolver', () {
    test('parses ZON output from zig env in a single process call', () async {
      List<List<String>> calls = <List<String>>[];

      ZigToolchainResolver resolver = ZigToolchainResolver(
        runProcess:
            (
              String executable,
              List<String> arguments, {
              String? workingDirectory,
              Map<String, String>? environment,
            }) async {
              calls.add(<String>[executable, ...arguments]);
              return ProcessResult(0, 0, '''
.{
    .zig_exe = "/usr/lib/zig/zig",
    .lib_dir = "/usr/lib/zig/lib",
    .std_dir = "/usr/lib/zig/lib/std",
    .global_cache_dir = "/home/user/.cache/zig",
    .version = "0.17.1",
    .target = "x86_64-linux-gnu",
}
''', '');
            },
      );

      ZigInstallation? installation = await resolver.resolve();
      expect(
        calls,
        equals(<List<String>>[
          <String>['zig', 'env'],
        ]),
      );
      expect(installation, isNotNull);
      expect(installation!.executable, equals('/usr/lib/zig/zig'));
      expect(installation.executableUri, equals(Uri.file('/usr/lib/zig/zig')));
      expect(installation.rawVersion, equals('0.17.1'));
      expect(installation.version, equals(ZigVersion.tryParse('0.17.1')));
      expect(
        installation.compatibility,
        equals(ZigVersionCompatibility.supported),
      );
      expect(installation.libDir, equals('/usr/lib/zig/lib'));
      expect(installation.stdDir, equals('/usr/lib/zig/lib/std'));
      expect(installation.globalCacheDir, equals('/home/user/.cache/zig'));
      expect(installation.hostTarget, equals('x86_64-linux-gnu'));
    });

    test('parses legacy JSON output from older zig env', () async {
      ZigToolchainResolver resolver = ZigToolchainResolver(
        runProcess:
            (
              String executable,
              List<String> arguments, {
              String? workingDirectory,
              Map<String, String>? environment,
            }) async {
              return ProcessResult(
                0,
                0,
                '{"zig_exe": "C:\\\\zig\\\\zig.exe", "version": "0.13.0"}',
                '',
              );
            },
      );

      ZigInstallation? installation = await resolver.resolve();
      expect(installation, isNotNull);
      expect(installation!.executable, equals(r'C:\zig\zig.exe'));
      expect(
        installation.executableUri,
        equals(Uri.file(r'C:\zig\zig.exe', windows: true)),
      );
      expect(installation.rawVersion, equals('0.13.0'));
      expect(
        installation.compatibility,
        equals(ZigVersionCompatibility.tooOld),
      );
    });

    test('falls back to zig version when zig env fails', () async {
      List<List<String>> calls = <List<String>>[];

      ZigToolchainResolver resolver = ZigToolchainResolver(
        executable: '/opt/zig/zig',
        runProcess:
            (
              String executable,
              List<String> arguments, {
              String? workingDirectory,
              Map<String, String>? environment,
            }) async {
              calls.add(<String>[executable, ...arguments]);
              if (arguments.first == 'env') {
                return ProcessResult(0, 1, '', 'unsupported');
              }
              return ProcessResult(0, 0, '0.16.0\n', '');
            },
      );

      ZigInstallation? installation = await resolver.resolve();
      expect(
        calls,
        equals(<List<String>>[
          <String>['/opt/zig/zig', 'env'],
          <String>['/opt/zig/zig', 'version'],
        ]),
      );
      expect(installation, isNotNull);
      expect(installation!.executable, equals('/opt/zig/zig'));
      expect(installation.executableUri, equals(Uri.file('/opt/zig/zig')));
      expect(installation.rawVersion, equals('0.16.0'));
      expect(installation.libDir, isNull);
    });

    test('returns null when zig executable cannot be spawned', () async {
      ZigToolchainResolver resolver = ZigToolchainResolver(
        runProcess:
            (
              String executable,
              List<String> arguments, {
              String? workingDirectory,
              Map<String, String>? environment,
            }) async {
              throw ProcessException(executable, arguments, 'No such file');
            },
      );

      expect(await resolver.resolve(), isNull);
      await expectLater(
        resolver.resolveOrThrow(),
        throwsA(
          isA<BuildError>().having(
            (BuildError error) => error.message,
            'message',
            contains('Zig is not installed'),
          ),
        ),
      );
    });

    test('resolves live host Zig installation via zig env', () async {
      ZigInstallation? installation = await const ZigToolchainResolver()
          .resolve();
      expect(installation, isNotNull);
      expect(installation!.executableUri, isNotNull);
      expect(installation.version, isNotNull);
      expect(installation.libDir, isNotNull);
    }, skip: zigSkip);
  });
}
