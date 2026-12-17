import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../styled_text.dart';
import 'theme.dart';

/// Light and dark background for each cart colour.
const _palette = [
  ('Grey', Color(0xFFECEFF1), Color(0xFF37414A)),
  ('Red', Color(0xFFFAD4CF), Color(0xFF6B2B26)),
  ('Orange', Color(0xFFFFE0B8), Color(0xFF693C12)),
  ('Yellow', Color(0xFFFFF3B0), Color(0xFF5C4D0A)),
  ('Green', Color(0xFFD3EDC8), Color(0xFF2B4F2C)),
  ('Teal', Color(0xFFC4ECE6), Color(0xFF0F5048)),
  ('Blue', Color(0xFFCFE4FA), Color(0xFF254A6E)),
  ('Purple', Color(0xFFE5D8F7), Color(0xFF4A3670)),
];

Color cartColor(BuildContext context, int index) {
  final (_, light, dark) = _palette[index.clamp(0, _palette.length - 1)];
  return Theme.of(context).brightness == Brightness.dark ? dark : light;
}

/// The green and red used for found and not found marks.
Color statusColor(BuildContext context, ItemStatus status) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return switch (status) {
    ItemStatus.found =>
      dark ? const Color(0xFF81D68A) : const Color(0xFF1B7A2B),
    ItemStatus.missing =>
      dark ? const Color(0xFFFF9E94) : const Color(0xFFC0261B),
    ItemStatus.open => Theme.of(context).colorScheme.onSurfaceVariant,
  };
}

String formatWhen(BuildContext context, DateTime when, {bool year = false}) {
  final l = MaterialLocalizations.of(context);
  final date = year ? l.formatFullDate(when) : l.formatMediumDate(when);
  return '$date, ${TimeOfDay.fromDateTime(when).format(context)}';
}

void showMessage(BuildContext context, String text, {VoidCallback? onUndo}) {
  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text(text),
        behavior: SnackBarBehavior.floating,
        persist: false,
        action: onUndo == null
            ? null
            : SnackBarAction(label: 'Undo', onPressed: onUndo),
      ),
    );
}

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
  String cancel = 'Cancel',
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

class ColorPicker extends StatelessWidget {
  const ColorPicker({super.key, required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (i, (name, _, _)) in _palette.indexed)
          Semantics(
            label: name,
            button: true,
            selected: i == value,
            child: InkWell(
              customBorder: squircle(17),
              onTap: () => onChanged(i),
              child: Container(
                width: 48,
                height: 48,
                decoration: ShapeDecoration(
                  color: cartColor(context, i),
                  shape: squircle(
                    17,
                    side: BorderSide(
                      color: i == value
                          ? scheme.primary
                          : scheme.outlineVariant,
                      width: i == value ? 3 : 1,
                    ),
                  ),
                ),
                child: i == value ? const Icon(Icons.check_rounded) : null,
              ),
            ),
          ),
      ],
    );
  }
}

/// A row of text or brush colours that scrolls sideways.
class InkPicker extends StatelessWidget {
  const InkPicker({super.key, required this.value, required this.onChanged});

  /// Null when nothing should be marked.
  final int? value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final scheme = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final (i, (name, _, _)) in inks.indexed)
            IconButton(
              tooltip: name,
              isSelected: i == value,
              onPressed: () => onChanged(i),
              icon: Container(
                width: 28,
                height: 28,
                decoration: ShapeDecoration(
                  color: inkColor(brightness, i),
                  shape: squircle(
                    10,
                    side: BorderSide(color: scheme.surface, width: 2),
                  ),
                  shadows: [
                    if (i == value)
                      BoxShadow(color: scheme.primary, spreadRadius: 3),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Minus and plus buttons around a number that can also be typed.
class QuantityStepper extends StatefulWidget {
  const QuantityStepper({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final double value;
  final ValueChanged<double> onChanged;

  @override
  State<QuantityStepper> createState() => _QuantityStepperState();
}

class _QuantityStepperState extends State<QuantityStepper> {
  late final _text = TextEditingController(text: formatQuantity(widget.value));
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (_focus.hasFocus) {
        _text.selection = TextSelection(
          baseOffset: 0,
          extentOffset: _text.text.length,
        );
      } else {
        // Drops anything that is not a valid quantity.
        _text.text = formatQuantity(widget.value);
      }
    });
  }

  @override
  void didUpdateWidget(QuantityStepper old) {
    super.didUpdateWidget(old);
    if (parseQuantity(_text.text) != widget.value && !_focus.hasFocus) {
      _text.text = formatQuantity(widget.value);
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _step(int by) {
    // Rounded so that steps from 1.1 do not show floating point noise.
    final next = double.parse((widget.value + by).toStringAsFixed(3));
    _text.text = formatQuantity(next);
    widget.onChanged(next);
  }

  Widget _button(IconData icon, String tooltip, VoidCallback? onPressed) =>
      IconButton(
        icon: Icon(icon, size: 20),
        tooltip: tooltip,
        onPressed: onPressed,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 36, height: 44),
        style: IconButton.styleFrom(
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      );

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      _button(
        Icons.remove_rounded,
        'Less',
        widget.value > 1 ? () => _step(-1) : null,
      ),
      SizedBox(
        width: 40,
        child: TextField(
          controller: _text,
          focusNode: _focus,
          textAlign: TextAlign.center,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            isDense: true,
            filled: false,
            contentPadding: EdgeInsets.symmetric(vertical: 8),
            border: InputBorder.none,
          ),
          onChanged: (t) {
            final q = parseQuantity(t);
            if (q != null) widget.onChanged(q);
          },
        ),
      ),
      _button(Icons.add_rounded, 'More', () => _step(1)),
    ],
  );
}

/// One line for typing a new item. [AddItemBarState.flush] adds text that was
/// typed but not submitted.
class AddItemBar extends StatefulWidget {
  const AddItemBar({super.key, required this.onAdd});

  final void Function(Item item) onAdd;

  @override
  State<AddItemBar> createState() => AddItemBarState();
}

class AddItemBarState extends State<AddItemBar> {
  final _name = TextEditingController();
  final _focus = FocusNode();
  double _quantity = 1;

  @override
  void dispose() {
    _name.dispose();
    _focus.dispose();
    super.dispose();
  }

  void flush() {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    widget.onAdd(Item(name: name, quantity: _quantity));
    _name.clear();
    setState(() => _quantity = 1);
  }

  void _submit() {
    // Moving focus first lets the quantity field reset to 1.
    _focus.requestFocus();
    flush();
  }

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: TextField(
          controller: _name,
          focusNode: _focus,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Add an item'),
          // Keeps the keyboard open for the next item.
          onEditingComplete: _submit,
        ),
      ),
      QuantityStepper(
        value: _quantity,
        onChanged: (q) => setState(() => _quantity = q),
      ),
      IconButton.filled(
        icon: const Icon(Icons.add_rounded),
        tooltip: 'Add item',
        onPressed: _submit,
      ),
    ],
  );
}

enum ItemDialogResult { saved, delete }

/// Edits [item] in place. The caller saves the store or deletes the item.
Future<ItemDialogResult?> showItemDialog(
  BuildContext context,
  Item item, {
  String deleteLabel = 'Delete',
}) => showDialog<ItemDialogResult>(
  context: context,
  builder: (_) => _ItemDialog(item: item, deleteLabel: deleteLabel),
);

class _ItemDialog extends StatefulWidget {
  const _ItemDialog({required this.item, required this.deleteLabel});

  final Item item;
  final String deleteLabel;

  @override
  State<_ItemDialog> createState() => _ItemDialogState();
}

class _ItemDialogState extends State<_ItemDialog> {
  late final _name = TextEditingController(text: widget.item.name);
  late double _quantity = widget.item.quantity;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    widget.item
      ..name = name
      ..quantity = _quantity;
    Navigator.pop(context, ItemDialogResult.saved);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Edit item'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: _name,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Name'),
          onSubmitted: (_) => _save(),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            const Expanded(child: Text('Quantity')),
            QuantityStepper(
              value: _quantity,
              onChanged: (q) => setState(() => _quantity = q),
            ),
          ],
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, ItemDialogResult.delete),
        style: TextButton.styleFrom(
          foregroundColor: Theme.of(context).colorScheme.error,
        ),
        child: Text(widget.deleteLabel),
      ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _save, child: const Text('Save')),
    ],
  );
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: color),
            const SizedBox(height: 16),
            Text(
              text,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge
                  ?.copyWith(color: color),
            ),
          ],
        ),
      ),
    );
  }
}
