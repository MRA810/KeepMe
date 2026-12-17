import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../images.dart';
import '../models.dart';
import '../styled_text.dart';

/// A smooth line through [points].
Path strokePath(List<Offset> points) {
  final path = Path()..moveTo(points.first.dx, points.first.dy);
  // A tap: a tiny line so that the round ends draw a dot.
  if (points.length == 1) {
    return path..lineTo(points.first.dx + 0.01, points.first.dy);
  }
  for (var i = 1; i < points.length - 1; i++) {
    final mid = (points[i] + points[i + 1]) / 2;
    path.quadraticBezierTo(points[i].dx, points[i].dy, mid.dx, mid.dy);
  }
  return path..lineTo(points.last.dx, points.last.dy);
}

void paintStroke(Canvas canvas, Stroke stroke, Brightness brightness) {
  if (stroke.points.isEmpty) return;
  canvas.drawPath(
    strokePath(stroke.points),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = stroke.width
      ..color = inkColor(brightness, stroke.color)
      ..blendMode = stroke.erase ? BlendMode.clear : BlendMode.srcOver,
  );
}

void paintBoardImage(
  Canvas canvas,
  BoardImage image,
  BoardImages images,
  Brightness brightness,
) {
  final loaded = images[image.file];
  if (loaded == null) {
    canvas.drawRect(
      image.rect,
      Paint()..color = inkColor(brightness, 1).withValues(alpha: 0.25),
    );
    return;
  }
  canvas.drawImageRect(
    loaded,
    Offset.zero & Size(loaded.width.toDouble(), loaded.height.toDouble()),
    image.rect,
    Paint()..filterQuality = FilterQuality.medium,
  );
}

/// The area that has something on it, or null for an empty board.
Rect? drawingBounds(Drawing d) {
  Rect? bounds;
  void include(Rect r) => bounds = bounds?.expandToInclude(r) ?? r;
  for (final i in d.images) {
    include(i.rect);
  }
  for (final s in d.strokes) {
    if (s.erase || s.points.isEmpty) continue;
    var left = double.infinity, top = double.infinity;
    var right = 0.0, bottom = 0.0;
    for (final p in s.points) {
      left = math.min(left, p.dx);
      top = math.min(top, p.dy);
      right = math.max(right, p.dx);
      bottom = math.max(bottom, p.dy);
    }
    include(Rect.fromLTRB(left, top, right, bottom).inflate(s.width / 2));
  }
  return bounds;
}

/// The scale and offset that show [area] centred in [view].
({double scale, Offset offset}) fitArea(
  Rect area,
  Size view, {
  double maxScale = 1,
}) {
  final scale = math.min(
    maxScale,
    math.min(
      view.width / math.max(area.width, 1),
      view.height / math.max(area.height, 1),
    ),
  );
  return (scale: scale, offset: view.center(Offset.zero) - area.center * scale);
}

/// The whole drawing scaled to fit, for the cards.
class DrawingPreview extends StatelessWidget {
  const DrawingPreview({
    super.key,
    required this.drawing,
    required this.images,
  });

  final Drawing drawing;
  final BoardImages images;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      size: Size.infinite,
      painter: _PreviewPainter(
        drawing.strokes,
        drawing.images,
        drawingBounds(drawing),
        images,
        Theme.of(context).brightness,
      ),
    ),
  );
}

class _PreviewPainter extends CustomPainter {
  _PreviewPainter(
    this.strokes,
    this.boardImages,
    this.bounds,
    this.images,
    this.brightness,
  ) : super(repaint: images);

  final List<Stroke> strokes;
  final List<BoardImage> boardImages;
  final Rect? bounds;
  final BoardImages images;
  final Brightness brightness;

  @override
  void paint(Canvas canvas, Size size) {
    final area = bounds;
    if (area == null || size.isEmpty) return;
    final fit = fitArea(area, size);
    canvas
      ..clipRect(Offset.zero & size)
      ..translate(fit.offset.dx, fit.offset.dy)
      ..scale(fit.scale);
    for (final i in boardImages) {
      paintBoardImage(canvas, i, images, brightness);
    }
    // The eraser clears ink in this layer only, never the images below.
    canvas.saveLayer(area, Paint());
    for (final s in strokes) {
      paintStroke(canvas, s, brightness);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PreviewPainter old) =>
      old.strokes != strokes ||
      old.boardImages != boardImages ||
      old.brightness != brightness;
}

/// Finished strokes recorded once, so only the current one is redrawn.
class StrokeCache {
  ui.Picture? _picture;
  List<Stroke>? _strokes;
  Brightness? _brightness;

  ui.Picture get(List<Stroke> strokes, Brightness brightness) {
    if (_picture != null &&
        identical(strokes, _strokes) &&
        brightness == _brightness) {
      return _picture!;
    }
    _picture?.dispose();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    for (final s in strokes) {
      paintStroke(canvas, s, brightness);
    }
    _strokes = strokes;
    _brightness = brightness;
    return _picture = recorder.endRecording();
  }

  void dispose() => _picture?.dispose();
}
