import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../store.dart';
import 'common.dart';
import 'note_actions.dart';
import 'theme.dart';

class CartPage extends StatelessWidget {
  const CartPage({super.key, required this.store, required this.cartId});

  final AppStore store;
  final int cartId;

  void _delete(BuildContext context, Cart cart, Item item) {
    final index = cart.items.indexOf(item);
    cart.items.removeAt(index);
    store.changed(cart);
    showMessage(
      context,
      '${item.name} deleted',
      onUndo: () {
        cart.items.insert(index.clamp(0, cart.items.length), item);
        store.changed(cart);
      },
    );
  }

  Future<void> _edit(BuildContext context, Cart cart, Item item) async {
    final result = await showItemDialog(context, item);
    if (result == ItemDialogResult.saved) store.changed(cart);
    if (result == ItemDialogResult.delete && context.mounted) {
      _delete(context, cart, item);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final cart = store.cart(cartId);
      if (cart == null) return const Scaffold();
      final color = cartColor(context, cart.color);
      void leave() => Navigator.pop(context);
      return Scaffold(
        appBar: AppBar(
          backgroundColor: color,
          scrolledUnderElevation: 0,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(cart.name),
              Text(
                formatWhen(context, cart.when, year: cart.archived),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
          actions: [NoteMenu(store: store, note: cart, onGone: leave)],
        ),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: cart.items.isEmpty
                    ? const EmptyState(
                        icon: Icons.playlist_add_rounded,
                        text: 'No items yet. Add the first one below.',
                      )
                    : ListView(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        children: [
                          for (final item in cart.items)
                            Dismissible(
                              key: ObjectKey(item),
                              background: ColoredBox(
                                color: Theme.of(context)
                                    .colorScheme
                                    .errorContainer,
                              ),
                              onDismissed: (_) => _delete(context, cart, item),
                              child: _ItemRow(
                                store: store,
                                cart: cart,
                                item: item,
                                onEdit: () => _edit(context, cart, item),
                              ),
                            ),
                          if (!cart.archived)
                            Padding(
                              padding: const EdgeInsets.all(16),
                              child: FilledButton.tonalIcon(
                                onPressed: () {
                                  archiveNote(context, store, cart);
                                  leave();
                                },
                                icon: const Icon(Icons.archive_rounded),
                                label: const Text('Finish and archive'),
                              ),
                            ),
                        ],
                      ),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                child: AddItemBar(
                  onAdd: (item) {
                    cart.items.add(item);
                    store.changed(cart);
                  },
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({
    required this.store,
    required this.cart,
    required this.item,
    required this.onEdit,
  });

  final AppStore store;
  final Cart cart;
  final Item item;
  final VoidCallback onEdit;

  Widget _mark(
    BuildContext context,
    ItemStatus status,
    IconData icon,
    String tooltip,
  ) {
    final on = item.status == status;
    final color = statusColor(context, status);
    return IconButton(
      icon: Icon(icon),
      tooltip: tooltip,
      isSelected: on,
      onPressed: () => store.toggleStatus(cart, item, status),
      style: IconButton.styleFrom(
        foregroundColor: on ? Theme.of(context).colorScheme.surface : color,
        backgroundColor: on ? color : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final found = item.status == ItemStatus.found;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(left: 4, right: 8),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: onEdit,
              customBorder: squircle(14),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 14,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      style: text.bodyLarge?.copyWith(
                        color: item.status == ItemStatus.open
                            ? null
                            : statusColor(context, item.status),
                        decoration: found ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    if (item.status == ItemStatus.missing && item.handled)
                      Text('Cleared from Not found', style: text.bodySmall),
                  ],
                ),
              ),
            ),
          ),
          QuantityStepper(
            value: item.quantity,
            onChanged: (q) {
              item.quantity = q;
              store.changed(cart);
            },
          ),
          _mark(context, ItemStatus.found, Icons.check_rounded, 'Found'),
          _mark(context, ItemStatus.missing, Icons.close_rounded, 'Not found'),
        ],
      ),
    );
  }
}
