import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// One JSON file plus a folder of images, in the app's private storage.
class Storage {
  Storage._(this._file, this._images);

  final File _file;
  final Directory _images;

  static Future<Storage> open() async {
    final dir = await getApplicationDocumentsDirectory();
    final images = Directory('${dir.path}/images');
    await images.create(recursive: true);
    return Storage._(File('${dir.path}/keepme.json'), images);
  }

  Future<String?> read() async =>
      await _file.exists() ? _file.readAsString() : null;

  /// Writes to a temporary file first, so a crash never leaves half a file.
  Future<void> write(String json) async {
    final tmp = File('${_file.path}.tmp');
    await tmp.writeAsString(json, flush: true);
    await tmp.rename(_file.path);
  }

  /// Keeps an unreadable file instead of overwriting it.
  Future<void> setAside() async {
    final stamp = DateTime.now().millisecondsSinceEpoch;
    await _file.rename('${_file.path}.damaged-$stamp');
  }

  Future<Uint8List?> readImage(String name) async {
    final file = File('${_images.path}/$name');
    return await file.exists() ? file.readAsBytes() : null;
  }

  Future<void> writeImage(String name, Uint8List bytes) =>
      File('${_images.path}/$name').writeAsBytes(bytes, flush: true);

  /// Deletes images that no drawing uses any more.
  Future<void> removeUnusedImages(Set<String> used) async {
    await for (final f in _images.list()) {
      if (f is File && !used.contains(f.uri.pathSegments.last)) {
        await f.delete();
      }
    }
  }
}
