import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../store.dart';
import 'cart_editor.dart';
import 'cart_page.dart';
import 'common.dart';
import 'drawing_page.dart';
import 'text_page.dart';
import 'theme.dart';

void openNote(BuildContext context, AppStore store, Note note) =>
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => switch (note) {
          Cart() => CartPage(store: store, cartId: note.id),
          TextNote() => TextPage(store: store, note: note),
          Drawing() => DrawingPage(store: store, drawing: note),
        },
      ),
    );

/// Saves a text note or drawing while it is open. A new one joins the store
/// once it has content, and a deleted one does not come back.
class NoteSession {
  NoteSession(this.store, this.note) : _added = store.note(note.id) != null;

  final AppStore store;
  final Note note;
  bool _added;

  void commit() {
    if (_added) {
      if (store.note(note.id) != null) store.changed(note);
    } else if (!note.isBlank) {
      _added = true;
      note.modified = DateTime.now();
      store.add(note);
    }
  }
}

/// App bar for text notes and drawings. Tapping the title renames the note.
AppBar noteAppBar(
  BuildContext context,
  NoteSession session, {
  List<Widget> actions = const [],
  VoidCallback? beforeAction,
}) {
  final note = session.note;
  return AppBar(
    backgroundColor: cartColor(context, note.color),
    scrolledUnderElevation: 0,
    title: Tooltip(
      message: 'Change name and color',
      child: InkWell(
        customBorder: squircle(14),
        onTap: () => _editDetails(context, session),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(note.title),
        ),
      ),
    ),
    actions: [
      ...actions,
      if (session.store.note(note.id) != null)
        NoteMenu(
          store: session.store,
          note: note,
          beforeAction: beforeAction,
          onGone: () => Navigator.pop(context),
        )
      else
        IconButton(
          icon: const Icon(Icons.palette_rounded),
          tooltip: 'Name and color',
          onPressed: () => _editDetails(context, session),
        ),
    ],
  );
}

Future<void> _editDetails(BuildContext context, NoteSession session) async {
  final saved = await showDialog<bool>(
    context: context,
    builder: (_) => _DetailsDialog(note: session.note),
  );
  if (saved ?? false) {
    session.commit();
    // A still empty note is not in the store, but its color may have changed.
    if (context.mounted) (context as Element).markNeedsBuild();
  }
}

class _DetailsDialog extends StatefulWidget {
  const _DetailsDialog({required this.note});

  final Note note;

  @override
  State<_DetailsDialog> createState() => _DetailsDialogState();
}

class _DetailsDialogState extends State<_DetailsDialog> {
  late final _name = TextEditingController(text: widget.note.name);
  late int _color = widget.note.color;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    widget.note
      ..name = _name.text.trim()
      ..color = _color;
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Name and color'),
    scrollable: true,
    content: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _name,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Name'),
          onSubmitted: (_) => _save(),
        ),
        const SizedBox(height: 20),
        ColorPicker(
          value: _color,
          onChanged: (c) => setState(() => _color = c),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _save, child: const Text('Save')),
    ],
  );
}

enum NoteAction { select, pin, edit, archive, restore, delete }

/// Pin, edit, archive or restore, and delete, shared by the cards and pages.
class NoteMenu extends StatelessWidget {
  const NoteMenu({
    super.key,
    required this.store,
    required this.note,
    this.beforeAction,
    this.onGone,
    this.onSelect,
  });

  final AppStore store;
  final Note note;

  /// Lets an open editor save first.
  final VoidCallback? beforeAction;

  /// Called when the note leaves the list it was shown in.
  final VoidCallback? onGone;

  /// Starts selecting several notes; only offered on the cards.
  final VoidCallback? onSelect;

  Future<void> _run(BuildContext context, NoteAction action) async {
    beforeAction?.call();
    // The card that opened this menu can be gone once the action is done.
    final page = Navigator.of(context).context;
    switch (action) {
      case NoteAction.select:
        onSelect?.call();
      case NoteAction.pin:
        store.setPinned(note, !note.pinned);
      case NoteAction.edit:
        if (note case final Cart cart) {
          await CartEditor.edit(store: store, cart: cart).open(context);
        } else {
          await _editDetails(context, NoteSession(store, note));
        }
      case NoteAction.archive:
        archiveNote(context, store, note);
        onGone?.call();
      case NoteAction.restore:
        if (note case final Cart cart) {
          final saved = await CartEditor.restore(
            store: store,
            cart: cart,
          ).open(context);
          if (saved == null) return;
        } else {
          store.setArchived(note, false);
        }
        if (page.mounted) {
          showMessage(page, '"${note.title}" is back on the home page');
        }
        onGone?.call();
      case NoteAction.delete:
        final listed = store.notFound.where((e) => e.cart == note).length;
        final ok = await confirm(
          context,
          title: 'Delete "${note.title}"?',
          message: listed == 0
              ? 'It will be removed with everything in it.'
              : 'The cart and its items will be deleted, including $listed '
                    'in the Not found list.',
          action: 'Delete',
        );
        if (!ok || !page.mounted) return;
        store.delete(note);
        showMessage(
          page,
          '"${note.title}" deleted',
          onUndo: () => store.add(note),
        );
        onGone?.call();
    }
  }

  @override
  Widget build(BuildContext context) => PopupMenuButton<NoteAction>(
    tooltip: 'Options',
    onSelected: (a) => _run(context, a),
    itemBuilder: (_) => [
      if (onSelect != null)
        const PopupMenuItem(value: NoteAction.select, child: Text('Select')),
      PopupMenuItem(
        value: NoteAction.pin,
        child: Text(note.pinned ? 'Unpin' : 'Pin to top'),
      ),
      PopupMenuItem(
        value: NoteAction.edit,
        child: Text(note is Cart ? 'Edit' : 'Name and color'),
      ),
      if (note.archived)
        const PopupMenuItem(value: NoteAction.restore, child: Text('Restore'))
      else
        const PopupMenuItem(value: NoteAction.archive, child: Text('Archive')),
      const PopupMenuItem(value: NoteAction.delete, child: Text('Delete')),
    ],
  );
}

void archiveNote(BuildContext context, AppStore store, Note note) {
  store.setArchived(note, true);
  showMessage(
    context,
    '"${note.title}" moved to the archive',
    onUndo: () => store.setArchived(note, false),
  );
}
