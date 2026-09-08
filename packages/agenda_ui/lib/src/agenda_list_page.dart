import 'package:flutter/material.dart';
import 'package:kairos_core/kairos_core.dart';
import 'package:kairos_widgets/kairos_widgets.dart';

import 'agenda_attachments.dart';
import 'agenda_groups.dart';
import 'agenda_item_sheet.dart';
import 'agenda_item_tile.dart';
import 'agenda_list_editor.dart';
import 'list_colors.dart';

/// The lists every Agenda has, alongside the user's named lists.
enum SmartList {
  /// Every unfinished item.
  all('All'),

  /// Every finished item, most recent first.
  completed('Completed'),

  /// Unfinished items with a date, by when they're due.
  scheduled('Scheduled');

  const SmartList(this.title);

  final String title;
}

/// One list of agenda items across all days: a [SmartList], or the user's
/// named [list] (which can also be edited, deleted, and added to).
class AgendaListPage extends StatefulWidget {
  const AgendaListPage({
    super.key,
    required this.service,
    required this.attachments,
    required this.today,
    this.smart,
    this.list,
  }) : assert((smart == null) != (list == null));

  final AgendaService service;
  final AgendaAttachments attachments;
  final DateTime today;
  final SmartList? smart;
  final AgendaList? list;

  static const addTooltip = 'Add to list';
  static const menuTooltip = 'List options';
  static const emptyText = 'Nothing here.';

  @override
  State<AgendaListPage> createState() => _AgendaListPageState();
}

class _AgendaListPageState extends State<AgendaListPage> {
  late final _items = widget.service.watchAll();
  late final _lists = widget.service.watchLists();

  void _open(AgendaItem item) => showAgendaItemSheet(
    context: context,
    service: widget.service,
    attachments: widget.attachments,
    item: item,
    today: widget.today,
  );

  /// The groups to show, from every item in date order.
  List<AgendaGroup> _groups(List<AgendaItem> items, AgendaList? list) {
    final today = widget.today;
    final remaining = [
      for (final item in items)
        if (!item.completed) item,
    ];
    return switch (widget.smart) {
      SmartList.all => [
        for (final group in groupByDueDate(remaining, today))
          if (group.items.isNotEmpty) group,
      ],
      SmartList.scheduled => groupByDueDate([
        for (final item in remaining)
          if (item.date != null) item,
      ], today),
      SmartList.completed => groupByDayDescending([
        for (final item in items)
          if (item.completed) item,
      ], today),
      null => [
        AgendaGroup('', [
          for (final item in remaining)
            if (item.listId == list?.id) item,
        ]),
        AgendaGroup(SmartList.completed.title, [
          for (final item in items)
            if (item.completed && item.listId == list?.id) item,
        ]),
      ],
    };
  }

  Future<void> _edit(AgendaList list) async {
    final edited = await showAgendaListEditor(context, list: list);
    if (edited != null) await widget.service.saveList(edited);
  }

  Future<void> _delete(AgendaList list) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete "${list.name}"?'),
        content: const Text('Its items stay in your Agenda, in no list.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await widget.service.deleteList(list);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    // A named list follows its renames.
    return StreamBuilder<List<AgendaList>>(
      stream: _lists,
      builder: (context, listsSnapshot) {
        var list = widget.list;
        if (list != null) {
          for (final candidate in listsSnapshot.data ?? const <AgendaList>[]) {
            if (candidate.id == list!.id) list = candidate;
          }
        }
        return _page(context, list);
      },
    );
  }

  Widget _page(BuildContext context, AgendaList? list) {
    final textTheme = Theme.of(context).textTheme;
    final title = list?.name ?? widget.smart!.title;
    final color = list != null
        ? agendaListColor(list.colorIndex)
        : switch (widget.smart!) {
            SmartList.scheduled => KairosColors.accent,
            SmartList.all => KairosColors.textPrimary,
            SmartList.completed => KairosColors.textSecondary,
          };
    return Scaffold(
      backgroundColor: KairosColors.background,
      appBar: AppBar(
        backgroundColor: KairosColors.background,
        // No tint when content scrolls under it.
        scrolledUnderElevation: 0,
        actions: [
          if (list != null)
            PopupMenuButton<VoidCallback>(
              tooltip: AgendaListPage.menuTooltip,
              onSelected: (action) => action(),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: () => _edit(list),
                  child: const Text('Edit list'),
                ),
                PopupMenuItem(
                  value: () => _delete(list),
                  child: const Text('Delete list'),
                ),
              ],
            ),
        ],
      ),
      floatingActionButton: list == null
          ? null
          : FloatingActionButton(
              tooltip: AgendaListPage.addTooltip,
              onPressed: () => _open(AgendaItem(title: '', listId: list.id)),
              child: const Icon(Icons.add),
            ),
      body: StreamBuilder<List<AgendaItem>>(
        stream: _items,
        builder: (context, snapshot) {
          final items = snapshot.data;
          if (items == null) return const SizedBox.shrink();
          final groups = [
            for (final group in _groups(items, list))
              // A named list's "Completed" shows only when there are some.
              if (list == null || group.title.isEmpty || group.items.isNotEmpty)
                group,
          ];
          final empty = groups.every((group) => group.items.isEmpty);
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 96),
            children: [
              Text(title, style: KairosText.heading(34).copyWith(color: color)),
              const SizedBox(height: 8),
              if (empty && widget.smart != SmartList.scheduled)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    AgendaListPage.emptyText,
                    style: textTheme.bodyMedium?.copyWith(
                      color: KairosColors.textMuted,
                    ),
                  ),
                ),
              for (final group in groups)
                if (!(empty && group.title.isEmpty))
                  _GroupView(
                    group: group,
                    // Named lists span days, so their rows say which.
                    datedFrom: list == null ? null : widget.today,
                    onOpen: _open,
                    onToggle: (item) =>
                        widget.service.setCompleted(item, !item.completed),
                  ),
            ],
          );
        },
      ),
    );
  }
}

class _GroupView extends StatelessWidget {
  const _GroupView({
    required this.group,
    required this.datedFrom,
    required this.onOpen,
    required this.onToggle,
  });

  final AgendaGroup group;
  final DateTime? datedFrom;
  final ValueChanged<AgendaItem> onOpen;
  final ValueChanged<AgendaItem> onToggle;

  @override
  Widget build(BuildContext context) {
    final empty = group.items.isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (group.title.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 16, 4, 10),
            child: Text(
              group.title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: empty
                    ? KairosColors.textMuted
                    : KairosColors.textPrimary,
              ),
            ),
          ),
        ],
        for (final item in group.items)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: AgendaItemTile(
              key: AgendaItemTile.keyFor(item.id!),
              item: item,
              datedFrom: datedFrom,
              onTap: () => onOpen(item),
              onToggleCompleted: () => onToggle(item),
            ),
          ),
      ],
    );
  }
}

/// The tiles that open the Agenda's lists: All, Completed, Scheduled, each
/// named list, and one to add a list; two to a row.
class AgendaListTiles extends StatefulWidget {
  const AgendaListTiles({
    super.key,
    required this.service,
    required this.attachments,
    required this.today,
  });

  final AgendaService service;
  final AgendaAttachments attachments;
  final DateTime today;

  static Key smartKeyFor(SmartList list) => ValueKey('agenda-tile-$list');
  static Key listKeyFor(int id) => ValueKey('agenda-tile-list-$id');
  static const addListKey = ValueKey('agenda-tile-add-list');

  @override
  State<AgendaListTiles> createState() => _AgendaListTilesState();
}

class _AgendaListTilesState extends State<AgendaListTiles> {
  late final _items = widget.service.watchAll();
  late final _lists = widget.service.watchLists();

  void _show({SmartList? smart, AgendaList? list}) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => AgendaListPage(
            service: widget.service,
            attachments: widget.attachments,
            today: widget.today,
            smart: smart,
            list: list,
          ),
        ),
      );

  Future<void> _addList() async {
    final list = await showAgendaListEditor(context);
    if (list != null) await widget.service.saveList(list);
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<AgendaItem>>(
      stream: _items,
      builder: (context, itemsSnapshot) => StreamBuilder<List<AgendaList>>(
        stream: _lists,
        builder: (context, listsSnapshot) {
          final items = itemsSnapshot.data ?? const <AgendaItem>[];
          final remaining = [
            for (final item in items)
              if (!item.completed) item,
          ];
          final tiles = <Widget>[
            _Tile(
              key: AgendaListTiles.smartKeyFor(SmartList.all),
              icon: Icons.inbox_outlined,
              color: KairosColors.textPrimary,
              title: SmartList.all.title,
              count: remaining.length,
              onTap: () => _show(smart: SmartList.all),
            ),
            _Tile(
              key: AgendaListTiles.smartKeyFor(SmartList.completed),
              icon: Icons.check,
              color: KairosColors.success,
              title: SmartList.completed.title,
              onTap: () => _show(smart: SmartList.completed),
            ),
            _Tile(
              key: AgendaListTiles.smartKeyFor(SmartList.scheduled),
              icon: Icons.calendar_month_outlined,
              color: KairosColors.accent,
              title: SmartList.scheduled.title,
              count: remaining.where((item) => item.date != null).length,
              onTap: () => _show(smart: SmartList.scheduled),
            ),
            for (final list in listsSnapshot.data ?? const <AgendaList>[])
              _Tile(
                key: AgendaListTiles.listKeyFor(list.id!),
                icon: Icons.list,
                color: agendaListColor(list.colorIndex),
                title: list.name,
                count: remaining.where((item) => item.listId == list.id).length,
                onTap: () => _show(list: list),
              ),
            _Tile(
              key: AgendaListTiles.addListKey,
              icon: Icons.add,
              color: KairosColors.surfaceRaised,
              iconColor: KairosColors.accent,
              title: 'Add list',
              onTap: _addList,
            ),
          ];
          return Column(
            children: [
              for (var i = 0; i < tiles.length; i += 2)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(
                    children: [
                      Expanded(child: tiles[i]),
                      const SizedBox(width: 12),
                      Expanded(
                        child: i + 1 < tiles.length
                            ? tiles[i + 1]
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// A soft white tile: an icon in a coloured circle, an optional big count,
/// and a title.
class _Tile extends StatelessWidget {
  const _Tile({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    required this.onTap,
    this.count,
    this.iconColor = KairosColors.onAccent,
  });

  final IconData icon;
  final Color color;
  final Color iconColor;
  final String title;
  final int? count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        boxShadow: KairosShadows.soft,
      ),
      child: Material(
        color: KairosColors.surface,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 20,
                      backgroundColor: color,
                      child: Icon(icon, size: 20, color: iconColor),
                    ),
                    const Spacer(),
                    if (count != null)
                      Text('$count', style: KairosText.heading(26)),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: KairosColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
