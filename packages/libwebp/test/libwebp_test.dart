import 'package:libwebp/src/libwebp.dart';
import 'package:libwebp/src/libwebp_generated_bindings.dart' as bindings;
import 'package:libwebp/src/libwebp_source.dart';
import 'package:test/test.dart';

void main() {
  test('parse version', () {
    final parsed = Version.fromInt(0x010203);
    expect(parsed.major, 1);
    expect(parsed.minor, 2);
    expect(parsed.patch, 3);
    expect(parsed.toString(), '1.2.3');
  });

  test('native library is the pinned libwebp release', () {
    expect(libwebpVersionCode, 0x010600);
    expect(bindings.WebPGetDecoderVersion(), libwebpVersionCode);
    expect(bindings.WebPGetEncoderVersion(), libwebpVersionCode);
    expect(bindings.WebPGetMuxVersion(), libwebpVersionCode);
    expect(bindings.WebPGetDemuxVersion(), libwebpVersionCode);
    expect(
      LibWebPVersions.fromNative().toString(),
      'LibWebPVersions(decoder: 1.6.0, encoder: 1.6.0, mux: 1.6.0, demux: 1.6.0)',
    );
  });
}
