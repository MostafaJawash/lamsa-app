import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lamsa_app/core/platform/photo_capture.dart';
import 'package:lamsa_app/core/platform/share_service.dart';

void main() {
  group('ShareService', () {
    test('hands the text and the anchor to the sharer', () async {
      String? text;
      Rect? seen;
      ShareService.sharer = (t, {origin}) async {
        text = t;
        seen = origin;
      };
      const box = Rect.fromLTWH(1, 2, 3, 4);
      expect(await ShareService.share('مرحبا', origin: box), isTrue);
      expect(text, 'مرحبا');
      expect(seen, box);
    });

    test('a sharer that throws gives false, not an exception', () async {
      ShareService.sharer = (t, {origin}) async => throw StateError('x');
      expect(await ShareService.share('a'), isFalse);
    });
  });

  group('PhotoCaptureResult', () {
    test('photo, cancelled and failed are told apart', () {
      final photo = PhotoCaptureResult.photo(Uint8List.fromList([1]));
      expect(photo.isPhoto, isTrue);
      expect(photo.error, isNull);
      const cancelled = PhotoCaptureResult.cancelled();
      expect(cancelled.isPhoto, isFalse);
      expect(cancelled.error, isNull);
      const failed = PhotoCaptureResult.failed(PhotoCaptureError.denied);
      expect(failed.isPhoto, isFalse);
      expect(failed.error, PhotoCaptureError.denied);
    });

    test('PhotoCapture.take goes through the replaceable taker', () async {
      PhotoCapture.taker = () async => const PhotoCaptureResult.cancelled();
      expect((await PhotoCapture.take()).isPhoto, isFalse);
    });
  });
}
