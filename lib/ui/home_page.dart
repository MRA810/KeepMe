import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../reminders.dart';
import '../store.dart';
import 'about_page.dart';
import 'archive_page.dart';
import 'backup.dart';
import 'cart_editor.dart';
import 'common.dart';
import 'not_found_page.dart';
import 'note_actions.dart';
import 'note_grid.dart';
import 'selection.dart';
import 'theme.dart';

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.store,
    required this.permissions,
    required this.dataWasDamaged,
  });

  final AppStore store;
  final ReminderPermissions permissions;
  final bool dataWasDamaged;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _selection = NoteSelection();

  AppStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    store.saveError.addListener(_onSaveError);
    if (widget.dataWasDamaged) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        showMessage(
          context,
          'Your saved data could not be read. You can restore a backup.',
        );
      });
    }
  }

  @override
  void dispose() {
    store.saveError.removeListener(_onSaveError);
    _selection.dispose();
    super.dispose();
  }

  void _onSaveError() {
    if (store.saveError.value != null && mounted) {
      showMessage(context, 'Changes could not be saved. Check free storage.');
    }
  }

  void _push(Widget page) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

  Future<void> _create() async {
    final type = await showModalBottomSheet<NoteType>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (type, icon, title, subtitle) in const [
              (
                NoteType.checklist,
                Icons.checklist_rounded,
                'Checklist',
                'A shopping cart with items and reminders',
              ),
              (
                NoteType.text,
                Icons.notes_rounded,
                'Text note',
                'Formatted text that also does the math',
              ),
              (
                NoteType.drawing,
                Icons.draw_rounded,
                'Drawing board',
                'Brushes, colors and images',
              ),
            ])
              ListTile(
                leading: Icon(icon),
                title: Text(title),
                subtitle: Text(subtitle),
                onTap: () => Navigator.pop(context, type),
              ),
          ],
        ),
      ),
    );
    if (type == null || !mounted) return;
    switch (type) {
      case NoteType.checklist:
        await _createCart();
      case NoteType.text:
        openNote(context, store, TextNote());
      case NoteType.drawing:
        openNote(context, store, Drawing());
    }
  }

  Future<void> _createCart() async {
    final cart = await CartEditor.create(store: store).open(context);
    if (cart == null) return;
    final permissions = widget.permissions;
    final allowed = await permissions.requestNotifications();
    if (!mounted) return;
    if (!allowed) {
      showMessage(
        context,
        'Notifications are off, so reminders will not show. '
        'Turn them on in Android settings.',
      );
      return;
    }
    if (store.askedExactAlarms || await permissions.canBeExact()) return;
    if (!mounted) return;
    store.markExactAlarmsAsked();
    final open = await confirm(
      context,
      title: 'Reminders on time?',
      message:
          'Android may show reminders late unless you allow KeepMe to set '
          'alarms. Turn on "Allow setting alarms and reminders" on the next '
          'screen.',
      action: 'Open settings',
      cancel: 'Not now',
    );
    if (!open) return;
    await permissions.requestExact();
    store.rescheduleReminders();
  }

  Future<void> _pickTheme() async {
    final mode = await showDialog<ThemeMode>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Theme'),
        children: [
          for (final (mode, label, icon) in const [
            (ThemeMode.system, 'Same as phone', Icons.brightness_auto_rounded),
            (ThemeMode.light, 'Light', Icons.light_mode_rounded),
            (ThemeMode.dark, 'Dark', Icons.dark_mode_rounded),
          ])
            ListTile(
              leading: Icon(icon),
              title: Text(label),
              selected: store.themeMode == mode,
              trailing: store.themeMode == mode
                  ? const Icon(Icons.check_rounded)
                  : null,
              onTap: () => Navigator.pop(context, mode),
            ),
        ],
      ),
    );
    if (mode != null) store.themeMode = mode;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([store, _selection]),
    builder: (context, _) {
      final notes = store.active;
      final missing = store.notFound.length;
      final scheme = Theme.of(context).colorScheme;
      final selecting = _selection.isActive;
      return PopScope(
        canPop: !selecting,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _selection.clear();
        },
        child: Scaffold(
          appBar: selecting
              ? selectionAppBar(
                  context,
                  store: store,
                  selection: _selection,
                  notes: notes,
                )
              : AppBar(
                  title: const Text('KeepMe'),
                  actions: [
                    PopupMenuButton<SortMode>(
                      icon: const Icon(Icons.sort_rounded),
                      tooltip: 'Sort',
                      onSelected: (mode) => store.sort = mode,
                      itemBuilder: (_) => [
                        for (final (mode, label) in const [
                          (SortMode.modified, 'Date modified'),
                          (SortMode.name, 'Name'),
                          (SortMode.type, 'Type'),
                          (SortMode.shopping, 'Shopping date'),
                        ])
                          CheckedPopupMenuItem(
                            value: mode,
                            checked: store.sort == mode,
                            child: Text(label),
                          ),
                      ],
                    ),
                    IconButton(
                      icon: const Icon(Icons.archive_rounded),
                      tooltip: 'Archive',
                      onPressed: () => _push(ArchivePage(store: store)),
                    ),
                    PopupMenuButton<VoidCallback>(
                      onSelected: (run) => run(),
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: _pickTheme,
                          child: const Text('Theme'),
                        ),
                        PopupMenuItem(
                          value: () => saveBackup(context, store),
                          child: const Text('Save backup'),
                        ),
                        PopupMenuItem(
                          value: () => restoreBackup(context, store),
                          child: const Text('Restore backup'),
                        ),
                        PopupMenuItem(
                          value: () => _push(const AboutPage()),
                          child: const Text('About'),
                        ),
                      ],
                    ),
                  ],
                ),
          body: notes.isEmpty
              ? const EmptyState(
                  icon: Icons.note_add_rounded,
                  text: 'Nothing here yet. Tap + to create a checklist, note or drawing.',
                )
              // The padding leaves room for the + button.
              : NoteGrid(
                  store: store,
                  notes: notes,
                  selection: _selection,
                  bottomPadding: 88,
                ),
          floatingActionButton: selecting
              ? null
              : FloatingActionButton(
                  onPressed: _create,
                  tooltip: 'Create',
                  child: const Icon(Icons.add_rounded),
                ),
          bottomNavigationBar: SafeArea(
            top: false,
            minimum: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Material(
                color: missing > 0
                    ? scheme.errorContainer
                    : scheme.surfaceContainerHigh,
                shape: squircle(26),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  onTap: () => _push(NotFoundPage(store: store)),
                  textColor: missing > 0 ? scheme.onErrorContainer : null,
                  iconColor: missing > 0 ? scheme.onErrorContainer : null,
                  leading: const Icon(Icons.remove_shopping_cart_rounded),
                  title: const Text('Not found'),
                  subtitle: Text(
                    missing == 0
                        ? 'Nothing missing'
                        : '$missing ${missing == 1 ? 'item' : 'items'} to buy '
                              'another time',
                  ),
                  trailing: const Icon(Icons.keyboard_arrow_up_rounded),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
