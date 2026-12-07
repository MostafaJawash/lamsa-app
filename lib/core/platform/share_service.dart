import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';
import 'package:share_plus/share_plus.dart';

/// Hands text to the device's own share sheet (WhatsApp, Instagram, ...
/// whatever is installed). The sharer is a field so tests can replace it.
abstract final class ShareService {
  static Future<void> Function(String text, {Rect? origin}) sharer = _share;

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

  static Future<void> _share(String text, {Rect? origin}) async {
    // iPad anchors the share popover to [origin]; other devices ignore it.
    await SharePlus.instance.share(
      ShareParams(text: text, sharePositionOrigin: origin),
    );
  }
}
