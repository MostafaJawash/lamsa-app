import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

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
}
