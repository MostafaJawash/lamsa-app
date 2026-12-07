import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:ui' show Rect;

import 'package:flutter_test/flutter_test.dart';
import 'package:lamsa_app/core/platform/share_service.dart';

void main() {
  late Directory tmp;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('lamsa_share_image_test');
    ShareService.tempDir = () async => tmp;
  });

  tearDown(() {
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
    ShareService.fileSharer = (text, path, {origin}) async {};
  });

  final png = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 1, 2, 3]);

  test('writes a .png in the temp folder, shares it with the text, removes it',
      () async {
    String? text;
    String? path;
    Rect? seenOrigin;
    Uint8List? bytesAtShare;
    ShareService.fileSharer = (t, p, {origin}) async {
      text = t;
      path = p;
      seenOrigin = origin;
      bytesAtShare = File(p).readAsBytesSync();
    };
    const box = Rect.fromLTWH(1, 2, 3, 4);
    expect(await ShareService.shareImage('نص', png, origin: box), isTrue);

    expect(text, 'نص');
    expect(seenOrigin, box);
    expect(path, endsWith('.png'));
    expect(path, startsWith(tmp.path));
    expect(bytesAtShare, png);
    expect(File(path!).existsSync(), isFalse); // cleaned up
    expect(tmp.listSync(), isEmpty);
  });

  test('two shares never reuse a file name', () async {
    final paths = <String>[];
    ShareService.fileSharer = (t, p, {origin}) async => paths.add(p);
    await ShareService.shareImage('a', png);
    await ShareService.shareImage('b', png);
    expect(paths.toSet(), hasLength(2));
  });

  test('a failing share sheet gives false and still removes the file',
      () async {
    ShareService.fileSharer = (t, p, {origin}) async => throw StateError('x');
    expect(await ShareService.shareImage('a', png), isFalse);
    expect(tmp.listSync(), isEmpty);
  });

  test('a missing temp folder gives false', () async {
    ShareService.tempDir = () async => throw StateError('no tmp');
    var shared = false;
    ShareService.fileSharer = (t, p, {origin}) async => shared = true;
    expect(await ShareService.shareImage('a', png), isFalse);
    expect(shared, isFalse);
  });

  test('a temp folder that does not exist gives false, not a crash', () async {
    ShareService.tempDir = () async => Directory('${tmp.path}/nope/nope');
    expect(await ShareService.shareImage('a', png), isFalse);
  });

  group('shareProduct (always the product picture)', () {
    Future<Uint8List> pngBytes() async {
      final rec = ui.PictureRecorder();
      ui.Canvas(rec).drawRect(
        const Rect.fromLTWH(0, 0, 12, 8),
        ui.Paint()..color = const ui.Color(0xFF336699),
      );
      final image = await rec.endRecording().toImage(12, 8);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      return data!.buffer.asUint8List();
    }

    late List<String> fetched;
    late List<String> texts;
    late List<({String text, String path, Uint8List bytes})> files;

    setUp(() {
      fetched = [];
      texts = [];
      files = [];
      ShareService.imageFetcher = (url) async {
        fetched.add(url);
        return pngBytes();
      };
      ShareService.sharer = (text, {origin}) async => texts.add(text);
      ShareService.fileSharer = (text, path, {origin}) async {
        files.add((text: text, path: path, bytes: File(path).readAsBytesSync()));
      };
    });

    test('downloads the product picture and shares it with the text', () async {
      const box = Rect.fromLTWH(1, 2, 3, 4);
      expect(
        await ShareService.shareProduct('نص', 'https://x.y/a.webp', origin: box),
        isTrue,
      );
      expect(fetched, ['https://x.y/a.webp']);
      expect(texts, isEmpty); // one share, with the file
      expect(files, hasLength(1));
      expect(files.single.text, 'نص');
      expect(files.single.path, endsWith('.png'));
      // It is a PNG of the picture that was downloaded.
      expect(files.single.bytes.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
      final img = (await (await ui.instantiateImageCodec(files.single.bytes))
              .getNextFrame())
          .image;
      expect((img.width, img.height), (12, 8));
      // Temporary file removed afterwards.
      expect(File(files.single.path).existsSync(), isFalse);
      expect(tmp.listSync(), isEmpty);
    });

    test('no picture: only the text is shared, nothing is downloaded', () async {
      expect(await ShareService.shareProduct('نص', null), isTrue);
      expect(fetched, isEmpty);
      expect(files, isEmpty);
      expect(texts, ['نص']);
    });

    test('a picture that cannot be downloaded: text only, not an error',
        () async {
      ShareService.imageFetcher = (url) async => throw StateError('offline');
      expect(await ShareService.shareProduct('نص', 'https://x.y/a.webp'), isTrue);
      expect(files, isEmpty);
      expect(texts, ['نص']);
    });

    test('bytes that are not a picture: text only', () async {
      ShareService.imageFetcher = (url) async => Uint8List.fromList([1, 2, 3]);
      expect(await ShareService.shareProduct('نص', 'https://x.y/a.webp'), isTrue);
      expect(files, isEmpty);
      expect(texts, ['نص']);
    });

    test('an empty download: text only', () async {
      ShareService.imageFetcher = (url) async => Uint8List(0);
      expect(await ShareService.shareProduct('نص', 'https://x.y/a.webp'), isTrue);
      expect(texts, ['نص']);
    });

    test('the text-only share failing gives false', () async {
      ShareService.sharer = (text, {origin}) async => throw StateError('x');
      expect(await ShareService.shareProduct('نص', null), isFalse);
    });

    test('the file share failing gives false and cleans up', () async {
      ShareService.fileSharer = (t, p, {origin}) async => throw StateError('x');
      expect(await ShareService.shareProduct('نص', 'https://x.y/a.png'), isFalse);
      expect(tmp.listSync(), isEmpty);
    });
  });
}
