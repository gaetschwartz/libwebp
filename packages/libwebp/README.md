# libwebp

Dart bindings to [libwebp](https://chromium.googlesource.com/webm/libwebp): still and animated WebP encoding, decoding,
resizing and muxing.

The native library is built from source by this package's build hook (`hook/build.dart`, [native assets]), so the same
libwebp release ships on Android, iOS, macOS, Linux and Windows, and `dart test` / `flutter test` work without any
setup beyond a C toolchain. Add `libwebp` as a dependency; no Flutter plugin or platform package is needed.

## libwebp version

The libwebp release is pinned in one place, [`lib/src/libwebp_source.dart`](lib/src/libwebp_source.dart): `libwebpVersion`
and `libwebpSha256`, the SHA-256 of the official `libwebp-<version>.tar.gz`. The C sources of that release are vendored
in [`third_party/libwebp`](third_party/libwebp) (BSD-3-Clause, see `COPYING` and `PATENTS`), so builds are offline and
reproducible. The build fails if the vendored sources do not match `libwebpVersion`.

To bump libwebp:

1. Set `libwebpVersion` and `libwebpSha256` in `lib/src/libwebp_source.dart`.
2. Run `just libwebp-vendor` from the repository root (or, in this package, `dart run tool/vendor_libwebp.dart` then
   `dart run tool/ffigen.dart`). This downloads the tarball, checks its SHA-256, replaces `third_party/libwebp` and
   regenerates `lib/src/libwebp_generated_bindings.dart`.
3. Fix any compile errors from changed C APIs, then run `dart test`.

## Build details

`hook/build.dart` compiles libwebp, libwebpmux, libwebpdemux and libsharpyuv into one dynamic library code asset
(`webp_ffi`), which the `@Native` bindings resolve by asset id on every platform.

- Only the public `WebP*`/`SharpYuv*` API is exported (`-fvisibility=hidden`, `WEBP_DLL` on MSVC), and ELF builds link
  with `-Bsymbolic`, so another copy of libwebp in the same app (for example one linked statically by another SDK)
  cannot clash with it.
- On x86 with clang/gcc, the SSE4.1 and AVX2 sources are compiled with their own flags and selected at runtime by
  libwebp's CPU detection; MSVC and ARM (NEON) need no extra flags.
- Threading is enabled (`WEBP_USE_THREAD`).

[native assets]: https://dart.dev/tools/hooks
