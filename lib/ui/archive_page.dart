import 'package:material_ui/material_ui.dart';

import '../store.dart';
import 'common.dart';
import 'note_grid.dart';
import 'selection.dart';

class ArchivePage extends StatefulWidget {
  const ArchivePage({super.key, required this.store});

  final AppStore store;

  @override
  State<ArchivePage> createState() => _ArchivePageState();
}

class _ArchivePageState extends State<ArchivePage> {
  final _selection = NoteSelection();

  @override
  void dispose() {
    _selection.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.store, _selection]),
    builder: (context, _) {
      final store = widget.store;
      final notes = store.archived;
      return PopScope(
        canPop: !_selection.isActive,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _selection.clear();
        },
        child: Scaffold(
          appBar: _selection.isActive
              ? selectionAppBar(
                  context,
                  store: store,
                  selection: _selection,
                  notes: notes,
                )
              : AppBar(title: const Text('Archive')),
          body: notes.isEmpty
              ? const EmptyState(
                  icon: Icons.archive_rounded,
                  text: 'Anything you archive is kept here.',
                )
              : NoteGrid(
                  store: store,
                  notes: notes,
                  selection: _selection,
                  bottomPadding: 12 + MediaQuery.paddingOf(context).bottom,
                ),
        ),
      );
    },
  );
}
