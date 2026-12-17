import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../store.dart';
import 'common.dart';

Future<void> saveBackup(BuildContext context, AppStore store) async {
  final day = DateTime.now().toIso8601String().substring(0, 10);
  try {
    final uri = await FilePicker.saveFile(
      fileName: 'keepme-backup-$day.json',
      bytes: utf8.encode(await store.exportBackup()),
      mimeType: 'application/json',
    );
    if (uri != null && context.mounted) showMessage(context, 'Backup saved');
  } catch (e) {
    debugPrint('Backup failed: $e');
    if (context.mounted) showMessage(context, 'The backup could not be saved');
  }
}

enum _RestoreChoice { merge, replace }

Future<void> restoreBackup(BuildContext context, AppStore store) async {
  final Backup backup;
  try {
    final file = await FilePicker.pickFile();
    if (file == null) return;
    backup = AppStore.readBackup(utf8.decode(await file.readAsBytes()));
  } catch (e) {
    debugPrint('Reading the backup failed: $e');
    if (context.mounted) {
      showMessage(context, 'That file is not a readable KeepMe backup');
    }
    return;
  }
  if (!context.mounted) return;

  var choice = _RestoreChoice.replace;
  if (!store.isEmpty) {
    final picked = await showDialog<_RestoreChoice>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Restore backup'),
        content: Text(
          'The backup has ${_count(backup.notes.length)}.\n\n'
          'Merge adds the notes you do not have and leaves your current ones '
          'unchanged.\n\n'
          'Replace deletes everything in the app first.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, _RestoreChoice.replace),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text('Replace'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, _RestoreChoice.merge),
            child: const Text('Merge'),
          ),
        ],
      ),
    );
    if (picked == null || !context.mounted) return;
    choice = picked;
  }

  var count = backup.notes.length;
  try {
    if (choice == _RestoreChoice.merge) {
      count = await store.merge(backup);
    } else {
      await store.replaceAll(backup);
    }
  } catch (e) {
    debugPrint('Restoring failed: $e');
    if (context.mounted) {
      showMessage(context, 'The backup could not be restored');
    }
    return;
  }
  if (context.mounted) showMessage(context, '${_count(count)} restored');
}

String _count(int n) => n == 1 ? '1 note' : '$n notes';
