## 0.1.0

* **Breaking:** libwebp is now compiled from vendored sources by a build hook (native assets) and loaded through
  `@Native` bindings on every platform. The `libwebp_flutter_libs` plugin is gone: remove it from your dependencies.
  Requires Dart 3.10 / Flutter 3.38 or later.
* Bundle libwebp 1.6.0 everywhere (previously 1.3.2 to 1.6.0 depending on platform and delivery method). The version
  lives in `lib/src/libwebp_source.dart`.
* `dart test` and `flutter test` load the hook-built library; no `flutter build macos` is needed before testing.
* Add `package:libwebp/bindings.dart`, exporting the raw C bindings.

## 0.0.1

* Initial release.
