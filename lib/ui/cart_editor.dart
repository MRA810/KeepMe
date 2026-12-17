import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../store.dart';
import 'common.dart';

enum EditorMode { create, edit, restore }

/// Form for a new cart, for editing a cart's details, or for restoring an
/// archived cart with a new date. Pops with the saved cart.
class CartEditor extends StatefulWidget {
  const CartEditor.create({super.key, required this.store, this.draftItems})
    : mode = EditorMode.create,
      cart = null;

  const CartEditor.edit({
    super.key,
    required this.store,
    required Cart this.cart,
  }) : mode = EditorMode.edit,
       draftItems = null;

  const CartEditor.restore({
    super.key,
    required this.store,
    required Cart this.cart,
  }) : mode = EditorMode.restore,
       draftItems = null;

  final AppStore store;
  final EditorMode mode;
  final Cart? cart;
  final List<Item>? draftItems;

  Future<Cart?> open(BuildContext context) =>
      Navigator.push(context, MaterialPageRoute<Cart>(builder: (_) => this));

  @override
  State<CartEditor> createState() => _CartEditorState();
}

class _CartEditorState extends State<CartEditor> {
  late final _name = TextEditingController(text: widget.cart?.name);
  late final List<Item> _items = [...?widget.draftItems];
  late int _color = widget.cart?.color ?? 4;
  late DateTime _when = _initialWhen();
  final _addBar = GlobalKey<AddItemBarState>();
  bool _clearMarks = true;
  bool _dirty = false;
  String? _nameError;
  String? _whenError;

  DateTime _initialWhen() {
    final cart = widget.cart;
    if (cart != null && widget.mode == EditorMode.edit) return cart.when;
    final now = DateTime.now();
    final time = cart?.when ?? DateTime(0, 1, 1, 10);
    return DateTime(now.year, now.month, now.day + 1, time.hour, time.minute);
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _edit(VoidCallback change) => setState(() {
    change();
    _dirty = true;
  });

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final d = await showDatePicker(
      context: context,
      initialDate: _when,
      firstDate: _when.isBefore(today) ? _when : today,
      lastDate: DateTime(now.year + 5, 12, 31),
    );
    if (d == null || !mounted) return;
    _setWhen(DateTime(d.year, d.month, d.day, _when.hour, _when.minute));
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_when),
    );
    if (t == null || !mounted) return;
    _setWhen(DateTime(_when.year, _when.month, _when.day, t.hour, t.minute));
  }

  void _setWhen(DateTime when) => _edit(() {
    _when = when;
    _whenError = null;
  });

  void _save() {
    _addBar.currentState?.flush();
    final name = _name.text.trim();
    // An old cart may keep its past date, but a new date must be ahead.
    final keepsDate =
        widget.mode == EditorMode.edit && _when == widget.cart!.when;
    setState(() {
      _nameError = name.isEmpty ? 'Enter a name' : null;
      _whenError = keepsDate || _when.isAfter(DateTime.now())
          ? null
          : 'Choose a time in the future';
    });
    if (_nameError != null || _whenError != null) return;

    final Cart cart;
    if (widget.mode == EditorMode.create) {
      cart = Cart(name: name, when: _when, color: _color, items: _items);
      widget.store.add(cart);
    } else {
      cart = widget.cart!
        ..name = name
        ..when = _when
        ..color = _color;
      if (widget.mode == EditorMode.restore) {
        cart.archived = false;
        if (_clearMarks) {
          for (final i in cart.items) {
            i
              ..status = ItemStatus.open
              ..handled = false;
          }
        }
      }
      widget.store.changed(cart);
    }
    Navigator.pop(context, cart);
  }

  Future<void> _confirmLeave() async {
    final leave = await confirm(
      context,
      title: 'Discard changes?',
      message: 'What you entered here will be lost.',
      action: 'Discard',
    );
    if (leave && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final l = MaterialLocalizations.of(context);
    return PopScope<Cart>(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(switch (widget.mode) {
            EditorMode.create => 'New checklist',
            EditorMode.edit => 'Edit cart',
            EditorMode.restore => 'Restore cart',
          }),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton(
                onPressed: _save,
                child: Text(
                  widget.mode == EditorMode.restore ? 'Restore' : 'Save',
                ),
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              TextField(
                controller: _name,
                autofocus: widget.mode == EditorMode.create,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: 'Cart name',
                  errorText: _nameError,
                ),
                onChanged: (_) => _edit(() => _nameError = null),
              ),
              const SizedBox(height: 20),
              Text('Shopping day and time', style: text.titleSmall),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickDate,
                      icon: const Icon(Icons.event_rounded),
                      label: Text(l.formatMediumDate(_when)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickTime,
                      icon: const Icon(Icons.schedule_rounded),
                      label: Text(
                        TimeOfDay.fromDateTime(_when).format(context),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                _whenError ??
                    'Reminders at 10 PM the night before, then 2 hours and '
                        '1 hour before.',
                style: text.bodySmall?.copyWith(
                  color: _whenError == null
                      ? null
                      : Theme.of(context).colorScheme.error,
                ),
              ),
              const SizedBox(height: 20),
              Text('Color', style: text.titleSmall),
              const SizedBox(height: 8),
              ColorPicker(
                value: _color,
                onChanged: (c) => _edit(() => _color = c),
              ),
              const SizedBox(height: 20),
              if (widget.mode == EditorMode.restore)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Clear all marks'),
                  subtitle: const Text('Start shopping this list from scratch'),
                  value: _clearMarks,
                  onChanged: (v) => _edit(() => _clearMarks = v),
                ),
              if (widget.mode == EditorMode.create) ...[
                Text('Items', style: text.titleSmall),
                for (final item in _items)
                  Row(
                    key: ObjectKey(item),
                    children: [
                      Expanded(child: Text(item.name)),
                      QuantityStepper(
                        value: item.quantity,
                        onChanged: (q) => _edit(() => item.quantity = q),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        tooltip: 'Remove',
                        onPressed: () => _edit(() => _items.remove(item)),
                      ),
                    ],
                  ),
                AddItemBar(
                  key: _addBar,
                  onAdd: (item) => _edit(() => _items.add(item)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
