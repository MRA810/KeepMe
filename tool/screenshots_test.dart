// Makes the store screenshots. Run from the project folder:
//   flutter test --update-goldens tool/screenshots_test.dart
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keepme/images.dart';
import 'package:keepme/main.dart';
import 'package:keepme/models.dart';
import 'package:keepme/store.dart';
import 'package:keepme/styled_text.dart';
import 'package:material_ui/material_ui.dart';

Stroke _line(int ink, double width, List<Offset> points) =>
    Stroke(points: points, color: ink, width: width);

List<Offset> _arc(double x, double y, double r, double from, double to) => [
  for (var i = 0; i <= 40; i++)
    Offset(
      x + r * math.cos(from + (to - from) * i / 40),
      y + r * math.sin(from + (to - from) * i / 40),
    ),
];

Drawing _flower() => Drawing(
  name: 'Garden idea',
  color: 6,
  strokes: [
    _line(5, 12, const [
      Offset(2000, 2060),
      Offset(1992, 2180),
      Offset(2000, 2300),
    ]),
    _line(5, 22, _arc(2050, 2215, 45, math.pi, math.pi * 1.6)),
    for (var i = 0; i < 6; i++)
      _line(
        9,
        26,
        _arc(
          2000 + 62 * math.cos(i * math.pi / 3),
          1980 + 62 * math.sin(i * math.pi / 3),
          24,
          0,
          math.pi * 2,
        ),
      ),
    _line(3, 46, _arc(2000, 1980, 12, 0, math.pi * 2)),
    _line(3, 16, _arc(2190, 1830, 34, 0, math.pi * 2)),
    _line(5, 14, [
      for (var i = 0; i <= 60; i++)
        Offset(1800 + i * 7, 2305 + 8 * math.sin(i / 3)),
    ]),
  ],
);

TextNote _budget() {
  const text =
      'Trip budget\nBus 2 * 350\nHotel: 3,200\nFood 3 * 600\n\n'
      'tip = 10%\nDinner 900 + tip\n\nRemember the camera!';
  final styles = List.filled(text.length, 0);
  void style(String part, int value) {
    final at = text.indexOf(part);
    styles.fillRange(at, at + part.length, value);
  }

  style('Trip budget', TextFlags.withInk(TextFlags.bold, 8));
  style('camera!', TextFlags.withInk(TextFlags.underline, 9));
  return TextNote(text: text, styles: styles, color: 3);
}

void main() {
  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('screenshots ${mode.name}', (tester) async {
      debugDisableShadows = false;
      final root = File(Platform.resolvedExecutable).parent.path;
      final cache = root.substring(0, root.indexOf('/bin/cache'));
      await tester.runAsync(() async {
        for (final (family, files) in const [
          (
            'Roboto',
            ['Roboto-Regular.ttf', 'Roboto-Medium.ttf', 'Roboto-Bold.ttf'],
          ),
          ('MaterialIcons', ['MaterialIcons-Regular.otf']),
        ]) {
          final loader = FontLoader(family);
          for (final f in files) {
            final bytes = File('$cache/bin/cache/artifacts/material_fonts/$f')
                .readAsBytesSync();
            loader.addFont(Future.value(ByteData.sublistView(bytes)));
          }
          await loader.load();
        }
      });
      tester.view
        ..physicalSize = const Size(1080, 2160)
        ..devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);

      DateTime day(int days, int hour) {
        final now = DateTime.now();
        return DateTime(now.year, now.month, now.day + days, hour, 30);
      }

      final store =
          AppStore(
              persist: (_) async {},
              syncReminders: (_) async {},
              images: BoardImages(
                read: (_) async => null,
                write: (_, _) async {},
              ),
            )
            ..themeMode = mode
            ..add(
              Cart(
                name: 'Groceries',
                color: 4,
                when: day(2, 17),
                items: [
                  Item(name: 'Milk', quantity: 2, status: ItemStatus.found),
                  Item(name: 'Basmati rice', status: ItemStatus.missing),
                  Item(name: 'Eggs', quantity: 12, status: ItemStatus.found),
                  Item(name: 'Onions', quantity: 1.5),
                  Item(name: 'Tea'),
                ],
              )..pinned = true,
            )
            ..add(
              Cart(
                name: 'Birthday',
                color: 7,
                when: day(5, 11),
                items: [
                  Item(name: 'Candles', quantity: 10),
                  Item(name: 'Balloons', quantity: 20),
                  Item(name: 'Chocolate cake'),
                ],
              )..pinned = true,
            )
            ..add(_budget())
            ..add(_flower());
      await tester.pumpWidget(
        KeepMeApp(
          store: store,
          permissions: (
            requestNotifications: () async => true,
            canBeExact: () async => true,
            requestExact: () async {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> shot(String name) => expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('../store/screenshots/$name.png'),
      );
      if (mode == ThemeMode.dark) {
        await shot('5-dark-mode');
      } else {
        await shot('1-home');
        for (final (card, name) in const [
          ('Groceries', '2-checklist'),
          ('Trip budget', '3-text-note'),
          ('Garden idea', '4-drawing'),
        ]) {
          await tester.tap(find.text(card));
          await tester.pumpAndSettle();
          await shot(name);
          await tester.pageBack();
          await tester.pumpAndSettle();
        }
      }
      debugDisableShadows = true;
    });
  }
}
