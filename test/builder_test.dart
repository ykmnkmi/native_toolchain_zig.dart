import 'dart:io';

import 'package:code_assets/code_assets.dart';
import 'package:hooks/hooks.dart';
import 'package:native_toolchain_zig/native_toolchain_zig.dart';
import 'package:native_toolchain_zig/src/builder.dart'
    show collectZonDependencies, locateLibrary;
import 'package:path/path.dart' as path;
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

  group('ZigBuilder', () {
    test('has correct default values', () {
      ZigBuilder builder = ZigBuilder(assetName: 'test.dart', zigDir: 'zig');

      expect(builder.assetName, equals('test.dart'));
      expect(builder.zigDir, equals('zig'));
      expect(builder.libraryName, isNull);
      expect(builder.optimization, equals(Optimization.releaseSafe));
      expect(builder.extraArguments, isEmpty);
    });

    test('accepts custom values', () {
      ZigBuilder builder = ZigBuilder(
        assetName: 'bindings.dart',
        zigDir: 'native/',
        libraryName: 'mylib',
        optimization: Optimization.releaseFast,
        extraArguments: <String>['-Dfeature=true', '--verbose'],
      );

      expect(builder.assetName, equals('bindings.dart'));
      expect(builder.zigDir, equals('native/'));
      expect(builder.libraryName, equals('mylib'));
      expect(builder.optimization, equals(Optimization.releaseFast));

      expect(
        builder.extraArguments,
        containsAll(<String>['-Dfeature=true', '--verbose']),
      );
    });

    test('returns immediately when code assets are disabled', () async {
      await testBuildHook(
        mainMethod: (List<String> args) async {
          await build(args, (
            BuildInput input,
            BuildOutputBuilder output,
          ) async {
            await ZigBuilder(
              assetName: 'ffi.g.dart',
              zigDir: 'non_existent_zig_dir',
            ).run(input: input, output: output);
          });
        },
        extensions: <ProtocolExtension>[],
        check: (BuildInput input, BuildOutput output) {
          expect(output.assets.code, isEmpty);
          expect(output.dependencies, isEmpty);
        },
      );
    });

    test(
      'builds dynamic library and tracks build.zig.zon paths',
      () async {
        await testCodeBuildHook(
          linkModePreference: LinkModePreference.dynamic,
          mainMethod: (List<String> args) async {
            await build(args, (
              BuildInput input,
              BuildOutputBuilder output,
            ) async {
              await ZigBuilder(
                assetName: 'ffi.g.dart',
                libraryName: 'counter',
                zigDir: 'example/bindings/zig',
                optimization: Optimization.debug,
              ).run(input: input, output: output);
            });
          },
          check: (BuildInput input, BuildOutput output) {
            expect(output.assets.code, hasLength(1));

            CodeAsset asset = output.assets.code.single;
            Target expectedTarget = Target.fromBuildConfig(input.config);
            expect(asset.id, equals('package:native_toolchain_zig/ffi.g.dart'));
            expect(asset.linkMode, equals(DynamicLoadingBundled()));
            expect(asset.file, isNotNull);
            expect(
              path.basename(asset.file!.toFilePath()),
              equals(expectedTarget.libraryFileName('counter')),
            );
            expect(File.fromUri(asset.file!).existsSync(), isTrue);

            List<String> dependencyPaths = output.dependencies
                .map<String>((Uri uri) => path.normalize(uri.toFilePath()))
                .toList();
            String zigDir = path.normalize(
              path.join(input.packageRoot.toFilePath(), 'example/bindings/zig'),
            );
            expect(
              dependencyPaths,
              containsAll(<String>[
                path.join(zigDir, 'build.zig'),
                path.join(zigDir, 'build.zig.zon'),
                path.join(zigDir, 'src'),
                path.join(zigDir, 'src', 'counter.zig'),
              ]),
            );
          },
        );
      },
      skip: zigSkip,
      timeout: Timeout(Duration(minutes: 3)),
    );

    test(
      'builds static library when StaticLinking is requested',
      () async {
        await testCodeBuildHook(
          linkModePreference: LinkModePreference.static,
          mainMethod: (List<String> args) async {
            await build(args, (
              BuildInput input,
              BuildOutputBuilder output,
            ) async {
              await ZigBuilder(
                assetName: 'ffi.g.dart',
                libraryName: 'counter',
                zigDir: 'example/bindings/zig',
                optimization: Optimization.debug,
              ).run(input: input, output: output);
            });
          },
          check: (BuildInput input, BuildOutput output) {
            expect(output.assets.code, hasLength(1));

            CodeAsset asset = output.assets.code.single;
            Target expectedTarget = Target.fromBuildConfig(input.config);
            expect(asset.linkMode, equals(StaticLinking()));
            expect(asset.file, isNotNull);
            expect(
              path.basename(asset.file!.toFilePath()),
              equals(expectedTarget.libraryFileName('counter')),
            );
            expect(File.fromUri(asset.file!).existsSync(), isTrue);
          },
        );
      },
      skip: zigSkip,
      timeout: Timeout(Duration(minutes: 3)),
    );
  });

  group('locateLibrary', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('zig_locate_test_');
    });

    tearDown(() {
      tempDir.deleteSync(recursive: true);
    });

    test('locates dynamic library in bin/ before lib/', () {
      Target target = Target.from(
        Architecture.x64,
        OS.windows,
        DynamicLoadingBundled(),
      );
      File binDll = File(path.join(tempDir.path, 'bin', 'mylib.dll'))
        ..createSync(recursive: true);
      File(path.join(tempDir.path, 'lib', 'mylib.dll'))
          .createSync(recursive: true);

      Uri located = locateLibrary(tempDir.uri, 'mylib', target);
      expect(
        path.normalize(located.toFilePath()),
        equals(path.normalize(binDll.path)),
      );
    });

    test('locates static unix library in lib/', () {
      Target target = Target.from(Architecture.x64, OS.linux, StaticLinking());
      File staticLib = File(path.join(tempDir.path, 'lib', 'libmylib.a'))
        ..createSync(recursive: true);
      File(path.join(tempDir.path, 'lib', 'libmylib.so'))
          .createSync(recursive: true);

      Uri located = locateLibrary(tempDir.uri, 'mylib', target);
      expect(
        path.normalize(located.toFilePath()),
        equals(path.normalize(staticLib.path)),
      );
    });

    test('locates static windows library in lib/', () {
      Target target = Target.from(
        Architecture.x64,
        OS.windows,
        StaticLinking(),
      );
      File staticLib = File(path.join(tempDir.path, 'lib', 'mylib.lib'))
        ..createSync(recursive: true);
      File(path.join(tempDir.path, 'bin', 'mylib.dll'))
          .createSync(recursive: true);

      Uri located = locateLibrary(tempDir.uri, 'mylib', target);
      expect(
        path.normalize(located.toFilePath()),
        equals(path.normalize(staticLib.path)),
      );
    });

    test('throws BuildError when library does not exist', () {
      Target target = Target.from(Architecture.x64, OS.linux, StaticLinking());

      expect(
        () => locateLibrary(tempDir.uri, 'missing', target),
        throwsA(
          isA<BuildError>().having(
            (BuildError error) => error.message,
            'message',
            contains('libmissing.a'),
          ),
        ),
      );
    });
  });

  group('collectZonDependencies', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('zig_zon_deps_test_');
    });

    tearDown(() {
      tempDir.deleteSync(recursive: true);
    });

    test('tracks files, directories, and nested entries while excluding build files', () {
      File(path.join(tempDir.path, 'build.zig')).writeAsStringSync('');
      File readme = File(path.join(tempDir.path, 'README.md'))
        ..writeAsStringSync('');
      File rootZig = File(path.join(tempDir.path, 'src', 'lib.zig'))
        ..createSync(recursive: true);
      File nestedZig = File(
        path.join(tempDir.path, 'src', 'nested', 'helper.zig'),
      )..createSync(recursive: true);
      File zonFile = File(path.join(tempDir.path, 'build.zig.zon'))
        ..writeAsStringSync('''
.{
    .name = .sample,
    .version = "0.1.0",
    .paths = .{
        "src",
        "README.md",
        "build.zig",
        "./build.zig",
        "build.zig.zon",
        "does_not_exist",
        42,
    },
}
''');

      List<Uri> deps = collectZonDependencies(tempDir.path, zonFile);
      List<String> normalized = deps
          .map<String>((Uri uri) => path.normalize(uri.toFilePath()))
          .toList();

      expect(
        normalized,
        unorderedEquals(<String>[
          path.normalize(readme.path),
          path.normalize(path.join(tempDir.path, 'src')),
          path.normalize(rootZig.path),
          path.normalize(path.join(tempDir.path, 'src', 'nested')),
          path.normalize(nestedZig.path),
        ]),
      );
    });
  });
}
