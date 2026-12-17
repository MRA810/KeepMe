import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../store.dart';
import 'common.dart';

/// The notes picked on one page, by id.
class NoteSelection extends ValueNotifier<Set<int>> {
  NoteSelection() : super(const {});

  bool get isActive => value.isNotEmpty;

  void toggle(Note note) => value = value.contains(note.id)
      ? ({...value}..remove(note.id))
      : {...value, note.id};

  void clear() => value = const {};
}

/// Replaces a page's app bar while notes are selected.
AppBar selectionAppBar(
  BuildContext context, {
  required AppStore store,
  required NoteSelection selection,
  required List<Note> notes,
}) {
  final chosen = notes.where((n) => selection.value.contains(n.id)).toList();
  final all = chosen.length == notes.length;
  return AppBar(
    backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
    leading: IconButton(
      icon: const Icon(Icons.close_rounded),
      tooltip: 'Stop selecting',
      onPressed: selection.clear,
    ),
    title: Text('${chosen.length} selected'),
    actions: [
      IconButton(
        icon: Icon(all ? Icons.deselect_rounded : Icons.select_all_rounded),
        tooltip: all ? 'Select none' : 'Select all',
        onPressed: () =>
            selection.value = all ? const {} : {for (final n in notes) n.id},
      ),
      IconButton(
        icon: const Icon(Icons.delete_outline_rounded),
        tooltip: 'Delete selected',
        onPressed: () => _delete(context, store, selection, chosen),
      ),
    ],
  );
}

Future<void> _delete(
  BuildContext context,
  AppStore store,
  NoteSelection selection,
  List<Note> chosen,
) async {
  final what = chosen.length == 1
      ? '"${chosen.single.title}"'
      : '${chosen.length} notes';
  final listed = store.notFound.where((e) => chosen.contains(e.cart)).length;
  final ok = await confirm(
    context,
    title: 'Delete $what?',
    message: listed == 0
        ? 'Everything in ${chosen.length == 1 ? 'it' : 'them'} will be '
              'removed.'
        : 'Everything in ${chosen.length == 1 ? 'it' : 'them'} will be '
              'removed, including $listed in the Not found list.',
    action: 'Delete',
  );
  if (!ok || !context.mounted) return;
  selection.clear();
  store.deleteAll(chosen);
  showMessage(context, '$what deleted', onUndo: () => store.addAll(chosen));
}
