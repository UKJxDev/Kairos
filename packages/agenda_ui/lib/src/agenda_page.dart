import 'package:flutter/material.dart';
import 'package:kairos_core/kairos_core.dart';
import 'package:kairos_widgets/kairos_widgets.dart';

import 'agenda_attachments.dart';
import 'agenda_item_sheet.dart';
import 'agenda_item_tile.dart';
import 'agenda_labels.dart';
import 'agenda_list_page.dart';

/// The Agenda's full-screen page for [day]: items with no set time under
/// [anytimeTitle] (which can be dragged into any order), timed ones under
/// [timelineTitle], then tiles for the Agenda's lists, and a button at the
/// bottom right to add more.
class AgendaPage extends StatefulWidget {
  const AgendaPage({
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

  static const anytimeTitle = 'Anytime';
  static const timelineTitle = 'Timeline';
  static const anytimeEmptyText = 'Nothing without a set time.';
  static const timelineEmptyText = 'Nothing at a set time.';
  static const addTooltip = 'Add to agenda';

  @override
  State<AgendaPage> createState() => _AgendaPageState();
}

class _AgendaPageState extends State<AgendaPage> {
  late final _items = widget.service.watchDay(widget.day);

  /// The Anytime order just dragged into, shown until the saved order
  /// arrives (in place of [_draggedFrom], the items it was made from), so
  /// the dropped item doesn't jump back for a frame.
  List<AgendaItem>? _dragged;
  List<AgendaItem>? _draggedFrom;

  void _open(AgendaItem item) => showAgendaItemSheet(
    context: context,
    service: widget.service,
    attachments: widget.attachments,
    item: item,
    today: widget.today,
  );

  void _toggle(AgendaItem item) =>
      widget.service.setCompleted(item, !item.completed);

  void _reorder(
    List<AgendaItem> items,
    List<AgendaItem> unfinished,
    int from,
    int to,
  ) {
    final order = [...unfinished];
    final moved = order.removeAt(from);
    order.insert(to, moved);
    setState(() {
      _dragged = order;
      _draggedFrom = items;
    });
    widget.service.reorder(order);
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: KairosColors.background,
      appBar: AppBar(
        backgroundColor: KairosColors.background,
        // No tint when content scrolls under it.
        scrolledUnderElevation: 0,
        automaticallyImplyLeading: false,
        // Taller than usual, so the title sits lower, clear of the status
        // bar.
        toolbarHeight: 132,
        titleSpacing: 20,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Agenda', style: KairosText.heading(28)),
            const SizedBox(height: 6),
            // The day, as a soft tinted pill.
            DecoratedBox(
              decoration: const ShapeDecoration(
                color: KairosColors.surfaceRaised,
                shape: StadiumBorder(),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                child: Text(
                  relativeDayLabel(widget.day, widget.today),
                  style: textTheme.labelLarge?.copyWith(
                    color: KairosColors.accent,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: AgendaPage.addTooltip,
        onPressed: () => _open(AgendaItem(title: '', date: widget.day)),
        child: const Icon(Icons.add),
      ),
      body: StreamBuilder<List<AgendaItem>>(
        stream: _items,
        builder: (context, snapshot) {
          final items = snapshot.data;
          if (items == null) return const SizedBox.shrink();
          final (:anytime, :scheduled) = splitByTime(items);
          final unfinished = identical(items, _draggedFrom)
              ? _dragged!
              : [
                  for (final item in anytime)
                    if (!item.completed) item,
                ];
          final finished = [
            for (final item in anytime)
              if (item.completed) item,
          ];
          return ListView(
            // Room at the end so the add button never covers the tiles.
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
            // The sections arrive one after another as the page opens.
            children: [
              RouteStagger(
                index: 0,
                child: SectionCard(
                  icon: Icons.checklist,
                  title: AgendaPage.anytimeTitle,
                  child: anytime.isEmpty
                      ? _emptyText(context, AgendaPage.anytimeEmptyText)
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Long-press an item to drag it.
                            ReorderableListView(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              buildDefaultDragHandles: false,
                              proxyDecorator: (child, _, _) => Material(
                                color: Colors.transparent,
                                borderRadius: BorderRadius.circular(18),
                                elevation: 6,
                                shadowColor: const Color(0x552F3A8F),
                                child: child,
                              ),
                              onReorderItem: (from, to) =>
                                  _reorder(items, unfinished, from, to),
                              children: [
                                for (final (index, item) in unfinished.indexed)
                                  ReorderableDelayedDragStartListener(
                                    key: AgendaItemTile.keyFor(item.id!),
                                    index: index,
                                    child: _spaced(_tile(item)),
                                  ),
                              ],
                            ),
                            for (final item in finished)
                              _spaced(
                                _tile(
                                  item,
                                  key: AgendaItemTile.keyFor(item.id!),
                                ),
                              ),
                          ],
                        ),
                ),
              ),
              const SizedBox(height: 16),
              RouteStagger(
                index: 1,
                child: SectionCard(
                  icon: Icons.schedule,
                  title: AgendaPage.timelineTitle,
                  child: scheduled.isEmpty
                      ? _emptyText(context, AgendaPage.timelineEmptyText)
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final item in scheduled)
                              _spaced(
                                _tile(
                                  item,
                                  key: AgendaItemTile.keyFor(item.id!),
                                ),
                              ),
                          ],
                        ),
                ),
              ),
              const SizedBox(height: 24),
              RouteStagger(
                index: 2,
                child: AgendaListTiles(
                  service: widget.service,
                  attachments: widget.attachments,
                  today: widget.today,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _tile(AgendaItem item, {Key? key}) => AgendaItemTile(
    key: key,
    item: item,
    onTap: () => _open(item),
    onToggleCompleted: () => _toggle(item),
  );

  /// [tile] with the gap below it that separates the tinted rows.
  Widget _spaced(Widget tile) =>
      Padding(padding: const EdgeInsets.only(bottom: 8), child: tile);

  Widget _emptyText(BuildContext context, String text) => Text(
    text,
    style: Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: KairosColors.textMuted),
  );
}
