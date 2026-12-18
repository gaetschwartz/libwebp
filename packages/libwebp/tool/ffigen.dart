import 'dart:io';

import 'package:ffigen/ffigen.dart';

const _headers = ['decode.h', 'demux.h', 'encode.h', 'mux.h', 'mux_types.h', 'types.h'];
const _symbolAddresses = {
  'WebPAnimDecoderDelete',
  'WebPAnimEncoderDelete',
  'WebPDemuxReleaseIterator',
  'WebPFree',
  'WebPMemoryWrite',
  'WebPMuxDelete',
};

/// Regenerates `lib/src/libwebp_generated_bindings.dart` from the vendored libwebp headers.
Future<void> main() async {
  final packageRoot = Platform.script.resolve('../');
  final headerDir = packageRoot.resolve('third_party/libwebp/src/webp/');

  await FfiGenerator(
    input: Input(
      entryPoints: [for (final header in _headers) headerDir.resolve(header)],
      include: (header) => header.toFilePath().startsWith(headerDir.toFilePath()),
    ),
    output: Output(
      dart: DartOutput(path: packageRoot.resolve('lib/src/libwebp_generated_bindings.dart')),
      style: const NativeExternalBindings(assetId: 'package:libwebp/src/libwebp_generated_bindings.dart'),
      commentType: const CommentType(CommentStyle.any, CommentLength.full),
    ),
    visitors: [
      Visitor(
        func: (node) {
          node.isIncluded = node.originalName.startsWith('WebP');
          if (_symbolAddresses.contains(node.originalName)) {
            node.exposeSymbolAddress = true;
            node.generateTypedefs = true;
          }
        },
        struct: (node) => node.isIncluded = true,
        union: (node) => node.isIncluded = true,
        enumClass: (node) {
          node.isIncluded = true;
          node.style = EnumStyle.intConstants;
          // libwebp enums only hold small non-negative values, which every supported compiler stores as int.
          node.silenceWarning = true;
        },
        unnamedEnumConstant: (node) => node.isIncluded = true,
        macroConstant: (node) => node.isIncluded = true,
        typealias: (node) => node.isIncluded = TypealiasInclude.ifUsed,
      ),
    ],
  ).generate();
}
