import 'dart:math' as math;

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../images.dart';
import '../models.dart';
import '../store.dart';
import 'common.dart';
import 'drawing_paint.dart';
import 'note_actions.dart';
import 'theme.dart';

enum _Tool { pen, eraser, image }

enum _Drag { none, draw, moveImage, resizeImage, pan, zoom }

typedef _Content = ({List<Stroke> strokes, List<BoardImage> images});

class DrawingPage extends StatefulWidget {
  const DrawingPage({super.key, required this.store, required this.drawing});

  final AppStore store;
  final Drawing drawing;

  @override
  State<DrawingPage> createState() => _DrawingPageState();
}

class _DrawingPageState extends State<DrawingPage> {
  static const _board = Rect.fromLTWH(
    0,
    0,
    Drawing.boardSize,
    Drawing.boardSize,
  );
  static const _minScale = 0.08;
  static const _maxScale = 6.0;
  static const _handleRadius = 12.0;

  late final _session = NoteSession(widget.store, widget.drawing);
  final _cache = StrokeCache();
  final _repaint = ValueNotifier(0);
  final _undo = <_Content>[];
  final _redo = <_Content>[];

  _Tool _tool = _Tool.pen;
  int _ink = 0;
  double _penWidth = 5;
  double _eraserWidth = 40;
  int? _selected;

  Size? _view;
  double _scale = 1;
  Offset _offset = Offset.zero;

  final _pointers = <int, Offset>{};
  _Drag _drag = _Drag.none;
  List<Offset> _line = [];
  bool _imageMoved = false;
  DateTime _lineStart = DateTime.now();

  Drawing get _d => widget.drawing;

  @override
  void dispose() {
    _cache.dispose();
    _repaint.dispose();
    super.dispose();
  }

  // Content and undo

  _Content get _content => (strokes: _d.strokes, images: _d.images);

  void _remember() {
    _undo.add(_content);
    if (_undo.length > 100) _undo.removeAt(0);
    _redo.clear();
  }

  void _step(List<_Content> from, List<_Content> to) {
    to.add(_content);
    final c = from.removeLast();
    setState(() {
      _d
        ..strokes = c.strokes
        ..images = c.images;
      _selected = null;
    });
    _session.commit();
  }

  // View

  Offset _toBoard(Offset p) => (p - _offset) / _scale;

  void _fit(Size view) {
    final area = drawingBounds(_d);
    if (area == null) {
      _scale = 1;
      _offset = view.center(Offset.zero) - _board.center;
    } else {
      final fit = fitArea(area.inflate(24), view);
      _scale = fit.scale.clamp(_minScale, _maxScale);
      _offset = view.center(Offset.zero) - area.center * _scale;
    }
  }

  /// Keeps part of the board in view.
  void _moveTo(Offset offset) {
    const margin = 80.0;
    final size = Drawing.boardSize * _scale;
    _offset = Offset(
      offset.dx.clamp(margin - size, _view!.width - margin),
      offset.dy.clamp(margin - size, _view!.height - margin),
    );
    _repaint.value++;
  }

  // Touch

  void _down(PointerDownEvent e) {
    _pointers[e.pointer] = e.localPosition;
    if (_pointers.length == 2) {
      // A second finger right after the first means zoom, not a line.
      final quick =
          DateTime.now().difference(_lineStart) <
          const Duration(milliseconds: 250);
      if (_drag == _Drag.draw && !quick) _finishLine();
      if (_imageMoved) _session.commit();
      _imageMoved = false;
      _line = [];
      _drag = _Drag.zoom;
      _repaint.value++;
      return;
    }
    if (_pointers.length > 2) return;

    final p = _toBoard(e.localPosition);
    if (_tool != _Tool.image) {
      if (!_board.contains(p)) {
        _drag = _Drag.pan;
        return;
      }
      _drag = _Drag.draw;
      _lineStart = DateTime.now();
      _line = [p];
      _repaint.value++;
      return;
    }

    final selected = _selected;
    if (selected != null) {
      final handle = _d.images[selected].rect.bottomRight * _scale + _offset;
      if ((handle - e.localPosition).distance < _handleRadius * 2) {
        _drag = _Drag.resizeImage;
        return;
      }
    }
    final hit = _d.images.lastIndexWhere((i) => i.rect.contains(p));
    setState(() => _selected = hit < 0 ? null : hit);
    _drag = hit < 0 ? _Drag.pan : _Drag.moveImage;
  }

  void _move(PointerMoveEvent e) {
    final before = _pointers[e.pointer];
    if (before == null) return;
    final ids = _pointers.keys.take(2).toList();
    if (_drag == _Drag.zoom) {
      if (ids.length == 2 && ids.contains(e.pointer)) {
        final other = _pointers[ids.firstWhere((i) => i != e.pointer)]!;
        _zoom(before, e.localPosition, other);
      }
      _pointers[e.pointer] = e.localPosition;
      return;
    }
    _pointers[e.pointer] = e.localPosition;
    final delta = e.localPosition - before;
    switch (_drag) {
      case _Drag.draw:
        final p = _toBoard(e.localPosition);
        final point = Offset(
          p.dx.clamp(0, Drawing.boardSize),
          p.dy.clamp(0, Drawing.boardSize),
        );
        // Skips points too close to see, which keeps files small.
        if ((point - _line.last).distance * _scale < 1.5) return;
        _line.add(point);
        _repaint.value++;
      case _Drag.pan:
        _moveTo(_offset + delta);
      case _Drag.moveImage:
        final r = _d.images[_selected!].rect.shift(delta / _scale);
        // The centre stays on the board, so an image cannot get lost.
        final c = Offset(
          r.center.dx.clamp(0, Drawing.boardSize),
          r.center.dy.clamp(0, Drawing.boardSize),
        );
        _setRect(r.shift(c - r.center));
      case _Drag.resizeImage:
        final r = _d.images[_selected!].rect;
        final p = _toBoard(e.localPosition);
        final aspect = r.width / r.height;
        final width = math
            .max(p.dx - r.left, (p.dy - r.top) * aspect)
            .clamp(40.0, Drawing.boardSize);
        _setRect(Rect.fromLTWH(r.left, r.top, width, width / aspect));
      case _Drag.none || _Drag.zoom:
    }
  }

  void _zoom(Offset before, Offset after, Offset other) {
    final oldDistance = (before - other).distance;
    final newDistance = (after - other).distance;
    if (oldDistance < 1 || newDistance < 1) return;
    final scale = (_scale * newDistance / oldDistance).clamp(
      _minScale,
      _maxScale,
    );
    final focus = (before + other) / 2;
    final moved = (after + other) / 2;
    final offset = moved - (focus - _offset) * (scale / _scale);
    _scale = scale;
    _moveTo(offset);
  }

  void _setRect(Rect rect) {
    if (!_imageMoved) {
      _remember();
      _imageMoved = true;
    }
    _d.images = [
      for (final (i, image) in _d.images.indexed)
        i == _selected ? BoardImage(file: image.file, rect: rect) : image,
    ];
    _repaint.value++;
  }

  void _up(PointerEvent e) {
    if (_pointers.remove(e.pointer) == null) return;
    if (_drag == _Drag.draw) {
      if (e is PointerCancelEvent) {
        _line = [];
        _repaint.value++;
      } else {
        _finishLine();
      }
    }
    if (_imageMoved) {
      _imageMoved = false;
      _session.commit();
      setState(() {});
    }
    // After a zoom, nothing happens until every finger is lifted.
    if (_pointers.isEmpty) {
      _drag = _Drag.none;
    } else if (_drag != _Drag.zoom) {
      _drag = _Drag.none;
    }
  }

  Stroke _currentStroke() => Stroke(
    points: _line,
    color: _ink,
    width: _tool == _Tool.eraser ? _eraserWidth : _penWidth,
    erase: _tool == _Tool.eraser,
  );

  void _finishLine() {
    final stroke = _currentStroke();
    _line = [];
    _remember();
    setState(() => _d.strokes = [..._d.strokes, stroke]);
    _session.commit();
  }

  // Images

  Future<void> _addImage() async {
    final (String, double, double) added;
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );
      if (picked == null) return;
      final (file, image) = await widget.store.images.add(
        await picked.readAsBytes(),
      );
      added = (file, image.width.toDouble(), image.height.toDouble());
    } catch (e) {
      debugPrint('Adding an image failed: $e');
      if (mounted) showMessage(context, 'That image could not be added');
      return;
    }
    if (!mounted) return;
    final (file, w, h) = added;
    final view = _view!;
    final fit = math.min(view.width * 0.6 / w, view.height * 0.6 / h) / _scale;
    final at = _toBoard(view.center(Offset.zero));
    _remember();
    setState(() {
      _d.images = [
        ..._d.images,
        BoardImage(
          file: file,
          rect: Rect.fromCenter(
            center: Offset(
              at.dx.clamp(0, Drawing.boardSize),
              at.dy.clamp(0, Drawing.boardSize),
            ),
            width: w * fit,
            height: h * fit,
          ),
        ),
      ];
      _tool = _Tool.image;
      _selected = _d.images.length - 1;
    });
    _session.commit();
  }

  void _deleteImage() {
    _remember();
    setState(() {
      _d.images = [..._d.images]..removeAt(_selected!);
      _selected = null;
    });
    _session.commit();
  }

  Widget _toolButton(_Tool tool, IconData icon, String label) => IconButton(
    icon: Icon(icon),
    tooltip: label,
    isSelected: _tool == tool,
    style: IconButton.styleFrom(
      backgroundColor: _tool == tool
          ? Theme.of(context).colorScheme.secondaryContainer
          : null,
    ),
    onPressed: () => setState(() {
      _tool = tool;
      _selected = null;
    }),
  );

  Widget _options() {
    if (_tool == _Tool.image) {
      return ListView(
        scrollDirection: Axis.horizontal,
        children: [
          TextButton.icon(
            onPressed: _addImage,
            icon: const Icon(Icons.add_photo_alternate_rounded),
            label: const Text('Add image'),
          ),
          if (_selected != null)
            TextButton.icon(
              onPressed: _deleteImage,
              icon: const Icon(Icons.delete_outline_rounded),
              label: const Text('Delete image'),
            ),
        ],
      );
    }
    final pen = _tool == _Tool.pen;
    return Row(
      children: [
        if (pen)
          Expanded(
            child: InkPicker(
              value: _ink,
              onChanged: (i) => setState(() => _ink = i),
            ),
          ),
        Expanded(
          child: Slider(
            min: pen ? 1 : 10,
            max: pen ? 60 : 200,
            value: pen ? _penWidth : _eraserWidth,
            label: pen ? 'Brush size' : 'Eraser size',
            semanticFormatterCallback: (v) =>
                '${pen ? 'Brush' : 'Eraser'} size ${v.round()}',
            onChanged: (v) =>
                setState(() => pen ? _penWidth = v : _eraserWidth = v),
          ),
        ),
        SizedBox(
          width: 40,
          child: Text(
            '${(pen ? _penWidth : _eraserWidth).round()}',
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      final theme = Theme.of(context);
      return Scaffold(
        appBar: noteAppBar(
          context,
          _session,
          actions: [
            IconButton(
              icon: const Icon(Icons.fit_screen_rounded),
              tooltip: 'Show whole drawing',
              onPressed: () {
                _fit(_view!);
                _repaint.value++;
              },
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) {
                    final size = box.biggest;
                    if (_view == null) _fit(size);
                    _view = size;
                    return Listener(
                      key: const ValueKey('board'),
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: _down,
                      onPointerMove: _move,
                      onPointerUp: _up,
                      onPointerCancel: _up,
                      child: RepaintBoundary(
                        child: CustomPaint(
                          size: size,
                          painter: _BoardPainter(
                            this,
                            brightness: theme.brightness,
                            background: cartColor(context, _d.color),
                            outside: theme.colorScheme.surfaceDim,
                            accent: theme.colorScheme.primary,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Column(
                  children: [
                    SizedBox(height: 48, child: _options()),
                    Row(
                      children: [
                        _toolButton(_Tool.pen, Icons.brush_rounded, 'Brush'),
                        _toolButton(
                          _Tool.eraser,
                          Icons.auto_fix_normal_rounded,
                          'Eraser',
                        ),
                        _toolButton(_Tool.image, Icons.image_rounded, 'Images'),
                        const Spacer(),
                        IconButton(
                          icon: const Icon(Icons.undo_rounded),
                          tooltip: 'Undo',
                          onPressed: _undo.isEmpty
                              ? null
                              : () => _step(_undo, _redo),
                        ),
                        IconButton(
                          icon: const Icon(Icons.redo_rounded),
                          tooltip: 'Redo',
                          onPressed: _redo.isEmpty
                              ? null
                              : () => _step(_redo, _undo),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _BoardPainter extends CustomPainter {
  _BoardPainter(
    this.page, {
    required this.brightness,
    required this.background,
    required this.outside,
    required this.accent,
  }) : super(repaint: Listenable.merge([page._repaint, _images(page)]));

  static BoardImages _images(_DrawingPageState page) =>
      page.widget.store.images;

  final _DrawingPageState page;
  final Brightness brightness;
  final Color background;
  final Color outside;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final view = Offset.zero & size;
    final scale = page._scale;
    canvas
      ..clipRect(view)
      ..drawColor(outside, BlendMode.src)
      ..save()
      ..translate(page._offset.dx, page._offset.dy)
      ..scale(scale)
      ..clipRect(_DrawingPageState._board)
      ..drawColor(background, BlendMode.src);
    for (final i in page._d.images) {
      paintBoardImage(canvas, i, _images(page), brightness);
    }
    // The eraser clears ink in this layer only, never the images below.
    canvas
      ..saveLayer(null, Paint())
      ..drawPicture(page._cache.get(page._d.strokes, brightness));
    if (page._line.isNotEmpty) {
      paintStroke(canvas, page._currentStroke(), brightness);
    }
    canvas
      ..restore()
      ..restore();

    final selected = page._selected;
    if (selected != null) {
      final r = page._d.images[selected].rect;
      final box = Rect.fromPoints(
        r.topLeft * scale + page._offset,
        r.bottomRight * scale + page._offset,
      );
      canvas
        ..drawRect(
          box,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = accent,
        )
        ..drawPath(
          squircle(8).getOuterPath(
            Rect.fromCircle(
              center: box.bottomRight,
              radius: _DrawingPageState._handleRadius,
            ),
          ),
          Paint()..color = accent,
        );
    }
  }

  // Rebuilt only when the page changed, so always repaint then.
  @override
  bool shouldRepaint(_BoardPainter old) => true;
}
