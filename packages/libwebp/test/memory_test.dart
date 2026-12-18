@TestOn('mac-os')
library;

import 'dart:ffi';
import 'dart:io';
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

int _settledHeapBytes() {
  _collectGarbage();
  var previous = _heapBytesInUse();
  var stableReads = 0;
  for (var i = 0; i < 200 && stableReads < 3; i++) {
    sleep(const Duration(milliseconds: 10));
    final int current = _heapBytesInUse();
    stableReads = current == previous ? stableReads + 1 : 0;
    previous = current;
  }
  return previous;
}

/// Native heap growth per run of [body], as the Theil-Sen slope of the settled heap size over several windows.
/// Finalizers and the VM's GC threads move chunks in and out of the heap asynchronously; such swings do not
/// accumulate across windows, whereas a real leak raises every window.
int _leakPerIteration(void Function() body) {
  body();
  body();
  final heap = <int>[_settledHeapBytes()];
  for (var w = 0; w < _windows; w++) {
    for (var i = 0; i < _iterations; i++) {
      body();
    }
    heap.add(_settledHeapBytes());
  }
  final slopes = <int>[
    for (var i = 0; i < heap.length; i++)
      for (var j = i + 1; j < heap.length; j++) (heap[j] - heap[i]) ~/ ((j - i) * _iterations),
  ]..sort();
  return slopes[slopes.length ~/ 2];
}

const _size = 256;
const _iterations = 8;
const _windows = 5;
const _maxLeakPerIteration = 16 << 10;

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
      expect(out.size, greaterThan(_maxLeakPerIteration * 2));
    } finally {
      out.free();
    }
  });

  test('WebPAnimEncoder.assemble output is released by free()', () {
    expect(_leakPerIteration(() => _encode().free()), lessThan(_maxLeakPerIteration));
  });

  test('WebPAnimEncoder.assemble output is released when unreachable', () {
    expect(_leakPerIteration(_encode), lessThan(_maxLeakPerIteration));
  });

  test('WebPMuxer.assemble and wrapSingleFrameAsAnimated outputs are released when unreachable', () {
    final growth = _leakPerIteration(() {
      final WebPData frame = _encode(frames: 1);
      wrapSingleFrameAsAnimated(frame);
      final mux = WebPMuxer();
      mux.pushFrame(WebPMuxFrameInfo.fromBitstream(bitstream: frame), copyData: true);
      mux.assemble();
      mux.free();
    });
    expect(growth, lessThan(_maxLeakPerIteration));
  });

  test('a failing addFrames releases the picture buffers', () {
    final growth = _leakPerIteration(() {
      expect(() => _encode(config: WebPConfig()..method = 99), throwsA(isA<LibWebPException>()));
    });
    expect(growth, lessThan(_maxLeakPerIteration));
  });

  test('a failing WebPFrame.encode releases the picture buffers', () {
    final WebPData source = _encode(frames: 1);
    final image = WebPImage(Uint8List.fromList(source.asTypedList));
    source.free();
    final WebPFrame frame = image.frames.first;
    final growth = _leakPerIteration(() {
      expect(() => frame.encode(quality: 200), throwsA(isA<LibWebPException>()));
    });
    expect(growth, lessThan(_maxLeakPerIteration));
  });

  test('resizeWebp releases everything it allocates', () {
    final WebPData source = _encode();
    final Uint8List bytes = Uint8List.fromList(source.asTypedList);
    source.free();
    expect(_leakPerIteration(() => resizeWebp(bytes, (width: _size, height: _size))), lessThan(_maxLeakPerIteration));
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
