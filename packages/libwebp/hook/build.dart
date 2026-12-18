import 'dart:io';

import 'package:code_assets/code_assets.dart';
import 'package:hooks/hooks.dart';
import 'package:libwebp/src/libwebp_source.dart';
import 'package:native_toolchain_c/native_toolchain_c.dart';

const _root = 'third_party/libwebp';
const _sourceDirs = ['src/dec', 'src/demux', 'src/dsp', 'src/enc', 'src/mux', 'src/utils', 'sharpyuv'];

/// Compiles libwebp, libwebpmux, libwebpdemux and libsharpyuv into one dynamic code asset.
void main(List<String> args) async {
  await build(args, (input, output) async {
    if (!input.config.buildCodeAssets) {
      return;
    }
    final code = input.config.code;

    final sources = [
      for (final dir in _sourceDirs)
        for (final entity in Directory.fromUri(input.packageRoot.resolve('$_root/$dir/')).listSync())
          if (entity is File && entity.path.endsWith('.c')) '$_root/$dir/${entity.uri.pathSegments.last}',
    ]..sort();

    final compiler = code.cCompiler?.compiler.pathSegments.last.toLowerCase() ?? '';
    final msvc = code.targetOS == OS.windows && !compiler.contains('clang');
    final x86 = code.targetArchitecture == Architecture.x64 || code.targetArchitecture == Architecture.ia32;
    final elf = code.targetOS == OS.android || code.targetOS == OS.linux;

    final defines = <String, String?>{
      'WEBP_USE_THREAD': null,
      'LIBWEBP_EXPECTED_VERSION': '0x${libwebpVersionCode.toRadixString(16)}',
      if (msvc) 'WEBP_DLL': null,
    };

    // cpu.h only enables SSE4.1/AVX2 for files compiled with those instruction sets; WEBP_HAVE_* lets the generic
    // files call their Init functions, which then dispatch on CPUID at runtime.
    final simdLibraries = <String>[];
    if (x86 && !msvc) {
      for (final (suffix, flag, define) in [
        ('sse41', '-msse4.1', 'WEBP_HAVE_SSE41'),
        ('avx2', '-mavx2', 'WEBP_HAVE_AVX2'),
      ]) {
        final simdSources = sources.where((s) => s.endsWith('_$suffix.c')).toList();
        sources.removeWhere(simdSources.contains);
        final name = 'webp_ffi_$suffix';
        await CBuilder.library(
          name: name,
          sources: simdSources,
          includes: [_root],
          defines: {...defines},
          flags: [flag, '-fvisibility=hidden'],
          linkModePreference: LinkModePreference.static,
        ).run(input: input, output: output);
        simdLibraries.add(name);
        defines[define] = null;
      }
    }

    await CBuilder.library(
      name: 'webp_ffi',
      assetName: 'src/libwebp_generated_bindings.dart',
      sources: [...sources, 'native/version_check.c'],
      includes: [_root],
      defines: defines,
      flags: [
        if (!msvc) '-fvisibility=hidden',
        if (elf) '-Wl,-Bsymbolic',
        if (code.targetOS == OS.android && code.targetArchitecture == Architecture.arm) '-mfpu=neon',
      ],
      libraries: [...simdLibraries, if (elf) 'm', if (code.targetOS == OS.linux) 'pthread'],
      frameworks: const [],
      linkModePreference: LinkModePreference.dynamic,
    ).run(input: input, output: output);

    output.dependencies.addAll([for (final dir in _sourceDirs) input.packageRoot.resolve('$_root/$dir/')]);
  });
}
