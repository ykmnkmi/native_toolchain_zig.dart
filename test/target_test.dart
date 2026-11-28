import 'package:code_assets/code_assets.dart';
import 'package:native_toolchain_zig/native_toolchain_zig.dart';
import 'package:test/test.dart';

void main() {
  group('Optimization', () {
    test('has correct Zig names', () {
      expect(Optimization.debug.name, 'Debug');
      expect(Optimization.releaseSafe.name, 'ReleaseSafe');
      expect(Optimization.releaseFast.name, 'ReleaseFast');
      expect(Optimization.releaseSmall.name, 'ReleaseSmall');
    });
  });

  group('Target', () {
    DynamicLoadingBundled dynamicLinkMode = DynamicLoadingBundled();
    StaticLinking staticLinkMode = StaticLinking();

    group('architecture mapping', () {
      test('maps x64 to x86_64', () {
        Target target = Target.from(
          Architecture.x64,
          OS.linux,
          dynamicLinkMode,
        );
        expect(target.arch, 'x86_64');
      });

      test('maps arm64 to aarch64', () {
        Target target = Target.from(
          Architecture.arm64,
          OS.linux,
          dynamicLinkMode,
        );
        expect(target.arch, 'aarch64');
      });
    });

    group('OS mapping', () {
      test('maps linux with gnu ABI', () {
        Target target = Target.from(
          Architecture.x64,
          OS.linux,
          dynamicLinkMode,
        );
        expect(target.os, equals('linux'));
        expect(target.abi, equals('gnu'));
      });

      test('maps macOS without ABI', () {
        Target target = Target.from(
          Architecture.x64,
          OS.macOS,
          dynamicLinkMode,
        );
        expect(target.os, equals('macos'));
        expect(target.abi, isNull);
      });

      test('maps iOS without ABI', () {
        Target target = Target.from(
          Architecture.arm64,
          OS.iOS,
          dynamicLinkMode,
        );
        expect(target.os, equals('ios'));
        expect(target.abi, isNull);
      });

      test('maps windows with gnu ABI', () {
        Target target = Target.from(
          Architecture.x64,
          OS.windows,
          dynamicLinkMode,
        );
        expect(target.os, equals('windows'));
        expect(target.abi, equals('gnu'));
      });

      test('maps android with android ABI', () {
        Target target = Target.from(
          Architecture.arm64,
          OS.android,
          dynamicLinkMode,
        );
        expect(target.os, equals('linux'));
        expect(target.abi, equals('android'));
      });
    });

    group('triple', () {
      test('formats triple with ABI', () {
        Target target = Target.from(
          Architecture.x64,
          OS.linux,
          dynamicLinkMode,
        );
        expect(target.triple, equals('x86_64-linux-gnu'));
      });

      test('formats triple without ABI', () {
        Target target = Target.from(
          Architecture.arm64,
          OS.macOS,
          dynamicLinkMode,
        );
        expect(target.triple, equals('aarch64-macos'));
      });

      test('formats android triple', () {
        Target target = Target.from(
          Architecture.arm64,
          OS.android,
          dynamicLinkMode,
        );
        expect(target.triple, equals('aarch64-linux-android'));
      });

      test('formats windows triple', () {
        Target target = Target.from(
          Architecture.x64,
          OS.windows,
          dynamicLinkMode,
        );
        expect(target.triple, equals('x86_64-windows-gnu'));
      });
    });

    group('libraryPrefix', () {
      test('returns empty for windows', () {
        Target dynamicTarget = Target.from(
          Architecture.x64,
          OS.windows,
          dynamicLinkMode,
        );
        Target staticTarget = Target.from(
          Architecture.x64,
          OS.windows,
          staticLinkMode,
        );
        expect(dynamicTarget.libraryPrefix, equals(''));
        expect(staticTarget.libraryPrefix, equals(''));
      });

      test('returns lib for unix systems', () {
        String getPrefix(Architecture arch, OS os, LinkMode linkMode) {
          Target target = Target.from(arch, os, linkMode);
          return target.libraryPrefix;
        }

        expect(
          getPrefix(Architecture.x64, OS.linux, dynamicLinkMode),
          equals('lib'),
        );
        expect(
          getPrefix(Architecture.x64, OS.macOS, dynamicLinkMode),
          equals('lib'),
        );
        expect(
          getPrefix(Architecture.arm64, OS.iOS, dynamicLinkMode),
          equals('lib'),
        );
        expect(
          getPrefix(Architecture.x64, OS.linux, staticLinkMode),
          equals('lib'),
        );
        expect(
          getPrefix(Architecture.x64, OS.macOS, staticLinkMode),
          equals('lib'),
        );
        expect(
          getPrefix(Architecture.arm64, OS.iOS, staticLinkMode),
          equals('lib'),
        );
      });
    });

    group('libraryExtension', () {
      test('returns .dll for dynamic windows', () {
        Target target = Target.from(
          Architecture.x64,
          OS.windows,
          dynamicLinkMode,
        );
        expect(target.libraryExtension, equals('.dll'));
      });

      test('returns .lib for static windows', () {
        Target target = Target.from(
          Architecture.x64,
          OS.windows,
          staticLinkMode,
        );
        expect(target.libraryExtension, equals('.lib'));
      });

      test('returns .dylib for dynamic macOS', () {
        Target target = Target.from(
          Architecture.x64,
          OS.macOS,
          dynamicLinkMode,
        );
        expect(target.libraryExtension, equals('.dylib'));
      });

      test('returns .a for static macOS', () {
        Target target = Target.from(Architecture.x64, OS.macOS, staticLinkMode);
        expect(target.libraryExtension, equals('.a'));
      });

      test('returns .dylib for dynamic iOS', () {
        Target target = Target.from(
          Architecture.arm64,
          OS.iOS,
          dynamicLinkMode,
        );
        expect(target.libraryExtension, equals('.dylib'));
      });

      test('returns .a for static iOS', () {
        Target target = Target.from(Architecture.arm64, OS.iOS, staticLinkMode);
        expect(target.libraryExtension, equals('.a'));
      });

      test('returns .so for dynamic linux', () {
        Target target = Target.from(
          Architecture.x64,
          OS.linux,
          dynamicLinkMode,
        );
        expect(target.libraryExtension, equals('.so'));
      });

      test('returns .a for static linux', () {
        Target target = Target.from(Architecture.x64, OS.linux, staticLinkMode);
        expect(target.libraryExtension, equals('.a'));
      });

      test('returns .so for dynamic android', () {
        Target target = Target.from(
          Architecture.arm64,
          OS.android,
          dynamicLinkMode,
        );
        expect(target.libraryExtension, equals('.so'));
      });

      test('returns .a for static android', () {
        Target target = Target.from(
          Architecture.arm64,
          OS.android,
          staticLinkMode,
        );
        expect(target.libraryExtension, equals('.a'));
      });
    });

    group('libraryFileName', () {
      test('formats dynamic windows library name', () {
        Target target = Target.from(
          Architecture.x64,
          OS.windows,
          dynamicLinkMode,
        );
        expect(target.libraryFileName('mylib'), equals('mylib.dll'));
      });

      test('formats static windows library name', () {
        Target target = Target.from(
          Architecture.x64,
          OS.windows,
          staticLinkMode,
        );
        expect(target.libraryFileName('mylib'), equals('mylib.lib'));
      });

      test('formats dynamic macOS library name', () {
        Target target = Target.from(
          Architecture.x64,
          OS.macOS,
          dynamicLinkMode,
        );
        expect(target.libraryFileName('mylib'), equals('libmylib.dylib'));
      });

      test('formats static macOS library name', () {
        Target target = Target.from(Architecture.x64, OS.macOS, staticLinkMode);
        expect(target.libraryFileName('mylib'), equals('libmylib.a'));
      });

      test('formats dynamic linux library name', () {
        Target target = Target.from(
          Architecture.x64,
          OS.linux,
          dynamicLinkMode,
        );
        expect(target.libraryFileName('mylib'), equals('libmylib.so'));
      });

      test('formats static linux library name', () {
        Target target = Target.from(Architecture.x64, OS.linux, staticLinkMode);
        expect(target.libraryFileName('mylib'), equals('libmylib.a'));
      });

      test('formats dynamic iOS library name', () {
        Target target = Target.from(
          Architecture.arm64,
          OS.iOS,
          dynamicLinkMode,
        );
        expect(target.libraryFileName('mylib'), equals('libmylib.dylib'));
      });

      test('formats static iOS library name', () {
        Target target = Target.from(Architecture.arm64, OS.iOS, staticLinkMode);
        expect(target.libraryFileName('mylib'), equals('libmylib.a'));
      });

      test('formats dynamic android library name', () {
        Target target = Target.from(
          Architecture.arm64,
          OS.android,
          dynamicLinkMode,
        );
        expect(target.libraryFileName('mylib'), equals('libmylib.so'));
      });

      test('formats static android library name', () {
        Target target = Target.from(
          Architecture.arm64,
          OS.android,
          staticLinkMode,
        );
        expect(target.libraryFileName('mylib'), equals('libmylib.a'));
      });
    });
  });
}
