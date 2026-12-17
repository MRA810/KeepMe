import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../store.dart';
import 'cart_editor.dart';
import 'common.dart';
import 'theme.dart';

class NotFoundPage extends StatefulWidget {
  const NotFoundPage({super.key, required this.store});

  final AppStore store;

  @override
  State<NotFoundPage> createState() => _NotFoundPageState();
}

class _NotFoundPageState extends State<NotFoundPage> {
  final _selected = <Item>{};

  AppStore get store => widget.store;

  List<MissingEntry> get _chosen =>
      store.notFound.where((e) => _selected.contains(e.item)).toList();

  Future<void> _toNewCart() async {
    // Each draft item remembers where it came from, so that an item removed
    // in the editor stays in this list.
    final drafts = {
      for (final e in _chosen)
        Item(name: e.item.name, quantity: e.item.quantity): e.item,
    };
    final cart = await CartEditor.create(
      store: store,
      draftItems: [...drafts.keys],
    ).open(context);
    if (cart == null || !mounted) return;
    store.setHandled([for (final i in cart.items) ?drafts[i]], true);
    setState(_selected.clear);
    showMessage(context, 'Added to "${cart.name}"');
  }

  Future<void> _toExistingCart() async {
    final cart = await showModalBottomSheet<Cart>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.7,
          ),
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final c in store.activeCarts)
                ListTile(
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: ShapeDecoration(
                      color: cartColor(context, c.color),
                      shape: squircle(14),
                    ),
                  ),
                  title: Text(c.name),
                  subtitle: Text(formatWhen(context, c.when)),
                  onTap: () => Navigator.pop(context, c),
                ),
            ],
          ),
        ),
      ),
    );
    if (cart == null || !mounted) return;
    store.addToCart(_chosen, cart);
    setState(_selected.clear);
    showMessage(context, 'Added to "${cart.name}"');
  }

  void _remove(List<Item> items) {
    store.setHandled(items, true);
    setState(() => _selected.removeAll(items));
    showMessage(
      context,
      items.length == 1
          ? '${items.single.name} removed'
          : '${items.length} items removed',
      onUndo: () => store.setHandled(items, false),
    );
  }

  Future<void> _edit(MissingEntry entry) async {
    final (:cart, :item) = entry;
    final result = await showItemDialog(context, item, deleteLabel: 'Remove');
    if (!mounted) return;
    if (result == ItemDialogResult.saved) store.changed(cart);
    if (result == ItemDialogResult.delete) _remove([item]);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final entries = store.notFound;
      final chosen = _chosen;
      final all = entries.isNotEmpty && chosen.length == entries.length;
      return Scaffold(
        appBar: AppBar(
          title: Text(
            chosen.isEmpty ? 'Not found' : '${chosen.length} selected',
          ),
          actions: [
            if (chosen.isNotEmpty)
              IconButton(
                icon: const Icon(Icons.delete_outline_rounded),
                tooltip: 'Remove from list',
                onPressed: () => _remove([for (final e in chosen) e.item]),
              ),
            if (entries.isNotEmpty)
              IconButton(
                icon: Icon(
                  all ? Icons.deselect_rounded : Icons.select_all_rounded,
                ),
                tooltip: all ? 'Select none' : 'Select all',
                onPressed: () => setState(() {
                  _selected.clear();
                  if (!all) _selected.addAll(entries.map((e) => e.item));
                }),
              ),
          ],
        ),
        body: entries.isEmpty
            ? const EmptyState(
                icon: Icons.task_alt_rounded,
                text: 'Items you mark with a red cross show up here.',
              )
            : ListView(
                children: [
                  for (final e in entries)
                    CheckboxListTile(
                      key: ObjectKey(e.item),
                      controlAffinity: ListTileControlAffinity.leading,
                      value: _selected.contains(e.item),
                      onChanged: (v) => setState(
                        () => v!
                            ? _selected.add(e.item)
                            : _selected.remove(e.item),
                      ),
                      title: Text(
                        '${e.item.name} × ${formatQuantity(e.item.quantity)}',
                      ),
                      subtitle: Text('From ${e.cart.name}'),
                      secondary: IconButton(
                        icon: const Icon(Icons.edit_rounded),
                        tooltip: 'Edit',
                        onPressed: () => _edit(e),
                      ),
                    ),
                ],
              ),
        bottomNavigationBar: chosen.isEmpty
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: store.activeCarts.isEmpty
                              ? null
                              : _toExistingCart,
                          child: const Text('Add to a cart'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          onPressed: _toNewCart,
                          child: const Text('New cart'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
      );
    },
  );
}
