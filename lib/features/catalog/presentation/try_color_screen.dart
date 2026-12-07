import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show debugPrint, listEquals;
import 'package:flutter/material.dart';
import 'package:lamsa_app/core/platform/photo_capture.dart';
import 'package:lamsa_app/core/platform/share_service.dart';
import 'package:lamsa_app/core/strings.dart';
import 'package:lamsa_app/core/theme/lamsa_colors.dart';
import 'package:lamsa_app/core/theme/spacing.dart';
import 'package:lamsa_app/core/widgets/app_messenger.dart';
import 'package:lamsa_app/features/catalog/data/try_on.dart';
import 'package:lamsa_app/features/catalog/presentation/widgets/round_thumb.dart';

/// Opens the camera and, once the shopper has a photo, the try-on screen.
/// Does nothing more when they cancel; says why when the camera is not
/// available (permission refused, no camera).
///
/// [shades] are the colors the shopper can add as stripes, [initial] the one
/// they came with (placed first), and [shareText] goes with the photo when
/// they share the result.
Future<void> startTryColor(
  BuildContext context, {
  required List<TryOnShade> shades,
  required TryOnShade initial,
  String shareText = '',
}) async {
  final navigator = Navigator.of(context);
  final result = await PhotoCapture.take();
  final bytes = result.bytes;
  if (bytes != null) {
    await navigator.push<void>(
      MaterialPageRoute(
        builder: (_) => TryColorScreen(
          photo: bytes,
          shades: shades,
          initial: initial,
          shareText: shareText,
        ),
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

/// The shopper's photo with colored stripes painted on it, placed by hand
/// (drag, pinch, twist, or the buttons). One stripe per color of the product,
/// added from the swatch row, each moved, sized and removed on its own.
/// Nothing is detected: a stripe goes exactly where the shopper puts it.
class TryColorScreen extends StatefulWidget {
  const TryColorScreen({
    required this.photo,
    required this.shades,
    required this.initial,
    this.shareText = '',
    super.key,
  });

  final Uint8List photo;

  /// The colors offered in the swatch row.
  final List<TryOnShade> shades;

  /// The color whose stripe is on the photo from the start.
  final TryOnShade initial;

  /// The message shared together with the photo.
  final String shareText;

  @override
  State<TryColorScreen> createState() => _TryColorScreenState();
}

class _TryColorScreenState extends State<TryColorScreen> {
  late Uint8List _photo = widget.photo;
  late Future<ui.Image> _image = _decode(_photo);
  ui.Image? _decoded;

  late List<Stripe> _stripes = [Stripe.inSlot(widget.initial, 0)];
  int? _selected = 0;
  bool _sharing = false;

  // The pose when the current gesture began.
  StickerPose _start = const StickerPose();
  Offset _startFocal = Offset.zero;

  static const _step = 1.15;
  static const _turn = math.pi / 12;

  /// Extra touch area around a thin stripe, in pixels.
  static const _slop = 20.0;
  static const _badge = 28.0;

  Future<ui.Image> _decode(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    if (mounted && bytes == _photo) setState(() => _decoded = frame.image);
    return frame.image;
  }

  Future<void> _retake() async {
    final result = await PhotoCapture.take();
    if (!mounted) return;
    final bytes = result.bytes;
    if (bytes == null) return showCaptureError(result.error);
    setState(() {
      _photo = bytes;
      _decoded = null;
      _image = _decode(bytes);
      // The stripes stay, back in their default places on the new photo.
      _stripes = [for (final s in _stripes) s.reset()];
    });
  }

  /// A shade already on the photo is only selected; else its stripe is added.
  void _addOrSelect(TryOnShade shade) {
    final i = _stripes.indexWhere((s) => s.shade == shade);
    setState(() {
      if (i >= 0) {
        _selected = i;
      } else {
        _stripes = [..._stripes, Stripe.inSlot(shade, freeSlot(_stripes))];
        _selected = _stripes.length - 1;
      }
    });
  }

  void _remove(int index) => setState(() {
        _stripes = [..._stripes]..removeAt(index);
        _selected = _stripes.isEmpty ? null : math.min(index, _stripes.length - 1);
      });

  void _poseSelected(StickerPose Function(StickerPose) change) {
    final i = _selected;
    if (i == null) return;
    setState(() {
      _stripes = [..._stripes];
      _stripes[i] = _stripes[i].withPose(change(_stripes[i].pose));
    });
  }

  void _adjust({double scale = 1, double rotate = 0}) => _poseSelected(
        (p) => p.copyWith(
          scale: p.scale * scale,
          rotation: p.rotation + rotate,
        ),
      );

  Future<void> _share(BuildContext context) async {
    final image = _decoded;
    if (image == null || _sharing) return;
    final box = context.findRenderObject() as RenderBox?;
    final origin = box != null && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
    setState(() => _sharing = true);
    var ok = false;
    try {
      final png = await renderTryOnPng(image, _stripes);
      ok = await ShareService.shareImage(widget.shareText, png, origin: origin);
    } on Object catch (e) {
      debugPrint('[try-on] could not render the photo: $e');
    }
    if (mounted) setState(() => _sharing = false);
    if (!ok) showToast(Strings.tryShareFailed);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.lamsa;
    final text = Theme.of(context).textTheme;
    final has = _selected != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(Strings.tryTitle(widget.initial.name)),
        actions: [
          Builder(
            builder: (context) => IconButton(
              key: const ValueKey('try-share'),
              tooltip: Strings.tryShare,
              icon: const Icon(Icons.ios_share),
              onPressed:
                  _decoded == null || _sharing ? null : () => _share(context),
            ),
          ),
        ],
      ),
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
            const SizedBox(height: Spacing.sm),
            _ShadeTray(
              shades: widget.shades,
              onPhoto: {for (final s in _stripes) s.shade},
              selected: has ? _stripes[_selected!].shade : null,
              onTap: _addOrSelect,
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
                  onPressed: has ? () => _adjust(scale: 1 / _step) : null,
                ),
                IconButton(
                  key: const ValueKey('try-bigger'),
                  tooltip: Strings.tryBigger,
                  icon: const Icon(Icons.add_circle_outline),
                  onPressed: has ? () => _adjust(scale: _step) : null,
                ),
                IconButton(
                  key: const ValueKey('try-rotate-left'),
                  tooltip: Strings.tryRotateLeft,
                  icon: const Icon(Icons.rotate_left),
                  onPressed: has ? () => _adjust(rotate: -_turn) : null,
                ),
                IconButton(
                  key: const ValueKey('try-rotate-right'),
                  tooltip: Strings.tryRotateRight,
                  icon: const Icon(Icons.rotate_right),
                  onPressed: has ? () => _adjust(rotate: _turn) : null,
                ),
                IconButton(
                  key: const ValueKey('try-reset'),
                  tooltip: Strings.tryReset,
                  icon: const Icon(Icons.restart_alt),
                  onPressed: has
                      ? () => _poseSelected((_) => StickerPose.slot(_stripes[_selected!].slot))
                      : null,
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
          return Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  key: const ValueKey('try-canvas'),
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (d) {
                    final hit =
                        stripeAt(_stripes, d.localPosition, size, slop: _slop);
                    if (hit != null) setState(() => _selected = hit);
                  },
                  onScaleStart: (d) {
                    // Touching a stripe selects it; touching elsewhere keeps
                    // the current one.
                    final hit =
                        stripeAt(_stripes, d.localFocalPoint, size, slop: _slop);
                    if (hit != null) setState(() => _selected = hit);
                    final i = _selected;
                    if (i != null) _start = _stripes[i].pose;
                    _startFocal = d.localFocalPoint;
                  },
                  onScaleUpdate: (d) {
                    if (_selected == null) return;
                    final base = _start;
                    _poseSelected(
                      (_) => base.gesture(
                        focalDelta: norm(d.localFocalPoint - _startFocal),
                        scaleFactor: d.scale,
                        rotationDelta: d.rotation,
                      ),
                    );
                  },
                  child: CustomPaint(
                    key: const ValueKey('try-painter'),
                    size: size,
                    painter: TryOnPainter(
                      image: image,
                      stripes: _stripes,
                      selected: _selected,
                    ),
                  ),
                ),
              ),
              if (_selected case final i?) _removeBadge(i, size),
            ],
          );
        },
      ),
    );
  }

  /// The ✕ at the end of the selected stripe: removes just that stripe.
  Widget _removeBadge(int index, Size size) {
    final pose = _stripes[index].pose;
    final reach = stripeHalfLength * size.width * pose.scale;
    final end = Offset(
      pose.center.dx * size.width + reach * math.cos(pose.rotation),
      pose.center.dy * size.height + reach * math.sin(pose.rotation),
    );
    final left = (end.dx - _badge / 2).clamp(0.0, size.width - _badge);
    final top = (end.dy - _badge / 2).clamp(0.0, size.height - _badge);
    return Positioned(
      left: left,
      top: top,
      child: SizedBox.square(
        dimension: _badge,
        child: IconButton.filled(
          key: const ValueKey('stripe-remove'),
          tooltip: Strings.tryRemoveStripe,
          padding: EdgeInsets.zero,
          iconSize: 16,
          onPressed: () => _remove(index),
          icon: const Icon(Icons.close),
        ),
      ),
    );
  }
}

/// The circular swatches under the photo, styled like the gallery's round
/// thumbnails. Tapping one adds that color's stripe (or selects it when it is
/// already on the photo); a check marks the colors on the photo.
class _ShadeTray extends StatelessWidget {
  const _ShadeTray({
    required this.shades,
    required this.onPhoto,
    required this.selected,
    required this.onTap,
  });

  final List<TryOnShade> shades;
  final Set<TryOnShade> onPhoto;
  final TryOnShade? selected;
  final ValueChanged<TryOnShade> onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
      child: ThumbPill(
        key: const ValueKey('shade-tray'),
        child: SizedBox(
          height: RoundThumb.diameter,
          child: ListView.separated(
            shrinkWrap: true,
            scrollDirection: Axis.horizontal,
            itemCount: shades.length,
            separatorBuilder: (_, _) => const SizedBox(width: Spacing.sm),
            itemBuilder: (_, i) {
              final shade = shades[i];
              final color = shade.color;
              return Tooltip(
                message: Strings.tryAddColor(shade.name),
                child: GestureDetector(
                  key: ValueKey('shade-${shade.name}'),
                  onTap: () => onTap(shade),
                  child: RoundThumb(
                    selected: shade == selected,
                    child: ColoredBox(
                      color: color,
                      child: onPhoto.contains(shade)
                          ? Icon(
                              Icons.check,
                              size: 20,
                              color: color.computeLuminance() > .5
                                  ? Colors.black87
                                  : Colors.white,
                            )
                          : null,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Paints the photo, then every stripe over it. A stripe is drawn with
/// `multiply` and some transparency so the skin's texture shows through, the
/// way a swatch on a hand looks. The [selected] stripe gets an outline, which
/// is only for the screen: the shared image is rendered without one.
class TryOnPainter extends CustomPainter {
  const TryOnPainter({
    required this.image,
    required this.stripes,
    this.selected,
  });

  final ui.Image image;
  final List<Stripe> stripes;
  final int? selected;

  static const opacity = 0.8;

  /// A swatch stroke around the origin: a long thin capsule, [halfLength]
  /// pixels from the middle to each tip and [halfThickness] to each side.
  static Path stripe(double halfLength, double halfThickness) {
    final l = halfLength;
    final t = halfThickness;
    return Path()
      ..moveTo(-l, 0)
      ..cubicTo(-l, -t * 0.75, -l * 0.8, -t, -l * 0.45, -t)
      ..lineTo(l * 0.45, -t)
      ..cubicTo(l * 0.8, -t, l, -t * 0.75, l, 0)
      ..cubicTo(l, t * 0.75, l * 0.8, t, l * 0.45, t)
      ..lineTo(-l * 0.45, t)
      ..cubicTo(-l * 0.8, t, -l, t * 0.75, -l, 0)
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
    final path = stripe(
      size.width * stripeHalfLength,
      size.width * stripeHalfThickness,
    );
    // The edge softness scales with the photo, so a large render looks the
    // same as the screen.
    final blur = size.width * 0.004;
    for (var i = 0; i < stripes.length; i++) {
      final s = stripes[i];
      canvas
        ..save()
        ..translate(
          s.pose.center.dx * size.width,
          s.pose.center.dy * size.height,
        )
        ..rotate(s.pose.rotation)
        ..scale(s.pose.scale);
      canvas.drawPath(
        path,
        Paint()
          ..color = s.shade.color.withValues(alpha: opacity)
          ..blendMode = BlendMode.multiply
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur)
          ..isAntiAlias = true,
      );
      if (i == selected) {
        canvas
          ..drawPath(
            path,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 4 / s.pose.scale
              ..color = Colors.black26,
          )
          ..drawPath(
            path,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2 / s.pose.scale
              ..color = Colors.white,
          );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(TryOnPainter old) =>
      old.image != image ||
      old.selected != selected ||
      !listEquals(old.stripes, stripes);
}

/// The photo with its stripes (and no selection outline) as PNG bytes, at the
/// photo's own resolution: what gets shared.
Future<Uint8List> renderTryOnPng(ui.Image image, List<Stripe> stripes) async {
  final size = Size(image.width.toDouble(), image.height.toDouble());
  final recorder = ui.PictureRecorder();
  TryOnPainter(image: image, stripes: stripes).paint(Canvas(recorder), size);
  final picture = recorder.endRecording();
  final rendered = await picture.toImage(image.width, image.height);
  final data = await rendered.toByteData(format: ui.ImageByteFormat.png);
  if (data == null) throw StateError('could not encode the photo');
  return data.buffer.asUint8List();
}
