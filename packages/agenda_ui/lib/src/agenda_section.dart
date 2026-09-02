import 'package:flutter/material.dart';
import 'package:kairos_core/kairos_core.dart';
import 'package:kairos_widgets/kairos_widgets.dart';

import 'agenda_attachments.dart';
import 'agenda_item_sheet.dart';
import 'agenda_item_tile.dart';
import 'agenda_labels.dart';
import 'agenda_page.dart';

/// The Agenda part of a day: the items due on [day], with add and expand
/// actions in its header.
///
/// Items come from [service] and update as they change: those with no set
/// time on the left, timed ones on the right. Tapping one opens it for
/// editing; its circle marks it done. Expand opens the full-screen
/// [AgendaPage]. The card shows every item, growing with them.
class AgendaSection extends StatefulWidget {
  const AgendaSection({
    super.key,
    required this.service,
    required this.attachments,
    required this.day,
    required this.today,
  });

  final AgendaService service;
  final AgendaAttachments attachments;

  /// The day shown, at local midnight.
  final DateTime day;
  final DateTime today;

  static const addTooltip = 'Add to agenda';
  static const expandTooltip = 'Expand agenda';
  static const emptyText = 'Nothing planned for this day.';

  /// Identifies the scrollable item columns.
  static const listKey = ValueKey('agenda-columns');

  @override
  State<AgendaSection> createState() => _AgendaSectionState();
}

class _AgendaSectionState extends State<AgendaSection> {
  late Stream<List<AgendaItem>> _items = widget.service.watchDay(widget.day);

  @override
  void didUpdateWidget(AgendaSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.day != widget.day || oldWidget.service != widget.service) {
      _items = widget.service.watchDay(widget.day);
    }
  }

  void _toggle(AgendaItem item) =>
      widget.service.setCompleted(item, !item.completed);

  void _open(AgendaItem item) => showAgendaItemSheet(
    context: context,
    service: widget.service,
    attachments: widget.attachments,
    item: item,
    today: widget.today,
  );

  /// Opens the Agenda page, growing out of this card.
  void _expand() => Navigator.of(context).push(
    ExpandPageRoute<void>(
      from: globalRectOf(context),
      builder: (_) => AgendaPage(
        service: widget.service,
        attachments: widget.attachments,
        day: widget.day,
        today: widget.today,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<AgendaItem>>(
      stream: _items,
      builder: (context, snapshot) => SectionCard(
        icon: Icons.event_note_outlined,
        title: 'Agenda',
        actions: [
          AccentIconButton(
            tooltip: AgendaSection.addTooltip,
            icon: const Icon(Icons.add),
            onPressed: () => _open(AgendaItem(title: '', date: widget.day)),
          ),
          AccentIconButton(
            tooltip: AgendaSection.expandTooltip,
            icon: const FullscreenToggleIcon(expanded: false),
            onPressed: _expand,
          ),
        ],
        // Grows and shrinks smoothly as items come and go.
        child: AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: _content(context, snapshot),
        ),
      ),
    );
  }

  Widget _content(
    BuildContext context,
    AsyncSnapshot<List<AgendaItem>> snapshot,
  ) {
    final empty = Text(
      AgendaSection.emptyText,
      style: Theme.of(context).textTheme.bodyMedium
          ?.copyWith(color: KairosColors.textMuted),
    );
    final items = snapshot.data;
    if (items == null) {
      // Until the first items arrive, keep the empty state's space but don't
      // show it: no misleading "Nothing planned", and no jump when it loads.
      return Visibility.maintain(visible: false, child: empty);
    }
    if (items.isEmpty) return empty;

    final (:anytime, :scheduled) = splitByTime(items);
    final columns = IntrinsicHeight(
      key: AgendaSection.listKey,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _ItemColumn(
              items: anytime,
              onOpen: _open,
              onToggle: _toggle,
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8),
            child: VerticalDivider(width: 1, color: Colors.transparent),
          ),
          Expanded(
            child: _ItemColumn(
              items: scheduled,
              onOpen: _open,
              onToggle: _toggle,
            ),
          ),
        ],
      ),
    );
    return columns;
  }
}

/// One column of Agenda items.
class _ItemColumn extends StatelessWidget {
  const _ItemColumn({
    required this.items,
    required this.onOpen,
    required this.onToggle,
  });

  final List<AgendaItem> items;
  final ValueChanged<AgendaItem> onOpen;
  final ValueChanged<AgendaItem> onToggle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, item) in items.indexed) ...[
          if (index > 0) const SizedBox(height: 8),
          AgendaItemTile(
            key: AgendaItemTile.keyFor(item.id!),
            item: item,
            onTap: () => onOpen(item),
            onToggleCompleted: () => onToggle(item),
          ),
        ],
      ],
    );
  }
}
