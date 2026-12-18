/// The libwebp release vendored in `third_party/libwebp` and compiled by `hook/build.dart`.
///
/// To bump: edit this and [libwebpSha256], then run `dart run tool/vendor_libwebp.dart` and `dart run ffigen`.
const libwebpVersion = '1.6.0';

/// SHA-256 of the official `libwebp-<libwebpVersion>.tar.gz` release the vendored sources come from.
const libwebpSha256 = 'e4ab7009bf0629fd11982d4c2aa83964cf244cffba7347ecd39019a9e38c4564';

/// [libwebpVersion] encoded like `WebPGetDecoderVersion()`: `0xMMmmpp`.
int get libwebpVersionCode {
  final [major, minor, patch] = libwebpVersion.split('.').map(int.parse).toList();
  return (major << 16) | (minor << 8) | patch;
}
