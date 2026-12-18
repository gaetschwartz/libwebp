@TestOn('mac-os')
library;

import 'dart:ffi';
import 'dart:math';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:libwebp/libwebp.dart';
import 'package:libwebp/src/utils.dart' show LibWebPException;
import 'package:test/test.dart';

final class _MallocStatistics extends Struct {
  @UnsignedInt()
  external int blocksInUse;
  @Size()
  external int sizeInUse;
  @Size()
  external int maxSizeInUse;
  @Size()
  external int sizeAllocated;
}

final _mallocZoneStatistics = DynamicLibrary.process()
    .lookupFunction<
      Void Function(Pointer<Void>, Pointer<_MallocStatistics>),
      void Function(Pointer<Void>, Pointer<_MallocStatistics>)
    >('malloc_zone_statistics');

int _heapBytesInUse() {
  final Pointer<_MallocStatistics> stats = calloc<_MallocStatistics>();
  try {
    _mallocZoneStatistics(nullptr, stats);
    return stats.ref.sizeInUse;
  } finally {
    calloc.free(stats);
  }
}

final List<Object> _garbage = [];

void _collectGarbage() {
  for (var i = 0; i < 400; i++) {
    _garbage
      ..add(Uint8List(1 << 20))
      ..add(List<Object>.generate(2000, (_) => Object()));
    if (_garbage.length > 8) {
      _garbage.clear();
    }
  }
  _garbage.clear();
}

/// Native heap growth over [iterations] runs of [body], after a warm-up run and a collection on each side.
int _heapGrowth(int iterations, void Function() body) {
  body();
  _collectGarbage();
  final int before = _heapBytesInUse();
  for (var i = 0; i < iterations; i++) {
    body();
  }
  _collectGarbage();
  return _heapBytesInUse() - before;
}

const _size = 256;
const _iterations = 24;
const _maxGrowth = 512 << 10;

final Uint8List _noise = () {
  final random = Random(42);
  return Uint8List.fromList(List<int>.generate(_size * _size * 4, (i) => i % 4 == 3 ? 255 : random.nextInt(256)));
}();

WebPData _encode({WebPConfig? config, int frames = 2}) {
  final encoder = WebPAnimEncoder(width: _size, height: _size, config: config ?? WebPConfig(quality: 90));
  try {
    using((a) {
      final Pointer<Uint8> rgba = a<Uint8>(_noise.length);
      rgba.asTypedList(_noise.length).setAll(0, _noise);
      encoder.addFrames([
        for (var i = 0; i < frames; i++) (rgba: rgba, w: _size, h: _size, duration: const Duration(milliseconds: 100)),
      ]);
    });
    return encoder.assemble();
  } finally {
    encoder.free();
  }
}

void main() {
  test('the output of a single encode is large enough for leaks to stand out', () {
    final WebPData out = _encode(frames: 1);
    try {
      expect(out.size * _iterations, greaterThan(_maxGrowth * 2));
    } finally {
      out.free();
    }
  });

  test('WebPAnimEncoder.assemble output is released by free()', () {
    expect(_heapGrowth(_iterations, () => _encode().free()), lessThan(_maxGrowth));
  });

  test('WebPAnimEncoder.assemble output is released when unreachable', () {
    expect(_heapGrowth(_iterations, _encode), lessThan(_maxGrowth));
  });

  test('WebPMuxer.assemble and wrapSingleFrameAsAnimated outputs are released when unreachable', () {
    final growth = _heapGrowth(_iterations, () {
      final WebPData frame = _encode(frames: 1);
      wrapSingleFrameAsAnimated(frame);
      final mux = WebPMuxer();
      mux.pushFrame(WebPMuxFrameInfo.fromBitstream(bitstream: frame), copyData: true);
      mux.assemble();
      mux.free();
    });
    expect(growth, lessThan(_maxGrowth));
  });

  test('a failing addFrames releases the picture buffers', () {
    final growth = _heapGrowth(_iterations, () {
      expect(() => _encode(config: WebPConfig()..method = 99), throwsA(isA<LibWebPException>()));
    });
    expect(growth, lessThan(_maxGrowth));
  });

  test('a failing WebPFrame.encode releases the picture buffers', () {
    final WebPData source = _encode(frames: 1);
    final image = WebPImage(Uint8List.fromList(source.asTypedList));
    source.free();
    final WebPFrame frame = image.frames.first;
    final growth = _heapGrowth(_iterations, () {
      expect(() => frame.encode(quality: 200), throwsA(isA<LibWebPException>()));
    });
    expect(growth, lessThan(_maxGrowth));
  });

  test('resizeWebp releases everything it allocates', () {
    final WebPData source = _encode();
    final Uint8List bytes = Uint8List.fromList(source.asTypedList);
    source.free();
    expect(_heapGrowth(_iterations, () => resizeWebp(bytes, (width: _size, height: _size))), lessThan(_maxGrowth));
  });

  test('a view of an unreachable WebPData stays valid', () {
    final Uint8List view = _encode(frames: 1).asTypedList;
    final copy = Uint8List.fromList(view);
    _collectGarbage();
    final List<Pointer<Uint8>> reuse = [for (var i = 0; i < 256; i++) malloc<Uint8>(copy.length)];
    for (final Pointer<Uint8> p in reuse) {
      p.asTypedList(copy.length).fillRange(0, copy.length, 0xAB);
    }
    try {
      expect(view, copy);
    } finally {
      reuse.forEach(malloc.free);
    }
  });

  test('a frame pushed without copying stays valid after its source becomes unreachable', () {
    final mux = WebPMuxer();
    late Uint8List expected;
    () {
      final WebPData source = _encode(frames: 1);
      expected = Uint8List.fromList(source.asTypedList);
      final info = WebPMuxFrameInfo.fromBitstream(bitstream: source);
      mux.pushFrame(info);
      info.free();
    }();
    _collectGarbage();
    final List<Pointer<Uint8>> reuse = [for (var i = 0; i < 256; i++) malloc<Uint8>(expected.length)];
    for (final Pointer<Uint8> p in reuse) {
      p.asTypedList(expected.length).fillRange(0, expected.length, 0xAB);
    }
    try {
      final WebPData out = mux.assemble();
      try {
        expect(out.asTypedList, expected);
      } finally {
        out.free();
      }
    } finally {
      reuse.forEach(malloc.free);
      mux.free();
    }
  });
}
