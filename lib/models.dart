import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

enum ItemStatus { open, found, missing }

int _lastId = 0;

/// Time-based id that is unique even when several are created in one tick.
int newId() {
  final now = DateTime.now().microsecondsSinceEpoch;
  return _lastId = now > _lastId ? now : _lastId + 1;
}

class Item {
  Item({
    int? id,
    required this.name,
    this.quantity = 1,
    this.status = ItemStatus.open,
    this.handled = false,
  }) : id = id ?? newId();

  factory Item.fromJson(Map<String, dynamic> json) => Item(
    id: json['id'] as int,
    name: json['name'] as String,
    quantity: (json['quantity'] as num).toDouble(),
    status: ItemStatus.values.byName(json['status'] as String),
    handled: json['handled'] as bool? ?? false,
  );

  final int id;
  String name;
  double quantity;
  ItemStatus status;

  /// A missing item that was already re-added to a cart or dismissed, so it
  /// keeps its red mark but no longer shows in the "Not found" list.
  bool handled;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'quantity': quantity,
    'status': status.name,
    'handled': handled,
  };
}

/// The order here is the order used when sorting by type.
enum NoteType { checklist, text, drawing }

/// Anything shown as a card on the home page.
sealed class Note {
  Note({
    int? id,
    required this.name,
    required this.color,
    this.archived = false,
    this.pinned = false,
    DateTime? modified,
  }) : id = id ?? newId(),
       modified = modified ?? DateTime.now();

  static Note fromJson(Map<String, dynamic> json) {
    // Backups from version 1 have no type on some carts and no dates.
    final type = NoteType.values.byName(json['type'] as String? ?? 'checklist');
    final note = switch (type) {
      NoteType.checklist => Cart._fromJson(json),
      NoteType.text => TextNote._fromJson(json),
      NoteType.drawing => Drawing._fromJson(json),
    };
    final modified = json['modified'] as String?;
    return note
      ..archived = json['archived'] as bool? ?? false
      ..pinned = json['pinned'] as bool? ?? false
      ..modified = modified == null
          ? DateTime.fromMicrosecondsSinceEpoch(note.id)
          : DateTime.parse(modified);
  }

  final int id;
  String name;

  /// Index into the cart palette.
  int color;
  bool archived;
  bool pinned;
  DateTime modified;

  NoteType get type;

  /// Whether there is nothing worth keeping yet.
  bool get isBlank;

  String get title => name.isEmpty ? 'Untitled' : name;

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type.name,
    'name': name,
    'color': color,
    'archived': archived,
    'pinned': pinned,
    'modified': modified.toIso8601String(),
    ..._content(),
  };

  Map<String, dynamic> _content();
}

/// A shopping checklist.
class Cart extends Note {
  Cart({
    super.id,
    required super.name,
    required this.when,
    required super.color,
    super.archived,
    super.pinned,
    List<Item>? items,
  }) : items = items ?? [];

  factory Cart._fromJson(Map<String, dynamic> json) => Cart(
    id: json['id'] as int,
    name: json['name'] as String,
    when: DateTime.parse(json['when'] as String),
    color: json['color'] as int,
    items: [
      for (final i in json['items'] as List)
        Item.fromJson(i as Map<String, dynamic>),
    ],
  );

  /// Shopping day and time, in local time.
  DateTime when;
  final List<Item> items;

  int count(ItemStatus status) => items.where((i) => i.status == status).length;

  @override
  NoteType get type => NoteType.checklist;

  @override
  bool get isBlank => false;

  @override
  Map<String, dynamic> _content() => {
    'when': when.toIso8601String(),
    'items': [for (final i in items) i.toJson()],
  };
}

class TextNote extends Note {
  TextNote({
    super.id,
    super.name = '',
    super.color = 0,
    this.text = '',
    List<int>? styles,
  }) : styles = styles ?? List.filled(text.length, 0);

  factory TextNote._fromJson(Map<String, dynamic> json) {
    final text = json['text'] as String;
    final styles = <int>[
      for (final run in json['styles'] as List)
        ...List.filled((run as List)[0] as int, run[1] as int),
    ];
    if (styles.length != text.length) {
      throw const FormatException('The file is damaged.');
    }
    return TextNote(
      id: json['id'] as int,
      name: json['name'] as String,
      color: json['color'] as int,
      text: text,
      styles: styles,
    );
  }

  String text;

  /// One style per UTF-16 unit of [text]; see `styled_text.dart`.
  List<int> styles;

  @override
  NoteType get type => NoteType.text;

  @override
  bool get isBlank => name.isEmpty && text.trim().isEmpty;

  /// Falls back to the first written line.
  @override
  String get title => name.isNotEmpty
      ? name
      : text
                .split('\n')
                .map((l) => l.trim())
                .where((l) => l.isNotEmpty)
                .firstOrNull ??
            super.title;

  @override
  Map<String, dynamic> _content() {
    final runs = <List<int>>[];
    for (final s in styles) {
      if (runs.isNotEmpty && runs.last[1] == s) {
        runs.last[0]++;
      } else {
        runs.add([1, s]);
      }
    }
    return {'text': text, 'styles': runs};
  }
}

/// A finished pen or eraser line. Never changed after it is created.
class Stroke {
  Stroke({
    required this.points,
    required this.color,
    required this.width,
    this.erase = false,
  });

  factory Stroke.fromJson(Map<String, dynamic> json) {
    final bytes = base64Decode(json['points'] as String);
    final data = ByteData.sublistView(bytes);
    return Stroke(
      points: [
        for (var i = 0; i + 3 < bytes.length; i += 4)
          Offset(
            data.getUint16(i, Endian.little) / _precision,
            data.getUint16(i + 2, Endian.little) / _precision,
          ),
      ],
      color: json['color'] as int,
      width: (json['width'] as num).toDouble(),
      erase: json['erase'] as bool? ?? false,
    );
  }

  /// Keeps board coordinates within 16 bits.
  static const _precision = 10;

  final List<Offset> points;

  /// Index into the ink palette.
  final int color;
  final double width;
  final bool erase;

  late final String _encoded = () {
    final data = ByteData(points.length * 4);
    for (final (i, p) in points.indexed) {
      data
        ..setUint16(i * 4, (p.dx * _precision).round(), Endian.little)
        ..setUint16(i * 4 + 2, (p.dy * _precision).round(), Endian.little);
    }
    return base64Encode(data.buffer.asUint8List());
  }();

  Map<String, dynamic> toJson() => {
    'points': _encoded,
    'color': color,
    'width': width,
    if (erase) 'erase': true,
  };
}

/// An image placed on a board. [file] is a name in the image folder.
class BoardImage {
  const BoardImage({required this.file, required this.rect});

  factory BoardImage.fromJson(Map<String, dynamic> json) {
    final r = (json['rect'] as List).cast<num>();
    return BoardImage(
      file: json['file'] as String,
      rect: Rect.fromLTWH(
        r[0].toDouble(),
        r[1].toDouble(),
        r[2].toDouble(),
        r[3].toDouble(),
      ),
    );
  }

  final String file;
  final Rect rect;

  Map<String, dynamic> toJson() => {
    'file': file,
    'rect': [rect.left, rect.top, rect.width, rect.height],
  };
}

class Drawing extends Note {
  Drawing({
    super.id,
    super.name = '',
    super.color = 0,
    this.strokes = const [],
    this.images = const [],
  });

  factory Drawing._fromJson(Map<String, dynamic> json) => Drawing(
    id: json['id'] as int,
    name: json['name'] as String,
    color: json['color'] as int,
    strokes: [
      for (final s in json['strokes'] as List)
        Stroke.fromJson(s as Map<String, dynamic>),
    ],
    images: [
      for (final i in json['images'] as List)
        BoardImage.fromJson(i as Map<String, dynamic>),
    ],
  );

  /// Width and height of every board.
  static const boardSize = 4000.0;

  /// Both lists are replaced, never changed in place, so undo can keep them.
  List<Stroke> strokes;
  List<BoardImage> images;

  @override
  NoteType get type => NoteType.drawing;

  @override
  bool get isBlank => name.isEmpty && strokes.isEmpty && images.isEmpty;

  @override
  Map<String, dynamic> _content() => {
    'strokes': [for (final s in strokes) s.toJson()],
    'images': [for (final i in images) i.toJson()],
  };
}

/// "2" rather than "2.0", but "1.5" stays as it is.
String formatQuantity(double q) =>
    q == q.roundToDouble() ? q.toStringAsFixed(0) : '$q';

double? parseQuantity(String text) {
  final q = double.tryParse(text.trim().replaceAll(',', '.'));
  return q != null && q.isFinite && q > 0 ? q : null;
}
