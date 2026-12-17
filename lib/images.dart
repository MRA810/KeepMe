import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import 'models.dart';

/// Reads, writes and decodes the images used on drawing boards. Listeners
/// are told when an image that was asked for has finished loading.
class BoardImages extends ChangeNotifier {
  BoardImages({required this.read, required this.write});

  /// Returns null when the image does not exist.
  final Future<Uint8List?> Function(String file) read;
  final Future<void> Function(String file, Uint8List bytes) write;

  final _loaded = <String, ui.Image?>{};

  /// File names come from backups too, so anything else is refused.
  static bool isValidName(String file) => RegExp(r'^\d+\.img$').hasMatch(file);

  /// The decoded image, or null while it loads or when it is missing.
  ui.Image? operator [](String file) {
    if (!_loaded.containsKey(file)) {
      _loaded[file] = null;
      _load(file);
    }
    return _loaded[file];
  }

  Future<void> _load(String file) async {
    try {
      final bytes = isValidName(file) ? await read(file) : null;
      if (bytes == null) return;
      _loaded[file] = await _decode(bytes);
      notifyListeners();
    } catch (e) {
      debugPrint('Loading image $file failed: $e');
    }
  }

  static Future<ui.Image> _decode(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }

  /// Stores a new image. Throws if [bytes] is not a readable image.
  Future<(String file, ui.Image image)> add(Uint8List bytes) async {
    final image = await _decode(bytes);
    final file = '${newId()}.img';
    await write(file, bytes);
    _loaded[file] = image;
    return (file, image);
  }

  /// Puts an image from a backup in place.
  Future<void> restore(String file, Uint8List bytes) async {
    if (!isValidName(file)) return;
    await write(file, bytes);
    _loaded.remove(file);
  }
}
