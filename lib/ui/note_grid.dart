import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../store.dart';
import '../styled_text.dart';
import 'common.dart';
import 'drawing_paint.dart';
import 'note_actions.dart';
import 'selection.dart';
import 'theme.dart';

/// Cards side by side: two on a phone, more on wider screens. Pinned notes
/// get their own section at the top.
class NoteGrid extends StatelessWidget {
  const NoteGrid({
    super.key,
    required this.store,
    required this.notes,
    required this.selection,
    this.bottomPadding = 12,
  });

  final AppStore store;
  final List<Note> notes;
  final NoteSelection selection;
  final double bottomPadding;

  Widget _header(BuildContext context, IconData icon, String label) {
    final scheme = Theme.of(context).colorScheme;
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
      sliver: SliverToBoxAdapter(
        child: Row(
          children: [
            Icon(icon, size: 18, color: scheme.primary),
            const SizedBox(width: 6),
            Semantics(
              header: true,
              child: Text(
                label,
                style: Theme.of(context).textTheme.titleSmall
                    ?.copyWith(color: scheme.primary),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final delegate = SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: math.max(2, box.maxWidth ~/ 220),
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        // Grows with the phone's text size.
        mainAxisExtent: MediaQuery.textScalerOf(context).scale(210),
      );
      Widget grid(List<Note> notes) => SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        sliver: SliverGrid.builder(
          gridDelegate: delegate,
          itemCount: notes.length,
          itemBuilder: (_, i) => NoteCard(
            key: ValueKey(notes[i].id),
            store: store,
            note: notes[i],
            selection: selection,
          ),
        ),
      );
      final pinned = notes.where((n) => n.pinned).toList();
      final others = notes.where((n) => !n.pinned).toList();
      return CustomScrollView(
        slivers: [
          if (pinned.isEmpty)
            const SliverToBoxAdapter(child: SizedBox(height: 8))
          else ...[
            _header(context, Icons.push_pin_rounded, 'Pinned'),
            grid(pinned),
            if (others.isNotEmpty)
              _header(context, Icons.grid_view_rounded, 'Others'),
          ],
          grid(others),
          SliverToBoxAdapter(child: SizedBox(height: bottomPadding)),
        ],
      );
    },
  );
}

class NoteCard extends StatelessWidget {
  const NoteCard({
    super.key,
    required this.store,
    required this.note,
    required this.selection,
  });

  final AppStore store;
  final Note note;
  final NoteSelection selection;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final note = this.note;
    final selecting = selection.isActive;
    final selected = selection.value.contains(note.id);
    final card = Card(
      color: cartColor(context, note.color),
      elevation: 0,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: squircle(
        26,
        side: selected
            ? BorderSide(color: scheme.primary, width: 3)
            : BorderSide.none,
      ),
      child: InkWell(
        onTap: () =>
            selecting ? selection.toggle(note) : openNote(context, store, note),
        onLongPress: () => selection.toggle(note),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    note.title,
                    style: text.titleMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (selecting)
                  SizedBox.square(
                    dimension: 48,
                    child: Icon(
                      selected
                          ? Icons.check_box_rounded
                          : Icons.check_box_outline_blank_rounded,
                      color: selected ? scheme.primary : null,
                    ),
                  )
                else
                  NoteMenu(
                    store: store,
                    note: note,
                    onSelect: () => selection.toggle(note),
                  ),
              ],
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                child: switch (note) {
                  Cart() => _CartPreview(cart: note),
                  TextNote() => _TextPreview(note: note),
                  Drawing() => DrawingPreview(
                    drawing: note,
                    images: store.images,
                  ),
                },
              ),
            ),
          ],
        ),
      ),
    );
    return Semantics(selected: selecting ? selected : null, child: card);
  }
}

class _TextPreview extends StatelessWidget {
  const _TextPreview({required this.note});

  final TextNote note;

  static final _firstLine = RegExp(r'\s*[^\n]*\n?');

  @override
  Widget build(BuildContext context) {
    // Long notes are cut early; a card never shows more than this.
    final end = math.min(note.text.length, 400);
    // Without a name, the card's title already is the first written line.
    final start = note.name.isEmpty
        ? _firstLine.matchAsPrefix(note.text.substring(0, end))?.end ?? 0
        : 0;
    return SizedBox.expand(
      child: Text.rich(
        styledSpan(
          note.text.substring(start, end),
          note.styles.sublist(start, end),
          Theme.of(context).textTheme.bodyMedium,
          Theme.of(context).brightness,
        ),
        maxLines: 7,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

class _CartPreview extends StatelessWidget {
  const _CartPreview({required this.cart});

  final Cart cart;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final found = cart.count(ItemStatus.found);
    final late = !cart.archived && cart.when.isBefore(DateTime.now());
    final l = MaterialLocalizations.of(context);
    final time = TimeOfDay.fromDateTime(cart.when).format(context);
    final shown = cart.items.length > 4 ? 3 : 4;
    final more = cart.items.length - shown;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          cart.archived
              ? l.formatShortDate(cart.when)
              : l.formatMediumDate(cart.when),
          style: text.bodySmall,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        Text(
          late ? '$time (passed)' : time,
          style: text.bodySmall,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 6),
        Expanded(
          child: ClipRect(
            child: ListView(
              // Only clips what does not fit; the card itself is tapped.
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              children: [
                for (final i in cart.items.take(shown))
                  Row(
                    children: [
                      Icon(
                        switch (i.status) {
                          ItemStatus.open =>
                            Icons.check_box_outline_blank_rounded,
                          ItemStatus.found => Icons.check_rounded,
                          ItemStatus.missing => Icons.close_rounded,
                        },
                        size: 16,
                        color: statusColor(context, i.status),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          i.quantity == 1
                              ? i.name
                              : '${i.name} × ${formatQuantity(i.quantity)}',
                          style: text.bodyMedium,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                if (more > 0) Text('+ $more more', style: text.bodySmall),
              ],
            ),
          ),
        ),
        Text(
          cart.items.isEmpty
              ? 'No items'
              : '$found of ${cart.items.length} found',
          style: text.labelMedium,
        ),
      ],
    );
  }
}
