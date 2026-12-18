import 'dart:ffi';
import 'dart:typed_data';

import 'package:libwebp/libwebp.dart';
import 'package:libwebp/src/libwebp_generated_bindings.dart' as bindings;
import 'package:libwebp/src/libwebp_generated_bindings.dart' as libwebp;

final Pointer<NativeFunction<bindings.NativeWebPMemoryWrite>> webPMemoryWritePtr = bindings.addresses.WebPMemoryWrite;

class LibWebPVersions {
  final LibWebPFrameworkInfo decoder;
  final LibWebPFrameworkInfo encoder;
  final LibWebPFrameworkInfo mux;
  final LibWebPFrameworkInfo demux;

  LibWebPVersions._({required this.decoder, required this.encoder, required this.mux, required this.demux});

  factory LibWebPVersions.fromNative() {
    return LibWebPVersions._(
      decoder: _getVersion(libwebp.WebPGetDecoderVersion, 'decoder'),
      encoder: _getVersion(libwebp.WebPGetEncoderVersion, 'encoder'),
      mux: _getVersion(libwebp.WebPGetMuxVersion, 'mux'),
      demux: _getVersion(libwebp.WebPGetDemuxVersion, 'demux'),
    );
  }

  @override
  String toString() {
    return 'LibWebPVersions(decoder: $decoder, encoder: $encoder, mux: $mux, demux: $demux)';
  }

  static LibWebPFrameworkInfo _getVersion(int Function() f, String frameworkName) {
    try {
      return LibWebPFrameworkVersion(Version.fromInt(f()));
      // ignore: avoid_catching_errors
    } on ArgumentError catch (e) {
      return LibWebPFrameworkMissing(frameworkName, e);
    }
  }
}

class Version {
  final int major;
  final int minor;
  final int patch;

  const Version(this.major, this.minor, this.patch);

  factory Version.fromInt(int version) {
    return Version(version >> 16, (version >> 8) & 0xff, version & 0xff);
  }

  @override
  String toString() => '$major.$minor.$patch';
}

sealed class LibWebPFrameworkInfo {
  const LibWebPFrameworkInfo();
}

class LibWebPFrameworkVersion extends LibWebPFrameworkInfo {
  final Version version;

  const LibWebPFrameworkVersion(this.version);

  @override
  String toString() => version.toString();
}

class LibWebPFrameworkMissing extends LibWebPFrameworkInfo implements Exception {
  final String frameworkName;
  final ArgumentError error;

  const LibWebPFrameworkMissing(this.frameworkName, this.error);

  @override
  String toString() {
    return 'LibWebPFrameworkMissing: $frameworkName ($error)';
  }
}

/// Re-encodes [input] (still or animated) at [targetDimensions].
Uint8List resizeWebp(
  Uint8List input,
  ({int width, int height}) targetDimensions, {
  ResizeMode resizeMode = ResizeMode.stretch,
}) {
  final image = WebPImage(input);
  try {
    final encoder = WebPAnimEncoder(
      width: targetDimensions.width,
      height: targetDimensions.height,
      config: WebPConfig()..threadLevel = 1,
      resizeMode: resizeMode,
    );
    try {
      final List<Duration> durations = image.timings.value;
      // A still image has a single zero-length frame, which the encoder would skip.
      final WebPAnimationTiming timings = durations.length == 1 && durations.single == Duration.zero
          ? const ListWebPAnimationTiming([Duration(milliseconds: 100)])
          : image.timings;
      encoder.add(image, timings);
      final WebPData out = encoder.assemble();
      try {
        return Uint8List.fromList(out.asTypedList);
      } finally {
        out.free();
      }
    } finally {
      encoder.free();
    }
  } finally {
    image.free();
  }
}
