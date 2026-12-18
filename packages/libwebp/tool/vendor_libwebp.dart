import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:libwebp/src/libwebp_source.dart';

const _sourceDirs = ['src/dec', 'src/demux', 'src/dsp', 'src/enc', 'src/mux', 'src/utils', 'src/webp', 'sharpyuv'];
const _legalFiles = ['COPYING', 'PATENTS', 'AUTHORS'];

/// Replaces `third_party/libwebp` with the C sources of the release pinned in `lib/src/libwebp_source.dart`.
Future<void> main() async {
  final packageRoot = File.fromUri(Platform.script).parent.parent;
  final url = Uri.https(
    'storage.googleapis.com',
    '/downloads.webmproject.org/releases/webp/libwebp-$libwebpVersion.tar.gz',
  );

  stdout.writeln('Downloading $url');
  final client = HttpClient();
  final List<int> tarball;
  try {
    final response = await (await client.getUrl(url)).close();
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException('HTTP ${response.statusCode}', uri: url);
    }
    tarball = await response.fold(<int>[], (acc, chunk) => acc..addAll(chunk));
  } finally {
    client.close();
  }

  final digest = sha256.convert(tarball).toString();
  if (digest != libwebpSha256) {
    stderr.writeln('SHA-256 mismatch for $url\n  expected $libwebpSha256\n  actual   $digest');
    exit(1);
  }

  final temp = Directory.systemTemp.createTempSync('libwebp_vendor');
  try {
    final archive = File('${temp.path}/libwebp.tar.gz')..writeAsBytesSync(tarball);
    final tar = Process.runSync('tar', ['-xzf', archive.path, '-C', temp.path]);
    if (tar.exitCode != 0) {
      stderr.writeln('tar failed: ${tar.stderr}');
      exit(1);
    }
    final extracted = Directory('${temp.path}/libwebp-$libwebpVersion');

    final dest = Directory('${packageRoot.path}/third_party/libwebp');
    if (dest.existsSync()) {
      dest.deleteSync(recursive: true);
    }

    var count = 0;
    for (final dir in _sourceDirs) {
      for (final entity in Directory('${extracted.path}/$dir').listSync()) {
        final name = entity.uri.pathSegments.last;
        if (entity is File && (name.endsWith('.c') || name.endsWith('.h'))) {
          entity.copySync((File('${dest.path}/$dir/$name')..parent.createSync(recursive: true)).path);
          count++;
        }
      }
    }
    for (final name in _legalFiles) {
      File('${extracted.path}/$name').copySync('${dest.path}/$name');
    }
    stdout.writeln('Vendored $count files of libwebp $libwebpVersion into ${dest.path}');
  } finally {
    temp.deleteSync(recursive: true);
  }
}
