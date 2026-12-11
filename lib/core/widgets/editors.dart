import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../ops/background.dart';
import '../design/tokens.dart';
import '../files.dart';
import '../ops/image_ops.dart';

/// Re-encodes a picked photo upright (EXIF applied) and at a sane size,
/// so what the person sees, crops and saves all agree.
Future<String> prepareForEdit(String path, {int maxDim = 2400}) async {
  final bytes = await File(path).readAsBytes();
  final jpg = await runNormalise(bytes, maxDim: maxDim);
  return Jobs.instance.stage('edit.jpg', jpg);
}

Future<Size> imageSizeOf(String path) async {
  final buf = await ui.ImmutableBuffer.fromUint8List(await File(path).readAsBytes());
  final d = await ui.ImageDescriptor.encoded(buf);
  final s = Size(d.width.toDouble(), d.height.toDouble());
  d.dispose();
  buf.dispose();
  return s;
}

Rect _fitted(Size box, Size image) {
  final s = math.min(box.width / image.width, box.height / image.height);
  final w = image.width * s, h = image.height * s;
  return Rect.fromLTWH((box.width - w) / 2, (box.height - h) / 2, w, h);
}

/// A crop rectangle over an image. When [aspect] (width / height in
/// pixels) is set, the rectangle keeps that shape.
class CropBox extends StatefulWidget {
  const CropBox({super.key, required this.path, required this.imageSize, required this.rect, required this.onChanged, this.aspect, this.height = 380});
  final String path;
  final Size imageSize;
  final NRect rect;
  final double? aspect;
  final double height;
  final ValueChanged<NRect> onChanged;

  /// Largest centred rectangle with [aspect] that fits, at 92%.
  static NRect initial(Size image, double? aspect) {
    if (aspect == null) return const NRect(0.04, 0.04, 0.92, 0.92);
    var w = image.width * 0.92, h = w / aspect;
    if (h > image.height * 0.92) {
      h = image.height * 0.92;
      w = h * aspect;
    }
    return NRect((1 - w / image.width) / 2, (1 - h / image.height) / 2, w / image.width, h / image.height);
  }

  @override
  State<CropBox> createState() => _CropBoxState();
}

enum _Drag { move, resize, none }

class _CropBoxState extends State<CropBox> {
  _Drag _mode = _Drag.none;

  @override
  Widget build(BuildContext context) {
    final c = context.fs;
    return SizedBox(
      height: widget.height,
      child: LayoutBuilder(
        builder: (context, box) {
          final fit = _fitted(Size(box.maxWidth, widget.height), widget.imageSize);
          final r = widget.rect;
          final crop = Rect.fromLTWH(fit.left + r.left * fit.width, fit.top + r.top * fit.height, r.width * fit.width, r.height * fit.height);

          void update(Offset delta) {
            var l = r.left, t = r.top, w = r.width, h = r.height;
            final dx = delta.dx / fit.width, dy = delta.dy / fit.height;
            if (_mode == _Drag.move) {
              l = (l + dx).clamp(0.0, 1 - w);
              t = (t + dy).clamp(0.0, 1 - h);
            } else if (_mode == _Drag.resize) {
              w = (w + dx).clamp(0.08, 1 - l);
              if (widget.aspect != null) {
                h = w * widget.imageSize.width / (widget.imageSize.height * widget.aspect!);
                if (t + h > 1) {
                  h = 1 - t;
                  w = h * widget.imageSize.height * widget.aspect! / widget.imageSize.width;
                }
              } else {
                h = (h + dy).clamp(0.08, 1 - t);
              }
            }
            widget.onChanged(NRect(l, t, w, h));
          }

          return GestureDetector(
            onPanStart: (d) {
              final handle = Rect.fromCircle(center: crop.bottomRight, radius: 30);
              _mode = handle.contains(d.localPosition) ? _Drag.resize : (crop.contains(d.localPosition) ? _Drag.move : _Drag.none);
            },
            onPanUpdate: (d) => update(d.delta),
            onPanEnd: (_) => _mode = _Drag.none,
            child: Stack(
              children: [
                Positioned.fromRect(
                  rect: fit,
                  child: Image.file(File(widget.path), fit: BoxFit.fill, gaplessPlayback: true),
                ),
                Positioned.fill(child: CustomPaint(painter: _CropPainter(crop, c.blue))),
                Positioned(
                  left: crop.right - 22,
                  top: crop.bottom - 22,
                  child: IgnorePointer(
                    child: Container(
                      width: 44,
                      height: 44,
                      alignment: Alignment.center,
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: c.blue,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 3),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _CropPainter extends CustomPainter {
  _CropPainter(this.crop, this.color);
  final Rect crop;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final dim = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRect(crop);
    canvas.drawPath(dim, Paint()..color = const Color(0x8C000000));
    final thin = Paint()
      ..color = Colors.white.withValues(alpha: 0.55)
      ..strokeWidth = 1;
    for (var i = 1; i < 3; i++) {
      final x = crop.left + crop.width * i / 3, y = crop.top + crop.height * i / 3;
      canvas.drawLine(Offset(x, crop.top), Offset(x, crop.bottom), thin);
      canvas.drawLine(Offset(crop.left, y), Offset(crop.right, y), thin);
    }
    canvas.drawRect(
      crop,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(_CropPainter old) => old.crop != crop;
}

/// Four draggable corners over a photo of a page, for straightening.
/// Corners are normalised: top-left, top-right, bottom-right, bottom-left.
class CornerEditor extends StatefulWidget {
  const CornerEditor({super.key, required this.path, required this.imageSize, required this.corners, required this.onChanged, this.height = 420});
  final String path;
  final Size imageSize;
  final List<(double, double)> corners;
  final ValueChanged<List<(double, double)>> onChanged;
  final double height;

  static const defaults = [(0.04, 0.04), (0.96, 0.04), (0.96, 0.96), (0.04, 0.96)];
  static const full = [(0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0)];

  @override
  State<CornerEditor> createState() => _CornerEditorState();
}

class _CornerEditorState extends State<CornerEditor> {
  int? _active;

  @override
  Widget build(BuildContext context) {
    final c = context.fs;
    return SizedBox(
      height: widget.height,
      child: LayoutBuilder(
        builder: (context, box) {
          final fit = _fitted(Size(box.maxWidth, widget.height), widget.imageSize);
          Offset toPx((double, double) v) => Offset(fit.left + v.$1 * fit.width, fit.top + v.$2 * fit.height);
          final pts = widget.corners.map(toPx).toList();
          return GestureDetector(
            onPanStart: (d) {
              var best = 0;
              var bestD = double.infinity;
              for (var i = 0; i < 4; i++) {
                final dd = (pts[i] - d.localPosition).distance;
                if (dd < bestD) {
                  bestD = dd;
                  best = i;
                }
              }
              setState(() => _active = bestD < 56 ? best : null);
            },
            onPanUpdate: (d) {
              final i = _active;
              if (i == null) return;
              final next = [...widget.corners];
              final v = next[i];
              next[i] = ((v.$1 + d.delta.dx / fit.width).clamp(0.0, 1.0), (v.$2 + d.delta.dy / fit.height).clamp(0.0, 1.0));
              widget.onChanged(next);
            },
            onPanEnd: (_) => setState(() => _active = null),
            child: Stack(
              children: [
                Positioned.fromRect(
                  rect: fit,
                  child: Image.file(File(widget.path), fit: BoxFit.fill, gaplessPlayback: true),
                ),
                Positioned.fill(child: CustomPaint(painter: _QuadPainter(pts, c.blue))),
                for (var i = 0; i < 4; i++)
                  AnimatedPositioned(
                    duration: Duration.zero,
                    left: pts[i].dx - 22,
                    top: pts[i].dy - 22,
                    child: IgnorePointer(
                      child: AnimatedScale(
                        scale: _active == i ? 1.25 : 1,
                        duration: Motion.of(context, Motion.fast),
                        child: Container(
                          width: 44,
                          height: 44,
                          alignment: Alignment.center,
                          child: Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              color: c.blue,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 3),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _QuadPainter extends CustomPainter {
  _QuadPainter(this.pts, this.color);
  final List<Offset> pts;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final quad = Path()..addPolygon(pts, true);
    final dim = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addPath(quad, Offset.zero);
    canvas.drawPath(dim, Paint()..color = const Color(0x73000000));
    canvas.drawPath(
      quad,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_QuadPainter old) => true;
}

/// A rounded image thumbnail from a file path.
class FileThumb extends StatelessWidget {
  const FileThumb(this.path, {super.key, this.size = 72, this.quarterTurns = 0});
  final String path;
  final double size;
  final int quarterTurns;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: Radii.sm,
      child: Container(
        width: size,
        height: size,
        color: context.fs.surface,
        child: RotatedBox(
          quarterTurns: quarterTurns,
          child: Image.file(File(path), fit: BoxFit.cover, cacheWidth: (size * 2).round(), gaplessPlayback: true),
        ),
      ),
    );
  }
}
