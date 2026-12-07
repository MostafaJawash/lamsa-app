import 'dart:io';
import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Hands text (and optionally an image) to the device's own share sheet
/// (WhatsApp, Instagram, ... whatever is installed). The platform calls are
/// fields so tests can replace them.
abstract final class ShareService {
  static Future<void> Function(String text, {Rect? origin}) sharer = _share;

  /// Shares [text] together with the image file at `path`.
  static Future<void> Function(String text, String path, {Rect? origin})
      fileSharer = _shareFile;

  /// Where the temporary image is written.
  static Future<Directory> Function() tempDir = getTemporaryDirectory;

  /// Returns false when the share sheet could not be opened.
  static Future<bool> share(String text, {Rect? origin}) async {
    try {
      await sharer(text, origin: origin);
      return true;
    } on Object catch (e) {
      debugPrint('[share] could not share: $e');
      return false;
    }
  }

  /// Writes [png] to a temporary file, shares it with [text], and removes the
  /// file afterwards. Returns false when any step failed.
  static Future<bool> shareImage(
    String text,
    Uint8List png, {
    Rect? origin,
  }) async {
    File? file;
    try {
      final dir = await tempDir();
      file = File(
        '${dir.path}${Platform.pathSeparator}'
        'lamsa-try-on-${DateTime.now().microsecondsSinceEpoch}.png',
      );
      await file.writeAsBytes(png, flush: true);
      await fileSharer(text, file.path, origin: origin);
      return true;
    } on Object catch (e) {
      debugPrint('[share] could not share the image: $e');
      return false;
    } finally {
      try {
        if (file != null) await file.delete();
      } on FileSystemException {
        // Never written (or already gone): nothing to clean up.
      } on Object catch (e) {
        debugPrint('[share] could not remove ${file?.path}: $e');
      }
    }
  }

  static Future<void> _share(String text, {Rect? origin}) async {
    // iPad anchors the share popover to [origin]; other devices ignore it.
    await SharePlus.instance.share(
      ShareParams(text: text, sharePositionOrigin: origin),
    );
  }

  static Future<void> _shareFile(
    String text,
    String path, {
    Rect? origin,
  }) async {
    await SharePlus.instance.share(
      ShareParams(
        text: text,
        files: [XFile(path, mimeType: 'image/png')],
        sharePositionOrigin: origin,
      ),
    );
  }
}
