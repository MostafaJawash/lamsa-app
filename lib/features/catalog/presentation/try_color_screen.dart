import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:lamsa_app/core/platform/photo_capture.dart';
import 'package:lamsa_app/core/strings.dart';
import 'package:lamsa_app/core/theme/lamsa_colors.dart';
import 'package:lamsa_app/core/theme/spacing.dart';
import 'package:lamsa_app/core/widgets/app_messenger.dart';
import 'package:lamsa_app/features/catalog/data/try_on.dart';

/// Opens the camera and, once the shopper has a photo, the try-on screen.
/// Does nothing more when they cancel; says why when the camera is not
/// available (permission refused, no camera).
Future<void> startTryColor(BuildContext context, TryOnShade shade) async {
  final navigator = Navigator.of(context);
  final result = await PhotoCapture.take();
  final bytes = result.bytes;
  if (bytes != null) {
    await navigator.push<void>(
      MaterialPageRoute(
        builder: (_) => TryColorScreen(photo: bytes, shade: shade),
      ),
    );
    return;
  }
  showCaptureError(result.error);
}

void showCaptureError(PhotoCaptureError? error) {
  if (error == null) return;
  showToast(
    error == PhotoCaptureError.denied
        ? Strings.tryCameraDenied
        : Strings.tryCameraUnavailable,
  );
}

/// The shopper's photo with the shade painted on it as a "sticker" they
/// place by hand (drag, pinch, twist, or the buttons). Nothing is detected:
/// the color goes exactly where they put it.
class TryColorScreen extends StatefulWidget {
  const TryColorScreen({required this.photo, required this.shade, super.key});

  final Uint8List photo;
  final TryOnShade shade;

  @override
  State<TryColorScreen> createState() => _TryColorScreenState();
}

class _TryColorScreenState extends State<TryColorScreen> {
  late Uint8List _photo = widget.photo;
  late Future<ui.Image> _image = _decode(_photo);
  StickerPose _pose = const StickerPose();

  // The pose and focal point when the current gesture began.
  StickerPose _start = const StickerPose();
  Offset _startFocal = Offset.zero;

  static const _step = 1.15;
  static const _turn = math.pi / 12;

  Future<ui.Image> _decode(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    return frame.image;
  }

  Future<void> _retake() async {
    final result = await PhotoCapture.take();
    if (!mounted) return;
    final bytes = result.bytes;
    if (bytes == null) return showCaptureError(result.error);
    setState(() {
      _photo = bytes;
      _image = _decode(bytes);
      _pose = const StickerPose();
    });
  }

  void _adjust({double scale = 1, double rotate = 0}) => setState(
        () => _pose = _pose.copyWith(
          scale: _pose.scale * scale,
          rotation: _pose.rotation + rotate,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final c = context.lamsa;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(Strings.tryTitle(widget.shade.name))),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: FutureBuilder<ui.Image>(
                  key: ValueKey(_photo),
                  future: _image,
                  builder: (context, snap) {
                    if (snap.hasError) {
                      return const Padding(
                        padding: EdgeInsets.all(Spacing.pageGutter),
                        child: Text(Strings.tryPhotoBroken),
                      );
                    }
                    final image = snap.data;
                    if (image == null) return const CircularProgressIndicator();
                    return _canvas(image);
                  },
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Spacing.pageGutter,
                Spacing.sm,
                Spacing.pageGutter,
                0,
              ),
              child: Text(
                Strings.tryHint,
                textAlign: TextAlign.center,
                style: text.bodySmall!.copyWith(color: c.muted),
              ),
            ),
            Wrap(
              alignment: WrapAlignment.center,
              children: [
                IconButton(
                  key: const ValueKey('try-smaller'),
                  tooltip: Strings.trySmaller,
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: () => _adjust(scale: 1 / _step),
                ),
                IconButton(
                  key: const ValueKey('try-bigger'),
                  tooltip: Strings.tryBigger,
                  icon: const Icon(Icons.add_circle_outline),
                  onPressed: () => _adjust(scale: _step),
                ),
                IconButton(
                  key: const ValueKey('try-rotate-left'),
                  tooltip: Strings.tryRotateLeft,
                  icon: const Icon(Icons.rotate_left),
                  onPressed: () => _adjust(rotate: -_turn),
                ),
                IconButton(
                  key: const ValueKey('try-rotate-right'),
                  tooltip: Strings.tryRotateRight,
                  icon: const Icon(Icons.rotate_right),
                  onPressed: () => _adjust(rotate: _turn),
                ),
                IconButton(
                  key: const ValueKey('try-reset'),
                  tooltip: Strings.tryReset,
                  icon: const Icon(Icons.restart_alt),
                  onPressed: () => setState(() => _pose = const StickerPose()),
                ),
                IconButton(
                  key: const ValueKey('try-retake'),
                  tooltip: Strings.tryRetake,
                  icon: const Icon(Icons.photo_camera_outlined),
                  onPressed: _retake,
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: Spacing.md),
              child: Text(
                Strings.tryDisclaimer,
                style: text.labelSmall!.copyWith(color: c.muted),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _canvas(ui.Image image) {
    return AspectRatio(
      aspectRatio: image.width / image.height,
      child: LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest;
          Offset norm(Offset p) => Offset(p.dx / size.width, p.dy / size.height);
          return GestureDetector(
            key: const ValueKey('try-canvas'),
            behavior: HitTestBehavior.opaque,
            onScaleStart: (d) {
              _start = _pose;
              _startFocal = d.localFocalPoint;
            },
            onScaleUpdate: (d) => setState(
              () => _pose = _start.gesture(
                focalDelta: norm(d.localFocalPoint - _startFocal),
                scaleFactor: d.scale,
                rotationDelta: d.rotation,
              ),
            ),
            child: CustomPaint(
              key: const ValueKey('try-painter'),
              size: size,
              painter: TryOnPainter(
                image: image,
                color: widget.shade.color,
                pose: _pose,
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Paints the photo, then the shade smear over it. The smear is drawn with
/// `multiply` and some transparency so the skin's texture shows through,
/// the way a swatch on a hand looks.
class TryOnPainter extends CustomPainter {
  const TryOnPainter({
    required this.image,
    required this.color,
    required this.pose,
  });

  final ui.Image image;
  final Color color;
  final StickerPose pose;

  /// Half-width of the smear at scale 1, as a share of the photo's width.
  static const baseRadius = 0.16;
  static const opacity = 0.8;

  /// The smear: a soft, slightly lopsided elongated blob around the origin,
  /// [radius] pixels wide at its widest.
  static Path blob(double radius) {
    final w = radius;
    final h = radius * 0.62;
    return Path()
      ..moveTo(-w, 0)
      ..cubicTo(-w, -h * 1.15, -w * 0.35, -h * 1.25, w * 0.1, -h)
      ..cubicTo(w * 0.7, -h * 0.8, w, -h * 0.4, w, 0.05 * h)
      ..cubicTo(w * 0.95, h * 0.9, w * 0.35, h * 1.1, -w * 0.2, h * 0.95)
      ..cubicTo(-w * 0.8, h * 0.85, -w, h * 0.5, -w, 0)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      Offset.zero & size,
      Paint()..filterQuality = FilterQuality.medium,
    );
    canvas
      ..save()
      ..translate(pose.center.dx * size.width, pose.center.dy * size.height)
      ..rotate(pose.rotation)
      ..scale(pose.scale);
    canvas.drawPath(
      blob(size.width * baseRadius),
      Paint()
        ..color = color.withValues(alpha: opacity)
        ..blendMode = BlendMode.multiply
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5)
        ..isAntiAlias = true,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(TryOnPainter old) =>
      old.image != image || old.color != color || old.pose != pose;
}
