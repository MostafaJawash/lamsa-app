import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:lamsa_app/core/platform/photo_capture.dart';
import 'package:lamsa_app/core/platform/share_service.dart';
import 'package:lamsa_app/core/strings.dart';
import 'package:lamsa_app/core/theme/lamsa_colors.dart';
import 'package:lamsa_app/core/theme/spacing.dart';
import 'package:lamsa_app/core/widgets/app_messenger.dart';
import 'package:lamsa_app/core/widgets/share_icon.dart';
import 'package:lamsa_app/features/catalog/data/try_on.dart';
import 'package:lamsa_app/features/catalog/presentation/widgets/round_thumb.dart';

/// Opens the camera and, once the shopper has a photo, the try-on screen.
/// Does nothing more when they cancel; says why when the camera is not
/// available (permission refused, no camera).
///
/// [shades] are the colors the shopper can paint, [initial] the one whose
/// brush is loaded first, and [shareText] / [shareImageUrl] what the share
/// action sends (the product's message and its own picture).
Future<void> startTryColor(
  BuildContext context, {
  required List<TryOnShade> shades,
  required TryOnShade initial,
  String shareText = '',
  String? shareImageUrl,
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
          shareImageUrl: shareImageUrl,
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

/// The shopper's photo with colors painted on it by hand. Picking a color in
/// the swatch row loads the brush: the next drag across the photo paints a
/// stroke of that color exactly where the finger goes. A painted stroke is
/// then moved (drag), resized and turned (pinch, twist or the buttons) and
/// removed (the ✕) on its own; one stroke per color, so several colors can be
/// compared side by side. Nothing is detected: the color goes where the
/// shopper paints it.
class TryColorScreen extends StatefulWidget {
  const TryColorScreen({
    required this.photo,
    required this.shades,
    required this.initial,
    this.shareText = '',
    this.shareImageUrl,
    super.key,
  });

  final Uint8List photo;

  /// The colors offered in the swatch row.
  final List<TryOnShade> shades;

  /// The color whose brush is loaded when the screen opens.
  final TryOnShade initial;

  /// The message shared from this screen (the same as the product page's).
  final String shareText;

  /// The product's own picture, shared with the message (never the
  /// shopper's photo). Null: only the text is shared.
  final String? shareImageUrl;

  @override
  State<TryColorScreen> createState() => _TryColorScreenState();
}

class _TryColorScreenState extends State<TryColorScreen> {
  late Uint8List _photo = widget.photo;
  late Future<ui.Image> _image = _decode(_photo);

  List<Stroke> _strokes = [];
  int? _selected;

  /// The color whose brush is loaded: the next drag paints it.
  late TryOnShade? _armed = widget.initial;

  /// The stroke being painted right now (pixels of the photo box), and the
  /// finger painting it.
  List<Offset>? _live;
  int? _livePointer;

  bool _sharing = false;

  // The pose when the current move/pinch gesture began.
  StickerPose _start = const StickerPose();
  Offset _startFocal = Offset.zero;

  static const _step = 1.15;
  static const _turn = math.pi / 12;

  /// Extra touch area around a thin stroke, in pixels.
  static const _slop = 20.0;
  static const _badge = 28.0;

  Future<ui.Image> _decode(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    return (await codec.getNextFrame()).image;
  }

  Future<void> _retake() async {
    final result = await PhotoCapture.take();
    if (!mounted) return;
    final bytes = result.bytes;
    if (bytes == null) return showCaptureError(result.error);
    setState(() {
      _photo = bytes;
      _image = _decode(bytes);
      _live = null;
      _livePointer = null;
      // The strokes stay, back where they were painted on the new photo.
      _strokes = [for (final s in _strokes) s.reset()];
    });
  }

  /// A color already on the photo is selected; any other loads the brush
  /// (tapping the loaded one puts the brush down again).
  void _pick(TryOnShade shade) {
    final i = _strokes.indexWhere((s) => s.shade == shade);
    setState(() {
      if (i >= 0) {
        _selected = i;
        _armed = null;
      } else {
        _armed = _armed == shade ? null : shade;
      }
    });
  }

  void _remove(int index) => setState(() {
        _strokes = [..._strokes]..removeAt(index);
        _selected = null; // nothing is outlined until the shopper taps it
      });

  void _poseSelected(StickerPose Function(StickerPose) change) {
    final i = _selected;
    if (i == null) return;
    setState(() {
      _strokes = [..._strokes];
      _strokes[i] = _strokes[i].withPose(change(_strokes[i].pose));
    });
  }

  void _adjust({double scale = 1, double rotate = 0}) => _poseSelected(
        (p) => p.copyWith(
          scale: p.scale * scale,
          rotation: p.rotation + rotate,
        ),
      );

  // ---- painting ----

  Offset _clamped(Offset p, Size size) => Offset(
        p.dx.clamp(0.0, size.width),
        p.dy.clamp(0.0, size.height),
      );

  void _paintStart(PointerDownEvent e, Size size) {
    if (_livePointer != null) return; // one finger paints
    setState(() {
      _livePointer = e.pointer;
      _live = [_clamped(e.localPosition, size)];
    });
  }

  void _paintMove(PointerMoveEvent e, Size size) {
    if (e.pointer != _livePointer) return;
    setState(() => _live = [..._live!, _clamped(e.localPosition, size)]);
  }

  void _paintEnd(PointerEvent e, Size size, {required bool cancelled}) {
    if (e.pointer != _livePointer) return;
    final shade = _armed;
    final samples = _live!;
    setState(() {
      _live = null;
      _livePointer = null;
      if (cancelled || shade == null) return;
      final stroke = Stroke.fromPixels(shade, samples, size);
      if (stroke == null) return; // a tap: the brush stays loaded
      _strokes = [..._strokes, stroke];
      _selected = null; // painted, not outlined: tap it to select it
      _armed = null; // one stroke per color: the brush is put down
    });
  }

  Future<void> _share(BuildContext context) async {
    if (_sharing) return;
    final box = context.findRenderObject() as RenderBox?;
    final origin = box != null && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
    setState(() => _sharing = true);
    final ok = await ShareService.shareProduct(
      widget.shareText,
      widget.shareImageUrl,
      origin: origin,
    );
    if (mounted) setState(() => _sharing = false);
    if (!ok) showToast(Strings.productShareFailed);
  }

  String get _hint => _armed != null
      ? Strings.tryHintPaint(_armed!.name)
      : _strokes.isEmpty
          ? Strings.tryHintPick
          : Strings.tryHint;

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
              icon: const ShareIcon(),
              onPressed: _sharing ? null : () => _share(context),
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
              onPhoto: {for (final s in _strokes) s.shade},
              highlighted: _armed ?? (has ? _strokes[_selected!].shade : null),
              onTap: _pick,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Spacing.pageGutter,
                Spacing.sm,
                Spacing.pageGutter,
                0,
              ),
              child: Text(
                _hint,
                key: const ValueKey('try-hint'),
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
                      ? () => _poseSelected(
                            (_) => StickerPose(center: _strokes[_selected!].home),
                          )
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
          final painter = CustomPaint(
            key: const ValueKey('try-painter'),
            size: size,
            painter: TryOnPainter(
              image: image,
              strokes: _strokes,
              selected: _selected,
              live: _armed != null && _live != null
                  ? (shade: _armed!, points: _live!)
                  : null,
            ),
          );
          return Stack(
            children: [
              Positioned.fill(
                // With a loaded brush a finger paints from the very first
                // touch (no touch slop); otherwise it moves the strokes.
                child: _armed != null
                    ? Listener(
                        key: const ValueKey('try-paint-surface'),
                        behavior: HitTestBehavior.opaque,
                        onPointerDown: (e) => _paintStart(e, size),
                        onPointerMove: (e) => _paintMove(e, size),
                        onPointerUp: (e) =>
                            _paintEnd(e, size, cancelled: false),
                        onPointerCancel: (e) =>
                            _paintEnd(e, size, cancelled: true),
                        child: painter,
                      )
                    : GestureDetector(
                        key: const ValueKey('try-canvas'),
                        behavior: HitTestBehavior.opaque,
                        onTapUp: (d) {
                          final hit = strokeAt(
                            _strokes,
                            d.localPosition,
                            size,
                            slop: _slop,
                          );
                          // A tap on a stroke selects it; a tap anywhere else
                          // clears the selection (and its outline).
                          setState(() => _selected = hit);
                        },
                        onScaleStart: (d) {
                          // Touching a stroke selects it; touching elsewhere
                          // keeps the current one.
                          final hit = strokeAt(
                            _strokes,
                            d.localFocalPoint,
                            size,
                            slop: _slop,
                          );
                          if (hit != null) setState(() => _selected = hit);
                          final i = _selected;
                          if (i != null) _start = _strokes[i].pose;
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
                        child: painter,
                      ),
              ),
              if (_armed == null && _selected != null)
                _removeBadge(_selected!, size),
            ],
          );
        },
      ),
    );
  }

  /// The ✕ at the end of the selected stroke: removes just that stroke.
  Widget _removeBadge(int index, Size size) {
    final end = _strokes[index].endPixels(size);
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
/// thumbnails. Tapping one loads that color's brush (or selects its stroke
/// when it is already on the photo); a check marks the colors on the photo
/// and the ring shows the loaded or selected one.
class _ShadeTray extends StatelessWidget {
  const _ShadeTray({
    required this.shades,
    required this.onPhoto,
    required this.highlighted,
    required this.onTap,
  });

  final List<TryOnShade> shades;
  final Set<TryOnShade> onPhoto;
  final TryOnShade? highlighted;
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
                    selected: shade == highlighted,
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

/// Paints the photo, then every stroke over it (and the one being painted).
/// A stroke is drawn with `multiply` and some transparency so the skin's
/// texture shows through, the way a swatch on a hand looks. The [selected]
/// stroke gets an outline (on screen only).
class TryOnPainter extends CustomPainter {
  const TryOnPainter({
    required this.image,
    required this.strokes,
    this.selected,
    this.live,
  });

  final ui.Image image;
  final List<Stroke> strokes;
  final int? selected;

  /// The stroke under the finger: its shade and the touch points so far.
  final ({TryOnShade shade, List<Offset> points})? live;

  static const opacity = 0.8;

  Paint _ink(TryOnShade shade, double width) => Paint()
    ..color = shade.color.withValues(alpha: opacity)
    ..blendMode = BlendMode.multiply
    // The edge softness scales with the photo.
    ..maskFilter = MaskFilter.blur(BlurStyle.normal, width * 0.004)
    ..isAntiAlias = true;

  Path _scaled(Path path, double k) =>
      path.transform(Float64List.fromList([k, 0, 0, 0, 0, k, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]));

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      Offset.zero & size,
      Paint()..filterQuality = FilterQuality.medium,
    );
    for (var i = 0; i < strokes.length; i++) {
      final s = strokes[i];
      final k = s.pose.scale * size.width;
      canvas
        ..save()
        ..translate(
          s.pose.center.dx * size.width,
          s.pose.center.dy * size.height,
        )
        ..rotate(s.pose.rotation);
      final path = _scaled(s.shape.outline, k);
      canvas.drawPath(path, _ink(s.shade, size.width));
      if (i == selected) {
        canvas
          ..drawPath(
            path,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 4
              ..color = Colors.black26,
          )
          ..drawPath(
            path,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2
              ..color = Colors.white,
          );
      }
      canvas.restore();
    }
    final l = live;
    if (l != null && l.points.length > 1) {
      final pts = [
        for (final p in smoothStroke(l.points)) p / size.width,
      ];
      canvas.drawPath(
        _scaled(strokeOutline(pts, strokeHalfWidth), size.width),
        _ink(l.shade, size.width),
      );
    }
  }

  @override
  bool shouldRepaint(TryOnPainter old) =>
      old.image != image ||
      old.selected != selected ||
      old.live != live ||
      !listEquals(old.strokes, strokes);
}
