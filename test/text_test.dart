import 'package:flutter_test/flutter_test.dart';
import 'package:keepme/calc.dart';
import 'package:keepme/styled_text.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  String? one(String line) {
    final r = calculate(line).single;
    return r == null ? null : formatResult(r.value);
  }

  test('lines with a calculation', () {
    const cases = {
      '20 + 15': '35',
      'Rice 3 * 60': '180',
      'rice 3 x 60': '180',
      'Rent: 12,500': '12,500',
      '1,20,000 / 2': '60,000',
      '500': '500',
      '100 + 10%': '110',
      '20% of 50': '10',
      r'Lunch $12.50 × 2': '25',
      '(2 + 3) * 4 =': '20',
      '2 + 3 * 4^2': '50',
      '- Eggs 12 * 11.5': '138',
      '10 / 3': '3.33',
      'change 5 - 8': '-3',
      'চাল 3 * 60': '180',
      '০': null,
    };
    cases.forEach((line, result) => expect(one(line), result, reason: line));
  });

  test('ordinary writing gives no result', () {
    for (final line in [
      '',
      'Call mum',
      'Meeting at 5',
      'Buy 2 apples',
      '2026-12-17',
      'Due 17/12/2026',
      'Open 24/7',
      'Room 10-12',
      'Time: 10-12',
      'Call 01711-123456',
      'COVID-19',
      'C++',
      '10 / 0',
      'https://a.com/1+1',
      '((((((',
    ]) {
      expect(one(line), isNull, reason: line);
    }
    expect(one('(' * 5000), isNull);
  });

  test('variables and totals', () {
    final r = calculate('price = 20\nprice * 3\nOil: 40\ntotal\ntotal + 10%');
    expect(r.map((e) => e!.value), [20, 60, 40, 100, 110]);
    expect(totalOf(r), 100);
    expect(totalOf(calculate('5 + 5')), isNull);
  });

  test('a percentage can be kept in a variable', () {
    final r = calculate('tax = 10%\n500 + tax');
    expect(formatLine(r[0]!), '10%');
    expect(r[1]!.value, 550);
  });

  StyledTextController type(String text) =>
      StyledTextController(text: text, styles: List.filled(text.length, 0));

  void edit(StyledTextController c, String text, int caret) =>
      c.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: caret),
      );

  test('typing continues the chosen style', () {
    final c = type('ab')..selection = const TextSelection.collapsed(offset: 2);
    c.toggle(TextFlags.bold);
    edit(c, 'abc', 3);
    edit(c, 'abcd', 4);
    expect(c.styles, [0, 0, 1, 1]);
    c.toggle(TextFlags.bold);
    edit(c, 'abcde', 5);
    expect(c.styles, [0, 0, 1, 1, 0]);
    // Deleting the plain "b" leaves the bold part bold.
    edit(c, 'acde', 1);
    expect(c.styles, [0, 1, 1, 0]);
  });

  test('a letter typed between equal letters gets its own style', () {
    final c = type('aaa')..selection = const TextSelection.collapsed(offset: 1);
    c.toggle(TextFlags.italic);
    edit(c, 'aaaa', 2);
    expect(c.styles, [0, 2, 0, 0]);
  });

  test('selection formatting', () {
    final c = type('hello')
      ..selection = const TextSelection(baseOffset: 0, extentOffset: 3)
      ..toggle(TextFlags.underline)
      ..setInk(2)
      ..selection = const TextSelection(baseOffset: 0, extentOffset: 5);
    expect(c.isOn(TextFlags.underline), isFalse);
    expect(c.ink, isNull);
    expect(c.styles, [20, 20, 20, 0, 0]);
  });
}
