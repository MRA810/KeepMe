import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:keepme/images.dart';
import 'package:keepme/models.dart';
import 'package:keepme/reminders.dart';
import 'package:keepme/store.dart';

void main() {
  late List<String> saved;
  late int syncs;
  late AppStore store;
  late Map<String, Uint8List> files;

  setUp(() {
    saved = [];
    syncs = 0;
    files = {};
    store = AppStore(
      persist: (j) async => saved.add(j),
      syncReminders: (_) async => syncs++,
      images: BoardImages(
        read: (f) async => files[f],
        write: (f, b) async => files[f] = b,
      ),
    );
  });

  Cart cart(String name, [List<String> items = const []]) => Cart(
    name: name,
    when: DateTime(2030, 1, 10, 18, 30),
    color: 1,
    items: [for (final i in items) Item(name: i)],
  );

  test('reminders: 10 PM the night before, 2 h and 1 h before', () {
    final r = plannedReminders([cart('A')], DateTime(2030));
    expect(r.map((e) => e.at), [
      DateTime(2030, 1, 9, 22),
      DateTime(2030, 1, 10, 16, 30),
      DateTime(2030, 1, 10, 17, 30),
    ]);
    expect(r.map((e) => e.id).toSet(), hasLength(3));
    expect(r.every((e) => e.id >= 0 && e.id < 1 << 31), isTrue);
  });

  test('reminders skip times in the past and cross month boundaries', () {
    final c = cart('A')..when = DateTime(2030, 3, 1, 9);
    expect(
      plannedReminders([c], DateTime(2030)).first.at,
      DateTime(2030, 2, 28, 22),
    );
    expect(plannedReminders([c], DateTime(2030, 3, 1, 7, 30)), hasLength(1));
    expect(plannedReminders([c], DateTime(2030, 3, 1, 10)), isEmpty);
  });

  test('crossed items are listed, then leave when re-added', () {
    final a = cart('A', ['Milk']);
    final b = cart('B');
    store
      ..add(a)
      ..add(b)
      ..toggleStatus(a, a.items.single, ItemStatus.missing);
    expect(store.notFound.single.item.name, 'Milk');

    store.setArchived(a, true);
    expect(store.notFound, hasLength(1));

    store.addToCart(store.notFound, b);
    expect(store.notFound, isEmpty);
    expect(b.items.single.name, 'Milk');
    expect(b.items.single.status, ItemStatus.open);
    expect(a.items.single.status, ItemStatus.missing);
  });

  test('re-adding to the same cart only clears the mark', () {
    final a = cart('A', ['Milk']);
    store
      ..add(a)
      ..toggleStatus(a, a.items.single, ItemStatus.missing)
      ..addToCart(store.notFound, a);
    expect(a.items, hasLength(1));
    expect(a.items.single.status, ItemStatus.open);
  });

  test('reminders are only re-synced when the schedule changes', () {
    final a = cart('A', ['Milk']);
    store.add(a);
    expect(syncs, 1);
    store.toggleStatus(a, a.items.single, ItemStatus.found);
    expect(syncs, 1);
    store.setArchived(a, true);
    expect(syncs, 2);
  });

  test('backup round trip, merge and replace', () async {
    final a = cart('A', ['Milk']);
    a.items.single.quantity = 1.5;
    store.add(a);
    final backup = await store.exportBackup();

    a.name = 'Renamed';
    store.add(cart('B'));
    expect(await store.merge(AppStore.readBackup(backup)), 0);
    expect(store.active.map((c) => c.name), containsAll(['Renamed', 'B']));

    await store.replaceAll(AppStore.readBackup(backup));
    expect(store.active.single.name, 'A');
    expect(store.activeCarts.single.items.single.quantity, 1.5);
    expect(store.activeCarts.single.when, DateTime(2030, 1, 10, 18, 30));
  });

  test('foreign and damaged files are rejected', () {
    for (final bad in [
      'hello',
      '[]',
      '{"a":1}',
      '{"app":"keepme","version":1}',
      '{"app":"keepme","version":1,"carts":[{"id":"x"}]}',
      '{"app":"keepme","version":3,"carts":[]}',
    ]) {
      expect(() => AppStore.readBackup(bad), throwsFormatException);
    }
  });

  test('quantities', () {
    expect(formatQuantity(2), '2');
    expect(formatQuantity(1.5), '1.5');
    expect(parseQuantity('1,5'), 1.5);
    expect(parseQuantity('0'), isNull);
    expect(parseQuantity('abc'), isNull);
  });

  test('data from the first app version still loads', () {
    store.load(
      '{"app":"keepme","version":1,"theme":"dark","carts":[{"id":1765950000000000,'
      '"type":"checklist","name":"Old","when":"2030-01-10T18:30:00.000",'
      '"color":4,"archived":false,"items":[{"id":5,"name":"Milk",'
      '"quantity":2.0,"status":"missing","handled":false}]}]}',
    );
    expect(store.activeCarts.single.name, 'Old');
    expect(store.active.single.pinned, isFalse);
    expect(store.active.single.modified.year, 2025);
    expect(store.notFound, hasLength(1));
  });

  test('sorting, with pinned notes always first', () {
    final a = cart('b cart')..modified = DateTime(2025, 1, 1);
    final b = TextNote(name: 'C text')..modified = DateTime(2025, 1, 3);
    final c = Drawing(name: 'a board')..modified = DateTime(2025, 1, 2);
    store
      ..add(a)
      ..add(b)
      ..add(c);
    List<String> names(SortMode m) {
      store.sort = m;
      return [for (final n in store.active) n.name];
    }

    expect(names(SortMode.modified), ['C text', 'a board', 'b cart']);
    expect(names(SortMode.name), ['a board', 'b cart', 'C text']);
    expect(names(SortMode.type), ['b cart', 'C text', 'a board']);
    expect(names(SortMode.shopping), ['b cart', 'C text', 'a board']);
    store.setPinned(c, true);
    expect(names(SortMode.type).first, 'a board');
  });

  test('backup keeps formatting, drawings and images', () async {
    files['12.img'] = Uint8List.fromList([1, 2, 3]);
    store
      ..add(
        TextNote(text: 'Hi 👋 you', styles: [1, 1, 0, 0, 0, 18, 18, 18, 18]),
      )
      ..add(
        Drawing(
          strokes: [
            Stroke(
              points: const [Offset(0, 3999.9), Offset(4000, 12.3)],
              color: 3,
              width: 5,
            ),
          ],
          images: const [
            BoardImage(file: '12.img', rect: Rect.fromLTWH(1, 2, 3, 4)),
          ],
        ),
      );
    final json = await store.exportBackup();
    files.clear();
    await store.replaceAll(AppStore.readBackup(json));
    final text = store.active.whereType<TextNote>().single;
    expect(text.styles, [1, 1, 0, 0, 0, 18, 18, 18, 18]);
    final d = store.active.whereType<Drawing>().single;
    expect((d.strokes.single.points[0].dy - 3999.9).abs(), lessThan(0.01));
    expect((d.strokes.single.points[1].dy - 12.3).abs(), lessThan(0.01));
    expect(d.images.single.rect, const Rect.fromLTWH(1, 2, 3, 4));
    expect(files['12.img'], [1, 2, 3]);
  });

  test('a backup cannot write outside the image folder', () async {
    await store.replaceAll(
      AppStore.readBackup(
        '{"app":"keepme","version":2,"notes":[],'
        '"images":{"../keepme.json":"${base64Encode([1])}"}}',
      ),
    );
    expect(files, isEmpty);
  });
}
