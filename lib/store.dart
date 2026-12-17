import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;

import 'images.dart';
import 'models.dart';

typedef MissingEntry = ({Cart cart, Item item});
typedef Backup = ({List<Note> notes, Map<String, Uint8List> images});

enum SortMode { modified, name, type, shopping }

/// Holds all app data. Every change is saved and, when it affects the
/// schedule, reminders are updated.
class AppStore extends ChangeNotifier {
  AppStore({
    required this.persist,
    required this.syncReminders,
    required this.images,
  });

  final Future<void> Function(String json) persist;
  final Future<void> Function(List<Cart> active) syncReminders;
  final BoardImages images;

  List<Note> _notes = [];
  ThemeMode _themeMode = ThemeMode.system;
  SortMode _sort = SortMode.modified;
  bool _saving = false;
  bool _saveAgain = false;
  String? _scheduleKey;
  bool _askedExactAlarms = false;

  /// Set when the last save failed, so the UI can warn about it.
  final ValueNotifier<Object?> saveError = ValueNotifier(null);

  ThemeMode get themeMode => _themeMode;

  set themeMode(ThemeMode mode) {
    _themeMode = mode;
    changed();
  }

  /// Whether the user was already asked to allow exact reminders.
  bool get askedExactAlarms => _askedExactAlarms;

  void markExactAlarmsAsked() {
    _askedExactAlarms = true;
    changed();
  }

  /// Schedules all reminders again, after a permission changed.
  void rescheduleReminders() {
    _scheduleKey = null;
    _updateReminders();
  }

  SortMode get sort => _sort;

  set sort(SortMode mode) {
    _sort = mode;
    changed();
  }

  List<Note> get active => _sorted(_notes.where((n) => !n.archived));

  List<Note> get archived => _sorted(_notes.where((n) => n.archived));

  /// Running checklists, next shopping trip first.
  List<Cart> get activeCarts =>
      _notes.whereType<Cart>().where((c) => !c.archived).toList()
        ..sort((a, b) => a.when.compareTo(b.when));

  bool get isEmpty => _notes.isEmpty;

  Note? note(int id) => _notes.where((n) => n.id == id).firstOrNull;

  Cart? cart(int id) => switch (note(id)) {
    final Cart c => c,
    _ => null,
  };

  List<Note> _sorted(Iterable<Note> notes) {
    int byModified(Note a, Note b) => b.modified.compareTo(a.modified);
    int compare(Note a, Note b) {
      if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
      final order = switch (_sort) {
        SortMode.modified => 0,
        SortMode.name => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        SortMode.type => a.type.index.compareTo(b.type.index),
        SortMode.shopping => switch ((a, b)) {
          (final Cart a, final Cart b) => a.when.compareTo(b.when),
          // Text notes and drawings have no date, so they come last.
          (Cart(), _) => -1,
          (_, Cart()) => 1,
          _ => 0,
        },
      };
      return order != 0 ? order : byModified(a, b);
    }

    return notes.toList()..sort(compare);
  }

  List<MissingEntry> get notFound => [
    for (final c in [
      ...activeCarts,
      ..._notes.whereType<Cart>().where((c) => c.archived).toList()
        ..sort((a, b) => b.when.compareTo(a.when)),
    ])
      for (final i in c.items)
        if (i.status == ItemStatus.missing && !i.handled) (cart: c, item: i),
  ];

  /// Call after editing in place. Pass the [edited] note when its own content
  /// changed, which updates its modified date.
  void changed([Note? edited]) {
    edited?.modified = DateTime.now();
    notifyListeners();
    _save();
    _updateReminders();
  }

  /// Writes one file at a time. Changes made meanwhile share the next write.
  Future<void> _save() async {
    if (_saving) {
      _saveAgain = true;
      return;
    }
    _saving = true;
    do {
      _saveAgain = false;
      try {
        await persist(jsonEncode(_toJson()));
        saveError.value = null;
      } catch (e) {
        saveError.value = e;
      }
    } while (_saveAgain);
    _saving = false;
  }

  void _updateReminders() {
    final carts = activeCarts;
    final key = [for (final c in carts) '${c.id}|${c.when}|${c.name}']
        .join('\n');
    if (key == _scheduleKey) return;
    _scheduleKey = key;
    syncReminders(carts);
  }

  void add(Note note) {
    _notes.add(note);
    changed();
  }

  void delete(Note note) {
    _notes.remove(note);
    changed();
  }

  void addAll(Iterable<Note> notes) {
    _notes.addAll(notes);
    changed();
  }

  void deleteAll(Iterable<Note> notes) {
    final gone = notes.toSet();
    _notes.removeWhere(gone.contains);
    changed();
  }

  void setArchived(Note note, bool archived) {
    note.archived = archived;
    changed();
  }

  void setPinned(Note note, bool pinned) {
    note.pinned = pinned;
    changed();
  }

  /// Marks [item], or clears the mark when it already has that status.
  void toggleStatus(Cart cart, Item item, ItemStatus status) {
    item.status = item.status == status ? ItemStatus.open : status;
    item.handled = false;
    changed(cart);
  }

  void addToCart(Iterable<MissingEntry> entries, Cart target) {
    for (final e in entries) {
      if (identical(e.cart, target)) {
        e.item.status = ItemStatus.open;
      } else {
        target.items.add(Item(name: e.item.name, quantity: e.item.quantity));
        e.item.handled = true;
      }
    }
    changed(target);
  }

  void setHandled(Iterable<Item> items, bool handled) {
    for (final i in items) {
      i.handled = handled;
    }
    changed();
  }

  Set<String> get imageFiles => {
    for (final d in _notes.whereType<Drawing>())
      for (final i in d.images) i.file,
  };

  Map<String, dynamic> _toJson() => {
    'app': 'keepme',
    'version': 2,
    'theme': _themeMode.name,
    'sort': _sort.name,
    'askedExactAlarms': _askedExactAlarms,
    'notes': [for (final n in _notes) n.toJson()],
  };

  /// Everything in one file, including the images on the boards.
  Future<String> exportBackup() async {
    final data = _toJson();
    final files = <String, String>{};
    for (final file in imageFiles) {
      final bytes = await images.read(file);
      if (bytes != null) files[file] = base64Encode(bytes);
    }
    return jsonEncode({...data, 'images': files});
  }

  /// Loads the saved data at startup. Throws [FormatException] if unreadable.
  void load(String? json) {
    if (json != null) {
      final data = _decode(json);
      _notes = _readNotes(data);
      _themeMode = ThemeMode.values.asNameMap()[data['theme']] ?? _themeMode;
      _sort = SortMode.values.asNameMap()[data['sort']] ?? _sort;
      _askedExactAlarms = data['askedExactAlarms'] == true;
    }
    _updateReminders();
  }

  /// Reads a backup without applying it. Throws [FormatException] if invalid.
  static Backup readBackup(String json) {
    final data = _decode(json);
    final files = data['images'];
    return (
      notes: _readNotes(data),
      images: {
        if (files is Map<String, dynamic>)
          for (final MapEntry(:key, :value) in files.entries)
            if (value is String) key: base64Decode(value),
      },
    );
  }

  Future<void> replaceAll(Backup backup) async {
    await _restoreImages(backup);
    _notes = [...backup.notes];
    changed();
  }

  /// Adds notes that are not in the app yet and returns how many were added.
  Future<int> merge(Backup backup) async {
    await _restoreImages(backup);
    final known = {for (final n in _notes) n.id};
    final added = backup.notes.where((n) => known.add(n.id)).toList();
    _notes.addAll(added);
    changed();
    return added.length;
  }

  Future<void> _restoreImages(Backup backup) async {
    for (final MapEntry(:key, :value) in backup.images.entries) {
      await images.restore(key, value);
    }
  }

  static Map<String, dynamic> _decode(String json) {
    final data = jsonDecode(json);
    if (data is! Map<String, dynamic> || data['app'] != 'keepme') {
      throw const FormatException('This is not a KeepMe backup file.');
    }
    if (data['version'] != 1 && data['version'] != 2) {
      throw const FormatException('This backup needs a newer app version.');
    }
    return data;
  }

  static List<Note> _readNotes(Map<String, dynamic> data) {
    try {
      return [
        // Version 1 only had checklists and called them carts.
        for (final n in (data['notes'] ?? data['carts']) as List)
          Note.fromJson(n as Map<String, dynamic>),
      ];
      // Wrong field types or enum names in a damaged file.
      // ignore: avoid_catching_errors
    } on Error {
      throw const FormatException('The file is damaged.');
    }
  }
}
