import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

/// Why a photo could not be taken (as opposed to the shopper cancelling).
enum PhotoCaptureError { denied, unavailable }

final class PhotoCaptureResult {
  const PhotoCaptureResult.photo(Uint8List this.bytes) : error = null;
  const PhotoCaptureResult.cancelled() : bytes = null, error = null;
  const PhotoCaptureResult.failed(PhotoCaptureError this.error) : bytes = null;

  final Uint8List? bytes;
  final PhotoCaptureError? error;

  bool get isPhoto => bytes != null;
}

/// Opens the system camera for one photo. The OS asks for the camera
/// permission itself; a refusal comes back as [PhotoCaptureError.denied]. The
/// taker is a field so tests can replace it.
abstract final class PhotoCapture {
  static Future<PhotoCaptureResult> Function() taker = _take;

  static Future<PhotoCaptureResult> take() => taker();

  static Future<PhotoCaptureResult> _take() async {
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.camera,
        // A phone photo is far larger than the screen needs.
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 90,
        requestFullMetadata: false,
      );
      if (file == null) return const PhotoCaptureResult.cancelled();
      return PhotoCaptureResult.photo(await file.readAsBytes());
    } on Object catch (e) {
      debugPrint('[camera] could not take a photo: $e');
      final denied = e.toString().contains('access_denied') ||
          e.toString().toLowerCase().contains('permission');
      return PhotoCaptureResult.failed(
        denied ? PhotoCaptureError.denied : PhotoCaptureError.unavailable,
      );
    }
  }
}
