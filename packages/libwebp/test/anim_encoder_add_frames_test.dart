import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:libwebp/libwebp.dart';
import 'package:test/test.dart';

void main() {
  test('addFrames encodes a synthetic 2-frame 4×4 animation', () {
    final red = calloc<Uint8>(4 * 4 * 4);
    final green = calloc<Uint8>(4 * 4 * 4);
    for (var i = 0; i < 4 * 4; i++) {
      red[i * 4] = 255;        red[i * 4 + 3] = 255;
      green[i * 4 + 1] = 255;  green[i * 4 + 3] = 255;
    }
    try {
      final encoder = WebPAnimEncoder(
        width: 4,
        height: 4,
        config: WebPConfig(quality: 75),
      );
      encoder.addFrames([
        (rgba: red, w: 4, h: 4, duration: const Duration(milliseconds: 100)),
        (rgba: green, w: 4, h: 4, duration: const Duration(milliseconds: 100)),
      ]);
      final out = encoder.assemble();
      expect(out.asTypedList.lengthInBytes, greaterThan(0));
      out.free();
      encoder.free();
    } finally {
      calloc.free(red);
      calloc.free(green);
    }
  });

  group('ResizeMode', () {
    int alphaAt(WebPImage image, int x, int y) => image.frames.first.rgba[(y * image.info.canvasWidth + x) * 4 + 3];

    WebPImage encodeOpaque(int w, int h, ResizeMode mode) {
      final rgba = calloc<Uint8>(w * h * 4);
      try {
        rgba.asTypedList(w * h * 4).fillRange(0, w * h * 4, 255);
        final encoder = WebPAnimEncoder(
          width: 512,
          height: 512,
          config: WebPConfig()..lossless = 1,
          resizeMode: mode,
        );
        encoder.addFrames([
          (rgba: rgba, w: w, h: h, duration: const Duration(milliseconds: 100)),
          (rgba: rgba, w: w, h: h, duration: const Duration(milliseconds: 100)),
        ]);
        final out = encoder.assemble();
        encoder.free();
        final image = WebPImage(Uint8List.fromList(out.asTypedList));
        out.free();
        return image;
      } finally {
        calloc.free(rgba);
      }
    }

    test('fit letterboxes a wide frame onto the canvas', () {
      final image = encodeOpaque(400, 200, ResizeMode.fit);
      expect(image.info.canvasWidth, 512);
      expect(image.info.canvasHeight, 512);
      expect(alphaAt(image, 256, 100), 0);
      expect(alphaAt(image, 0, 200), 255);
      expect(alphaAt(image, 511, 300), 255);
      expect(alphaAt(image, 256, 411), 0);
      image.free();
    });

    test('fit pillarboxes a tall frame onto the canvas', () {
      final image = encodeOpaque(100, 400, ResizeMode.fit);
      expect(alphaAt(image, 100, 256), 0);
      expect(alphaAt(image, 256, 0), 255);
      expect(alphaAt(image, 256, 511), 255);
      expect(alphaAt(image, 411, 256), 0);
      image.free();
    });

    test('stretch fills the canvas', () {
      final image = encodeOpaque(400, 200, ResizeMode.stretch);
      expect(alphaAt(image, 256, 0), 255);
      expect(alphaAt(image, 0, 511), 255);
      image.free();
    });
  });

  test('resizeWebp keeps each frame duration', () {
    final red = calloc<Uint8>(64 * 64 * 4);
    final green = calloc<Uint8>(64 * 64 * 4);
    for (var i = 0; i < 64 * 64; i++) {
      red[i * 4] = 255;
      red[i * 4 + 3] = 255;
      green[i * 4 + 1] = 255;
      green[i * 4 + 3] = 255;
    }
    final encoder = WebPAnimEncoder(width: 64, height: 64, config: WebPConfig()..lossless = 1);
    encoder.addFrames([
      (rgba: red, w: 64, h: 64, duration: const Duration(milliseconds: 100)),
      (rgba: green, w: 64, h: 64, duration: const Duration(milliseconds: 300)),
    ]);
    calloc.free(red);
    calloc.free(green);
    final out = encoder.assemble();
    encoder.free();
    final source = Uint8List.fromList(out.asTypedList);
    out.free();

    final resized = WebPImage(resizeWebp(source, (width: 32, height: 32)));
    expect(resized.info.canvasWidth, 32);
    expect(resized.info.canvasHeight, 32);
    expect(resized.framesMetadata.map((m) => m.duration.inMilliseconds), [100, 300]);
    resized.free();
  });
}
