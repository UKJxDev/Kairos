import 'package:flutter/material.dart';
import 'package:kairos_core/kairos_core.dart';
import 'package:kairos_widgets/kairos_widgets.dart';

import 'agenda_labels.dart';

/// One Agenda item: a completion circle level with the title, then a caption
/// (its time, or "No time" / "No date") with small icons for repeat, alarm,
/// place, and photo, and the first line of its notes.
class AgendaItemTile extends StatelessWidget {
  const AgendaItemTile({
    super.key,
    required this.item,
    required this.onToggleCompleted,
    required this.onTap,
    this.datedFrom,
  });

  final AgendaItem item;

  /// When given, the caption also says which day the item is due, relative
  /// to this "today" (for lists that span days).
  final DateTime? datedFrom;
  final VoidCallback onToggleCompleted;
  final VoidCallback onTap;

  /// Key of the row for the item with [id].
  static Key keyFor(int id) => ValueKey('agenda-item-$id');

  /// Key of the completion circle for the item with [id].
  static Key circleKeyFor(int id) => ValueKey('agenda-item-circle-$id');

  /// Tooltip of the completion circle.
  static String completionTooltip(AgendaItem item) =>
      item.completed ? 'Mark not done' : 'Mark done';

  /// Height of the title's first line; the circle is centered on it.
  static const _lineHeight = 24.0;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final caption = textTheme.bodySmall?.copyWith(
      color: KairosColors.textMuted,
    );
    final minute = item.minuteOfDay;
    final date = item.date;
    final today = datedFrom;
    final time = minute == null ? null : formatMinuteOfDay(context, minute);
    final details = <Widget>[
      Text(
        date == null
            ? 'No date'
            : today != null
            ? [relativeDayLabel(date, today), ?time].join(' · ')
            : time ?? 'No time',
        style: caption,
      ),
      if (item.repeat != RepeatRule.never) const _DetailIcon(Icons.repeat),
      if (item.hasActiveAlarm) const _DetailIcon(Icons.alarm),
      if (item.location != null) const _DetailIcon(Icons.near_me_outlined),
      if (item.photoPath != null) const _DetailIcon(Icons.photo_outlined),
    ];

    // A soft tinted row, so each item reads as its own little card.
    return Material(
      color: item.completed
          ? KairosColors.background
          : KairosColors.surfaceRaised.withValues(alpha: 0.6),
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 10, 12, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: _lineHeight,
                child: Tooltip(
                  message: completionTooltip(item),
                  child: InkResponse(
                    key: AgendaItemTile.circleKeyFor(item.id!),
                    onTap: onToggleCompleted,
                    radius: 20,
                    child: SizedBox(
                      width: 28,
                      child: Icon(
                        item.completed
                            ? Icons.check_circle
                            : Icons.radio_button_unchecked,
                        size: 22,
                        color: item.completed
                            ? KairosColors.accent
                            : KairosColors.textMuted,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: textTheme.bodyLarge?.copyWith(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        height: _lineHeight / 16,
                        color: item.completed
                            ? KairosColors.textMuted
                            : KairosColors.textPrimary,
                        decoration: item.completed
                            ? TextDecoration.lineThrough
                            : null,
                        decorationColor: KairosColors.textMuted,
                      ),
                    ),
                    Wrap(
                      spacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: details,
                    ),
                    if (item.notes.isNotEmpty)
                      Text(
                        item.notes,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: caption,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DetailIcon extends StatelessWidget {
  const _DetailIcon(this.icon);

  final IconData icon;

  @override
  Widget build(BuildContext context) =>
      Icon(icon, size: 13, color: KairosColors.textMuted);
}
