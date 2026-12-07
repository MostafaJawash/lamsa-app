import 'dart:io';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:lamsa_app/core/network/app_env.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Hands text (and the product's picture) to the device's own share sheet
/// (WhatsApp, Instagram, ... whatever is installed). The platform calls are
/// fields so tests can replace them.
abstract final class ShareService {
  static Future<void> Function(String text, {ui.Rect? origin}) sharer = _share;

  /// Shares [text] together with the image file at `path`.
  static Future<void> Function(String text, String path, {ui.Rect? origin})
      fileSharer = _shareFile;

  /// Where the temporary image is written.
  static Future<Directory> Function() tempDir = getTemporaryDirectory;

  /// Downloads a product picture.
  static Future<Uint8List> Function(String url) imageFetcher = _fetch;

  /// Returns false when the share sheet could not be opened.
  static Future<bool> share(String text, {ui.Rect? origin}) async {
    try {
      await sharer(text, origin: origin);
      return true;
    } on Object catch (e) {
      debugPrint('[share] could not share: $e');
      return false;
    }
  }

  /// Shares a product: [text] with its picture at [imageUrl] attached. When
  /// there is no picture, or it cannot be downloaded or read, only the text
  /// is shared. Returns false only when the share sheet itself failed.
  static Future<bool> shareProduct(
    String text,
    String? imageUrl, {
    ui.Rect? origin,
  }) async {
    if (imageUrl != null) {
      final png = await _pngOf(imageUrl);
      if (png != null) return shareImage(text, png, origin: origin);
    }
    return share(text, origin: origin);
  }

  /// Writes [png] to a temporary file, shares it with [text], and removes the
  /// file afterwards. Returns false when any step failed.
  static Future<bool> shareImage(
    String text,
    Uint8List png, {
    ui.Rect? origin,
  }) async {
    File? file;
    try {
      final dir = await tempDir();
      file = File(
        '${dir.path}${Platform.pathSeparator}'
        'lamsa-product-${DateTime.now().microsecondsSinceEpoch}.png',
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

  /// The picture as PNG (the product's WebP is not understood by every app,
  /// and some treat WebP as a sticker), or null when it can't be had.
  static Future<Uint8List?> _pngOf(String url) async {
    try {
      final bytes = await imageFetcher(url);
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final data = await frame.image.toByteData(format: ui.ImageByteFormat.png);
      return data?.buffer.asUint8List();
    } on Object catch (e) {
      debugPrint('[share] could not get the product picture: $e');
      return null;
    }
  }

  static Future<Uint8List> _fetch(String url) async {
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 20),
        responseType: ResponseType.bytes,
      ),
    );
    final response = await dio.get<List<int>>(AppEnv.resolveMediaUrl(url));
    return Uint8List.fromList(response.data ?? const []);
  }

  static Future<void> _share(String text, {ui.Rect? origin}) async {
    // iPad anchors the share popover to [origin]; other devices ignore it.
    await SharePlus.instance.share(
      ShareParams(text: text, sharePositionOrigin: origin),
    );
  }

  static Future<void> _shareFile(
    String text,
    String path, {
    ui.Rect? origin,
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
