import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// A character's style packed in an int: three flags, then the ink index.
abstract final class TextFlags {
  static const bold = 1;
  static const italic = 2;
  static const underline = 4;
  static const _mask = 7;

  static int ink(int style) => style >> 3;
  static int withInk(int style, int ink) => (style & _mask) | (ink << 3);
}

/// Text and pen colours. Notes store the index, so each one switches between
/// its light and dark version with the theme.
const inks = [
  ('Automatic', Color(0xFF1B1C1B), Color(0xFFF1F1EF)),
  ('Gray', Color(0xFF53585C), Color(0xFFC9CDD0)),
  ('Red', Color(0xFFA8201A), Color(0xFFFFB9B1)),
  ('Orange', Color(0xFF8A3F00), Color(0xFFFFBE88)),
  ('Yellow', Color(0xFF665000), Color(0xFFFFE27A)),
  ('Green', Color(0xFF15602A), Color(0xFFA3E8A8)),
  ('Teal', Color(0xFF005A56), Color(0xFF8DE6DD)),
  ('Blue', Color(0xFF134D9E), Color(0xFFB3D3FF)),
  ('Purple', Color(0xFF6334A0), Color(0xFFE0C8FF)),
  ('Pink', Color(0xFF9C1C58), Color(0xFFFFB8D6)),
];

Color inkColor(Brightness brightness, int index) {
  final (_, light, dark) = inks[index.clamp(0, inks.length - 1)];
  return brightness == Brightness.dark ? dark : light;
}

TextSpan styledSpan(
  String text,
  List<int> styles,
  TextStyle? base,
  Brightness brightness,
) {
  final spans = <TextSpan>[];
  var start = 0;
  for (var i = 1; i <= text.length; i++) {
    if (i < text.length && styles[i] == styles[start]) continue;
    final s = styles[start];
    spans.add(
      TextSpan(
        text: text.substring(start, i),
        style: TextStyle(
          color: inkColor(brightness, TextFlags.ink(s)),
          fontWeight: s & TextFlags.bold != 0 ? FontWeight.bold : null,
          fontStyle: s & TextFlags.italic != 0 ? FontStyle.italic : null,
          decoration: s & TextFlags.underline != 0
              ? TextDecoration.underline
              : null,
        ),
      ),
    );
    start = i;
  }
  return TextSpan(style: base, children: spans);
}

/// Keeps one style per character while the text is edited.
class StyledTextController extends TextEditingController {
  StyledTextController({required String text, required List<int> styles})
    : _styles = [...styles],
      super(text: text);

  List<int> _styles;

  /// Chosen with nothing selected; used for what is typed next.
  int? _pending;

  List<int> get styles => List.unmodifiable(_styles);

  @override
  set value(TextEditingValue next) {
    final old = value;
    if (next.text != old.text) {
      _restyle(old.text, next);
    } else if (next.selection != old.selection) {
      _pending = null;
    }
    super.value = next;
  }

  /// Finds the replaced part and gives the new characters the style in use.
  void _restyle(String old, TextEditingValue next) {
    final text = next.text;
    final shorter = math.min(old.length, text.length);
    // The cursor sits right after an edit, which tells apart equal letters.
    final caret = next.selection.isValid ? next.selection.end : text.length;
    final maxSuffix = math.min(shorter, text.length - caret);
    var suffix = 0;
    while (suffix < maxSuffix &&
        old.codeUnitAt(old.length - 1 - suffix) ==
            text.codeUnitAt(text.length - 1 - suffix)) {
      suffix++;
    }
    var prefix = 0;
    while (prefix < shorter - suffix &&
        old.codeUnitAt(prefix) == text.codeUnitAt(prefix)) {
      prefix++;
    }
    final style = _pending ?? _styleAt(prefix);
    _styles = [
      ..._styles.take(prefix),
      ...List.filled(text.length - suffix - prefix, style),
      ..._styles.skip(old.length - suffix),
    ];
  }

  /// The style typing at [offset] continues with.
  int _styleAt(int offset) {
    if (_styles.isEmpty) return 0;
    return _styles[(offset - 1).clamp(0, _styles.length - 1)];
  }

  bool get _hasRange => selection.isValid && !selection.isCollapsed;

  Iterable<int> get _selected =>
      _styles.getRange(selection.start, selection.end);

  int get _typing =>
      _pending ?? _styleAt(selection.isValid ? selection.start : text.length);

  bool isOn(int flag) =>
      _hasRange ? _selected.every((s) => s & flag != 0) : _typing & flag != 0;

  /// The ink in use, or null when the selection has several.
  int? get ink {
    if (!_hasRange) return TextFlags.ink(_typing);
    final all = _selected.map(TextFlags.ink).toSet();
    return all.length == 1 ? all.single : null;
  }

  void toggle(int flag) {
    final on = isOn(flag);
    _apply((s) => on ? s & ~flag : s | flag);
  }

  void setInk(int ink) => _apply((s) => TextFlags.withInk(s, ink));

  void _apply(int Function(int) change) {
    if (_hasRange) {
      for (var i = selection.start; i < selection.end; i++) {
        _styles[i] = change(_styles[i]);
      }
    } else {
      _pending = change(_typing);
    }
    notifyListeners();
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) => styledSpan(text, _styles, style, Theme.of(context).brightness);
}
