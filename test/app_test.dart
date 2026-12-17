import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:keepme/images.dart';
import 'package:keepme/main.dart';
import 'package:keepme/models.dart';
import 'package:keepme/store.dart';
import 'package:keepme/ui/about_page.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late AppStore store;
  var exactAllowed = true;

  Future<void> start(WidgetTester tester, {List<Note> carts = const []}) async {
    // A small phone, to catch overflows.
    tester.view
      ..physicalSize = const Size(360, 640)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    store = AppStore(
      persist: (_) async {},
      syncReminders: (_) async {},
      images: BoardImages(read: (_) async => null, write: (_, _) async {}),
    );
    carts.forEach(store.add);
    await tester.pumpWidget(
      KeepMeApp(
        store: store,
        permissions: (
          requestNotifications: () async => true,
          canBeExact: () async => exactAllowed,
          requestExact: () async => exactAllowed = true,
        ),
      ),
    );
  }

  Cart cart(String name, List<Item> items, {bool archived = false}) => Cart(
    name: name,
    when: DateTime.now().add(const Duration(days: 3)),
    color: 2,
    archived: archived,
    items: items,
  );

  testWidgets('create a cart, then mark, count and edit its items', (
    tester,
  ) async {
    await start(tester);
    await tester.tap(find.byTooltip('Create'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Checklist'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(find.text('Enter a name'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Cart name'),
      'Groceries',
    );
    final add = find.widgetWithText(TextField, 'Add an item');
    await tester.scrollUntilVisible(
      add,
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(add, 'Milk');
    await tester.tap(find.byTooltip('Add item'));
    await tester.pump();
    // Typed but not submitted: saving must still keep it.
    await tester.enterText(add, 'Eggs');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(store.activeCarts.single.items.map((i) => i.name), ['Milk', 'Eggs']);

    await tester.tap(find.text('Groceries'));
    await tester.pumpAndSettle();
    final milk = store.activeCarts.single.items.first;
    await tester.tap(find.byTooltip('More').first);
    await tester.pump();
    expect(milk.quantity, 2);
    await tester.enterText(find.widgetWithText(TextField, '2'), '7');
    expect(milk.quantity, 7);

    await tester.tap(find.byTooltip('Found').first);
    await tester.tap(find.byTooltip('Not found').last);
    await tester.pump();
    expect(milk.status, ItemStatus.found);
    expect(store.notFound.single.item.name, 'Eggs');

    await tester.tap(find.text('Milk'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(store.activeCarts.single.items.map((i) => i.name), ['Eggs']);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(store.activeCarts.single.items.map((i) => i.name), ['Milk', 'Eggs']);

    await tester.tap(find.text('Finish and archive'));
    await tester.pumpAndSettle();
    expect(store.archived, hasLength(1));
    expect(find.text('1 item to buy another time'), findsOneWidget);
  });

  testWidgets('move not found items to a new cart', (tester) async {
    await start(
      tester,
      carts: [
        cart('Old', [
          Item(name: 'Rice', status: ItemStatus.missing),
          Item(name: 'Salt', status: ItemStatus.missing),
        ]),
      ],
    );
    await tester.tap(find.text('Not found'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Select all'));
    await tester.pump();
    await tester.tap(find.text('New cart'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Cart name'), 'Next');
    await tester.scrollUntilVisible(
      find.text('Salt'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    // Removed from the draft, so it must stay in the Not found list.
    await tester.tap(find.byTooltip('Remove').last);
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final next = store.activeCarts.firstWhere((c) => c.name == 'Next');
    expect(next.items.single.name, 'Rice');
    expect(store.notFound.single.item.name, 'Salt');
  });

  testWidgets('restore an archived cart with a new date', (tester) async {
    await start(
      tester,
      carts: [
        cart('Party', [
          Item(name: 'Cake', status: ItemStatus.found),
        ], archived: true)..when = DateTime(2020),
      ],
    );
    await tester.tap(find.byTooltip('Archive'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restore'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restore'));
    await tester.pumpAndSettle();
    final c = store.activeCarts.single;
    expect(c.when.isAfter(DateTime.now()), isTrue);
    expect(c.items.single.status, ItemStatus.open);
  });

  testWidgets('switch to dark theme', (tester) async {
    await start(
      tester,
      carts: [
        cart('A', [Item(name: 'x')]),
      ],
    );
    await tester.tap(find.byType(PopupMenuButton<VoidCallback>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Theme'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.text('KeepMe'))).brightness,
      Brightness.dark,
    );
  });

  Future<void> create(WidgetTester tester, String type) async {
    await tester.tap(find.byTooltip('Create'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(type));
    await tester.pumpAndSettle();
  }

  testWidgets('cards sit side by side, and pinning moves one first', (
    tester,
  ) async {
    await start(
      tester,
      carts: [
        TextNote(name: 'One', text: 'hello')..modified = DateTime(2025),
        Drawing(name: 'Two')..modified = DateTime(2024),
      ],
    );
    Offset at(String t) => tester.getTopLeft(find.text(t));
    expect(at('One').dy, at('Two').dy);
    expect(at('One').dx, lessThan(at('Two').dx));
    await tester.tap(find.byTooltip('Options').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pin to top'));
    await tester.pumpAndSettle();
    expect(at('Pinned').dy, lessThan(at('Two').dy));
    expect(at('Two').dy, lessThan(at('Others').dy));
    expect(at('Others').dy, lessThan(at('One').dy));
  });

  testWidgets('write a formatted note with live results', (tester) async {
    await start(tester);
    await create(tester, 'Text note');
    final field = find.byType(TextField);
    await tester.enterText(field, 'Rice 3 * 60\nOil: 200');
    await tester.pump();
    expect(find.text('380'), findsOneWidget);
    tester.widget<TextField>(field).controller!.selection = const TextSelection(
      baseOffset: 0,
      extentOffset: 4,
    );
    await tester.pump();
    await tester.tap(find.byTooltip('Bold'));
    await tester.tap(find.byTooltip('Gray'));
    await tester.pump();
    // Going back right away must still save.
    await tester.pageBack();
    await tester.pumpAndSettle();
    final note = store.active.single as TextNote;
    expect(note.title, 'Rice 3 * 60');
    expect(note.styles.take(5), [9, 9, 9, 9, 0]);
  });

  testWidgets('an empty note is not kept, a deleted one stays deleted', (
    tester,
  ) async {
    await start(tester);
    await create(tester, 'Text note');
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(store.active, isEmpty);

    await create(tester, 'Text note');
    await tester.enterText(find.byType(TextField), 'x');
    await tester.pump(const Duration(seconds: 1));
    await tester.enterText(find.byType(TextField), 'xy');
    await tester.tap(find.byTooltip('Options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(store.active, isEmpty);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect((store.active.single as TextNote).text, 'xy');
  });

  testWidgets('draw, erase, undo and zoom', (tester) async {
    await start(tester);
    await create(tester, 'Drawing board');
    final board = find.byKey(const ValueKey('board'));
    final c = tester.getCenter(board);
    await tester.dragFrom(c, const Offset(60, 40));
    await tester.pump();
    final d = store.active.single as Drawing;
    expect(d.strokes.single.points.length, greaterThan(1));
    expect(d.strokes.single.points.first, const Offset(2000, 2000));

    await tester.tap(find.byTooltip('Eraser'));
    await tester.pump();
    await tester.tapAt(c);
    await tester.pump();
    expect(d.strokes.last.erase, isTrue);
    await tester.tap(find.byTooltip('Undo'));
    await tester.pump();
    expect(d.strokes, hasLength(1));
    await tester.tap(find.byTooltip('Redo'));
    await tester.pump();
    expect(d.strokes, hasLength(2));

    // Two fingers zoom to double size and leave no line behind.
    final a = await tester.startGesture(c - const Offset(50, 0), pointer: 11);
    final b = await tester.startGesture(c + const Offset(50, 0), pointer: 12);
    await a.moveBy(const Offset(-50, 0));
    await b.moveBy(const Offset(50, 0));
    await a.up();
    await b.up();
    await tester.pump();
    expect(d.strokes, hasLength(2));
    await tester.tap(find.byTooltip('Brush'));
    await tester.pump();
    await tester.dragFrom(c, const Offset(100, 0));
    await tester.pump();
    final p = d.strokes.last.points;
    expect(p.first.dx, closeTo(2000, 1));
    expect(p.last.dx - p.first.dx, closeTo(50, 2));
  });

  testWidgets('move and resize an image on the board', (tester) async {
    final drawing = Drawing(
      images: const [
        BoardImage(file: '1.img', rect: Rect.fromLTWH(1000, 1000, 100, 50)),
      ],
    );
    await start(tester, carts: [drawing]);
    await tester.tap(find.text('Untitled'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Images'));
    await tester.pump();
    final c = tester.getCenter(find.byKey(const ValueKey('board')));
    await tester.dragFrom(c, const Offset(30, 20));
    await tester.pump();
    expect(
      drawing.images.single.rect,
      const Rect.fromLTWH(1030, 1020, 100, 50),
    );
    await tester.dragFrom(c + const Offset(80, 45), const Offset(100, 50));
    await tester.pump();
    expect(drawing.images.single.rect.width, closeTo(200, 1));
    expect(drawing.images.single.rect.height, closeTo(100, 1));
    await tester.tap(find.text('Delete image'));
    await tester.pump();
    expect(drawing.images, isEmpty);
  });

  testWidgets('select several notes, delete them and undo', (tester) async {
    await start(
      tester,
      carts: [
        TextNote(name: 'One')..modified = DateTime(2025, 3),
        TextNote(name: 'Two')..modified = DateTime(2025, 2),
        Drawing(name: 'Three')..modified = DateTime(2025, 1),
      ],
    );
    await tester.longPress(find.text('One'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Three'));
    await tester.pumpAndSettle();
    expect(find.text('2 selected'), findsOneWidget);
    await tester.tap(find.byTooltip('Delete selected'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(store.active.map((n) => n.name), ['Two']);
    expect(find.text('KeepMe'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(store.active.map((n) => n.name), ['One', 'Two', 'Three']);

    // The back button leaves selection instead of closing the app.
    await tester.tap(find.byTooltip('Options').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Select all'));
    await tester.pumpAndSettle();
    expect(find.text('3 selected'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('KeepMe'), findsOneWidget);
    expect(store.active, hasLength(3));
  });

  testWidgets('select and delete in the archive', (tester) async {
    await start(
      tester,
      carts: [
        cart('Old', [], archived: true),
        cart('Older', [], archived: true),
      ],
    );
    await tester.tap(find.byTooltip('Archive'));
    await tester.pumpAndSettle();
    await tester.longPress(find.text('Old'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete selected'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(store.archived.single.name, 'Older');
  });

  testWidgets('asks once for on-time reminders', (tester) async {
    exactAllowed = false;
    addTearDown(() => exactAllowed = true);
    await start(tester);
    for (final name in ['A', 'B']) {
      await create(tester, 'Checklist');
      await tester.enterText(find.widgetWithText(TextField, 'Cart name'), name);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      if (name == 'A') {
        expect(find.text('Reminders on time?'), findsOneWidget);
        await tester.tap(find.text('Not now'));
        await tester.pumpAndSettle();
      }
    }
    expect(find.text('Reminders on time?'), findsNothing);
    expect(store.active, hasLength(2));
  });

  testWidgets('About shows the privacy policy and license', (tester) async {
    await start(tester);
    await tester.tap(find.byType(PopupMenuButton<VoidCallback>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('About'));
    await tester.pumpAndSettle();
    for (final (tile, content) in [
      ('Privacy policy', 'Deleting your data'),
      ('License', 'All rights reserved'),
    ]) {
      await tester.tap(find.text(tile));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining(content), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
  });

  test('the version shown matches pubspec.yaml', () {
    expect(
      File('pubspec.yaml').readAsStringSync(),
      contains('\nversion: $appVersion+'),
    );
  });
}
