import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../calc.dart';
import '../models.dart';
import '../store.dart';
import '../styled_text.dart';
import 'common.dart';
import 'note_actions.dart';

class TextPage extends StatefulWidget {
  const TextPage({super.key, required this.store, required this.note});

  final AppStore store;
  final TextNote note;

  @override
  State<TextPage> createState() => _TextPageState();
}

class _TextPageState extends State<TextPage> with WidgetsBindingObserver {
  late final _session = NoteSession(widget.store, widget.note);
  late final _text = StyledTextController(
    text: widget.note.text,
    styles: widget.note.styles,
  );
  final _scroll = ScrollController();
  Timer? _saveTimer;
  late String _seenText = _text.text;
  late List<int> _seenStyles = _text.styles;
  late List<LineResult?> _results = calculate(_text.text);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _text.addListener(_onEdit);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _saveTimer?.cancel();
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _save();
  }

  void _onEdit() {
    setState(() {
      final styles = _text.styles;
      final sameText = _text.text == _seenText;
      // Moving the cursor also ends up here and must not count as an edit.
      if (sameText && _equal(styles, _seenStyles)) return;
      if (!sameText) _results = calculate(_text.text);
      _seenText = _text.text;
      _seenStyles = styles;
      _saveTimer?.cancel();
      _saveTimer = Timer(const Duration(milliseconds: 500), _save);
    });
  }

  static bool _equal(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  void _save() {
    if (!(_saveTimer?.isActive ?? false) && _seenText == widget.note.text) {
      if (_equal(_seenStyles, widget.note.styles)) return;
    }
    _saveTimer?.cancel();
    widget.note
      ..text = _seenText
      ..styles = [..._seenStyles];
    _session.commit();
  }

  Widget _flag(int flag, IconData icon, String tooltip) {
    final on = _text.isOn(flag);
    return IconButton(
      icon: Icon(icon),
      tooltip: tooltip,
      isSelected: on,
      style: IconButton.styleFrom(
        backgroundColor: on
            ? Theme.of(context).colorScheme.secondaryContainer
            : null,
      ),
      onPressed: () => _text.toggle(flag),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    onPopInvokedWithResult: (didPop, _) {
      if (didPop) _save();
    },
    child: ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final theme = Theme.of(context);
        final style = theme.textTheme.bodyLarge!.copyWith(
          fontSize: 18,
          height: 1.5,
        );
        final total = totalOf(_results);
        return Scaffold(
          backgroundColor: cartColor(context, widget.note.color),
          appBar: noteAppBar(context, _session, beforeAction: _save),
          body: SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: CustomPaint(
                    foregroundPainter: _ResultsPainter(
                      results: _results,
                      text: _text.text,
                      find: _findEditable,
                      style: style.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w500,
                      ),
                      scaler: MediaQuery.textScalerOf(context),
                      repaint: Listenable.merge([_text, _scroll]),
                    ),
                    child: Padding(
                      padding: EdgeInsets.only(
                        left: 16,
                        right: _results.nonNulls.isEmpty
                            ? 16
                            : _ResultsPainter.width + 16,
                      ),
                      child: TextField(
                        key: _fieldKey,
                        controller: _text,
                        scrollController: _scroll,
                        autofocus: widget.note.isBlank,
                        expands: true,
                        maxLines: null,
                        textAlignVertical: TextAlignVertical.top,
                        textCapitalization: TextCapitalization.sentences,
                        style: style,
                        decoration: const InputDecoration(
                          filled: false,
                          contentPadding: EdgeInsets.symmetric(vertical: 12),
                          border: InputBorder.none,
                          hintText: 'Write anything.\nTry "Rice 3 * 60"',
                          hintMaxLines: 2,
                        ),
                      ),
                    ),
                  ),
                ),
                if (total != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Total',
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                        Text(
                          formatResult(total),
                          style: theme.textTheme.titleMedium,
                        ),
                      ],
                    ),
                  ),
                const Divider(height: 1),
                TextFieldTapRegion(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Row(
                      children: [
                        _flag(
                          TextFlags.bold,
                          Icons.format_bold_rounded,
                          'Bold',
                        ),
                        _flag(
                          TextFlags.italic,
                          Icons.format_italic_rounded,
                          'Italic',
                        ),
                        _flag(
                          TextFlags.underline,
                          Icons.format_underlined_rounded,
                          'Underline',
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: InkPicker(
                            value: _text.ink,
                            onChanged: _text.setInk,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );

  final _fieldKey = GlobalKey();

  RenderEditable? _findEditable() {
    RenderEditable? found;
    void visit(RenderObject o) {
      if (o is RenderEditable) {
        found = o;
      } else if (found == null) {
        o.visitChildren(visit);
      }
    }

    final root = _fieldKey.currentContext?.findRenderObject();
    if (root != null) visit(root);
    return found;
  }
}

/// Draws each result level with the last row of its line.
class _ResultsPainter extends CustomPainter {
  _ResultsPainter({
    required this.results,
    required this.text,
    required this.find,
    required this.style,
    required this.scaler,
    required Listenable repaint,
  }) : super(repaint: repaint);

  static const width = 104.0;

  final List<LineResult?> results;
  final String text;
  final RenderEditable? Function() find;
  final TextStyle style;
  final TextScaler scaler;

  @override
  void paint(Canvas canvas, Size size) {
    if (results.nonNulls.isEmpty) return;
    final editable = find();
    if (editable == null || !editable.hasSize) return;
    // The field has the full height of this painter, so only the offset of
    // the text inside the field has to be added.
    final top = _topInside(editable);
    canvas.clipRect(Offset.zero & size);
    var end = -1;
    for (final (i, line) in text.split('\n').indexed) {
      end += line.length + 1;
      final result = i < results.length ? results[i] : null;
      if (result == null) continue;
      final caret = editable.getLocalRectForCaret(TextPosition(offset: end));
      final center = top + caret.center.dy;
      if (center < -40 || center > size.height + 40) continue;
      final painter = TextPainter(
        text: TextSpan(text: formatLine(result), style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: width);
      painter
        ..paint(
          canvas,
          Offset(size.width - 16 - painter.width, center - painter.height / 2),
        )
        ..dispose();
    }
  }

  double _topInside(RenderEditable editable) {
    RenderObject o = editable;
    while (o.parent != null && o is! RenderCustomPaint) {
      o = o.parent!;
    }
    // The nearest painter may belong to the field itself; keep going until
    // the one that owns this object.
    while (o is RenderCustomPaint && o.foregroundPainter is! _ResultsPainter) {
      o = o.parent!;
      while (o.parent != null && o is! RenderCustomPaint) {
        o = o.parent!;
      }
    }
    return editable.localToGlobal(Offset.zero, ancestor: o).dy;
  }

  @override
  bool shouldRepaint(_ResultsPainter old) =>
      old.results != results || old.style != style || old.scaler != scaler;
}
