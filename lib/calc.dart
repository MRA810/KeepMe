import 'dart:math' as math;

/// The result of one line of a note.
class LineResult {
  const LineResult(this.value, {required this.counted, this.percent = false});

  final double value;

  /// Whether this is a percentage, such as `tax = 10%`.
  final bool percent;

  /// Whether the line is part of the note's total. Variables and lines that
  /// already use the total are not.
  final bool counted;
}

/// Works out every line of [text]; lines without a calculation give null.
///
/// Understands `20 + 15`, `Rice 3 * 60`, `Rent: 500`, `price = 20`,
/// `price * 3`, `100 + 10%`, `20% of 50` and `total`.
List<LineResult?> calculate(String text) {
  final variables = <String, _Value>{};
  var total = 0.0;
  final results = <LineResult?>[];
  for (final line in text.split('\n')) {
    final r = _line(line, variables, total);
    if (r != null && r.counted) total += r.value;
    results.add(r);
  }
  return results;
}

/// The sum of all counted lines, or null when there are fewer than two.
double? totalOf(List<LineResult?> results) {
  final counted = results.nonNulls.where((r) => r.counted);
  if (counted.length < 2) return null;
  return counted.fold<double>(0, (sum, r) => sum + r.value);
}

String formatLine(LineResult r) =>
    r.percent ? '${formatResult(r.value * 100)}%' : formatResult(r.value);

String formatResult(double v) {
  if (v.abs() >= 1e15) return v.toStringAsExponential(4);
  var s = v != 0 && v.abs() < 0.01
      ? v.toStringAsPrecision(3)
      : v.toStringAsFixed(2);
  if (s.contains('.') && !s.contains('e')) {
    s = s.replaceFirst(RegExp(r'\.?0+$'), '');
  }
  if (s == '-0') s = '0';
  final dot = s.indexOf('.');
  final whole = dot < 0 ? s : s.substring(0, dot);
  final grouped = whole.replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+$)'),
    (m) => '${m[1]},',
  );
  return dot < 0 ? grouped : grouped + s.substring(dot);
}

final _date = RegExp(r'\b\d{1,4}([-/])\d{1,2}\1\d{1,4}\b');
final _bullet = RegExp(r'^[-*•]\s+');
final _assignment = RegExp(
  r'^(\p{L}[\p{L}\p{M}\d _]*?)\s*=\s*(.+)$',
  unicode: true,
);
final _label = RegExp(r'^[^\d=:][^:=]*:\s*(.+)$');
final _range = RegExp(r'^\d+-\d+$');
final _bareRange = RegExp(r'^\d+[-/]\d+$');
final _start = RegExp(r'(?<=\s)(?=-\d|[(\d.]|\p{L})', unicode: true);
final _usesTotal = RegExp(r'\btotal\b', caseSensitive: false);

String _normalize(String line) => line
    .replaceAll(RegExp(r'[$€£¥₹৳]'), '')
    .replaceAll('÷', '/')
    .replaceAll('−', '-')
    .replaceAll('×', '*')
    .replaceAll(RegExp(r'(?<=\d)\s*[xX]\s*(?=\d)'), '*')
    .replaceAllMapped(
      RegExp(r'(?<![\d.,])\d{1,3}(?:,\d{2,3})*,\d{3}(?![\d,])'),
      (m) => m[0]!.replaceAll(',', ''),
    )
    .trim();

LineResult? _line(String raw, Map<String, _Value> variables, double total) {
  if (_date.hasMatch(raw)) return null;
  var line = _normalize(raw.trim().replaceFirst(_bullet, ''));
  if (line.endsWith('=')) line = line.substring(0, line.length - 1).trim();
  if (line.isEmpty) return null;
  final known = <String, _Value>{
    'total': (v: total, percent: false),
    ...variables,
  };

  if (_assignment.firstMatch(line) case final m?) {
    final v = _Parser(m[2]!, known).run();
    if (v == null) return null;
    variables[m[1]!.toLowerCase()] = (v: v.value, percent: v.percent);
    return LineResult(v.value, counted: false, percent: v.percent);
  }

  LineResult result(double v) => LineResult(
    v,
    counted: variables.containsKey('total') || !_usesTotal.hasMatch(line),
  );

  // "total" alone shows the sum so far.
  if (line.toLowerCase() == 'total') return result(known['total']!.v);

  final whole = _Parser(line, known).run();
  if (whole != null && (whole.calculated || whole.plainNumber)) {
    return result(whole.value);
  }
  if (_label.firstMatch(line) case final m? when !_range.hasMatch(m[1]!)) {
    final v = _Parser(m[1]!, known).run();
    if (v != null) return result(v.value);
  }
  // Words first, then a calculation, as in "Rice 3 * 60".
  for (final m in _start.allMatches(line)) {
    final rest = line.substring(m.start);
    if (_bareRange.hasMatch(rest)) continue;
    final v = _Parser(rest, known).run();
    if (v != null && v.calculated) return result(v.value);
  }
  return null;
}

typedef _Parsed = ({
  double value,
  bool percent,
  bool calculated,
  bool plainNumber,
});
typedef _Value = ({double v, bool percent});

class _Syntax implements Exception {}

class _Parser {
  _Parser(this._s, Map<String, _Value> variables)
    // Longest first, so "price two" wins over "price".
    : _variables = variables.entries.toList()
        ..sort((a, b) => b.key.length.compareTo(a.key.length));

  final String _s;
  final List<MapEntry<String, _Value>> _variables;
  int _i = 0;
  int _depth = 0;
  bool _calculated = false;
  bool _usedVariable = false;

  static final _number = RegExp(r'\d+(?:\.\d+)?|\.\d+');
  static final _wordChar = RegExp(r'[\p{L}\p{M}\d_]', unicode: true);
  static final _of = RegExp(r'of\b', caseSensitive: false);

  _Parsed? run() {
    try {
      final r = _sum();
      _space();
      if (_i != _s.length || !r.v.isFinite) return null;
      return (
        value: r.v,
        percent: r.percent,
        calculated: _calculated,
        plainNumber: !_usedVariable && !r.percent,
      );
    } on _Syntax {
      return null;
    }
  }

  void _space() {
    while (_i < _s.length && _s[_i].trim().isEmpty) {
      _i++;
    }
  }

  bool _take(String char) {
    _space();
    if (_i >= _s.length || _s[_i] != char) return false;
    _i++;
    return true;
  }

  _Value _sum() {
    var left = _product();
    while (true) {
      final plus = _take('+');
      if (!plus && !_take('-')) return left;
      final right = _product();
      _calculated = true;
      // "100 + 10%" means 10% of 100.
      final amount = right.percent && !left.percent
          ? left.v * right.v
          : right.v;
      left = (
        v: plus ? left.v + amount : left.v - amount,
        percent: left.percent && right.percent,
      );
    }
  }

  _Value _product() {
    var left = _power();
    while (true) {
      if (_take('*') || _takeOf()) {
        left = (v: left.v * _power().v, percent: false);
      } else if (_take('/')) {
        left = (v: left.v / _power().v, percent: false);
      } else {
        return left;
      }
      _calculated = true;
    }
  }

  bool _takeOf() {
    _space();
    final m = _of.matchAsPrefix(_s, _i);
    if (m == null) return false;
    _i = m.end;
    return true;
  }

  _Value _power() {
    // Also stops very deep input from overflowing the stack.
    if (++_depth > 200) throw _Syntax();
    try {
      if (_take('-')) {
        final r = _power();
        return (v: -r.v, percent: r.percent);
      }
      final base = _primary();
      if (!_take('^')) return base;
      _calculated = true;
      return (v: math.pow(base.v, _power().v).toDouble(), percent: false);
    } finally {
      _depth--;
    }
  }

  _Value _primary() {
    if (_take('(')) {
      final r = _sum();
      if (!_take(')')) throw _Syntax();
      return r;
    }
    _space();
    if (_number.matchAsPrefix(_s, _i) case final m?) {
      final digits = m[0]!;
      // Phone numbers and codes such as 01711.
      if (RegExp(r'^0\d').hasMatch(digits)) throw _Syntax();
      _i = m.end;
      final v = double.parse(digits);
      return _take('%') ? (v: v / 100, percent: true) : (v: v, percent: false);
    }
    for (final MapEntry(:key, :value) in _variables) {
      final end = _i + key.length;
      if (end <= _s.length &&
          _s.substring(_i, end).toLowerCase() == key &&
          (end == _s.length || !_wordChar.hasMatch(_s[end]))) {
        _i = end;
        _usedVariable = true;
        return value;
      }
    }
    throw _Syntax();
  }
}
