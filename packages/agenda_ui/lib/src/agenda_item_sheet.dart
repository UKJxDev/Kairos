import 'dart:io';

import 'package:flutter/material.dart';
import 'package:kairos_core/kairos_core.dart';
import 'package:kairos_widgets/kairos_widgets.dart';

import 'agenda_attachments.dart';
import 'agenda_labels.dart';
import 'agenda_list_editor.dart';
import 'list_colors.dart';
import 'location_picker.dart';

/// Opens the bottom sheet that adds [item] (when its id is null) or edits
/// it, saving through [service].
Future<void> showAgendaItemSheet({
  required BuildContext context,
  required AgendaService service,
  required AgendaAttachments attachments,
  required AgendaItem item,
  required DateTime today,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  backgroundColor: KairosColors.surface,
  builder: (_) => AgendaItemSheet(
    service: service,
    attachments: attachments,
    item: item,
    today: today,
  ),
);

/// The add / edit form for one agenda item: title and notes, then a row of
/// chips for date, time, alarm, repeat, place, and photo.
class AgendaItemSheet extends StatefulWidget {
  const AgendaItemSheet({
    super.key,
    required this.service,
    required this.attachments,
    required this.item,
    required this.today,
  });

  final AgendaService service;
  final AgendaAttachments attachments;
  final AgendaItem item;
  final DateTime today;

  static const titleKey = ValueKey('agenda-sheet-title');
  static const notesKey = ValueKey('agenda-sheet-notes');
  static const saveKey = ValueKey('agenda-sheet-save');
  static const deleteKey = ValueKey('agenda-sheet-delete');

  static const dateTooltip = 'Date';
  static const timeTooltip = 'Time';
  static const clearTimeTooltip = 'Remove time';
  static const clearDateTooltip = 'Remove date';
  static const alarmTooltip = 'Alarm';
  static const repeatTooltip = 'Repeat';
  static const locationTooltip = 'Location';
  static const photoTooltip = 'Photo';
  static const listTooltip = 'List';
  static const clearListTooltip = 'Remove from list';
  static const newListText = 'New list…';
  static const clearPhotoTooltip = 'Remove photo';
  static const photoPreviewKey = ValueKey('agenda-sheet-photo');

  @override
  State<AgendaItemSheet> createState() => _AgendaItemSheetState();
}

class _AgendaItemSheetState extends State<AgendaItemSheet> {
  late final _title = TextEditingController(text: widget.item.title);
  late final _notes = TextEditingController(text: widget.item.notes);

  /// Null for an undated item. Time, alarm, and repeat need a date.
  late DateTime? _date = widget.item.date;
  late int? _minuteOfDay = widget.item.minuteOfDay;
  late RepeatRule _repeat = widget.item.repeat;
  late bool _alarm = widget.item.alarm;
  late String? _location = widget.item.location;
  late GeoPoint? _locationPoint = widget.item.locationPoint;
  late String? _photo = widget.item.photoPath;
  late int? _listId = widget.item.listId;
  late final _lists = widget.service.watchLists();

  /// Photos picked while this sheet was open. Any not kept by a save are
  /// removed when it closes.
  final _pickedPhotos = <String>{};
  String? _keptPhoto;

  bool get _isNew => widget.item.id == null;

  @override
  void dispose() {
    for (final path in _pickedPhotos) {
      if (path != _keptPhoto) widget.attachments.discardPhoto(path);
    }
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date ?? widget.today,
      currentDate: widget.today,
      firstDate: DateTime(1900),
      lastDate: DateTime(2200),
    );
    if (picked != null) setState(() => _date = DateUtils.dateOnly(picked));
  }

  /// Removes the date, and with it the time, alarm, and repeat that need it.
  void _clearDate() => setState(() {
    _date = null;
    _minuteOfDay = null;
    _alarm = false;
    _repeat = RepeatRule.never;
  });

  /// Picks a time; returns whether one was chosen.
  Future<bool> _pickTime() async {
    final current = _minuteOfDay ?? 9 * 60;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current ~/ 60, minute: current % 60),
    );
    if (picked == null) return false;
    setState(() => _minuteOfDay = picked.hour * 60 + picked.minute);
    return true;
  }

  void _clearTime() => setState(() {
    _minuteOfDay = null;
    _alarm = false; // An alarm needs a time.
  });

  Future<void> _toggleAlarm() async {
    if (_alarm) {
      setState(() => _alarm = false);
      return;
    }
    // An alarm rings at the item's time, so it needs one first.
    if (_minuteOfDay == null && !await _pickTime()) return;
    setState(() => _alarm = true);
  }

  Future<void> _chooseRepeat() async {
    final chosen = await showDialog<RepeatRule>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Repeat'),
        children: [
          for (final rule in RepeatRule.values)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, rule),
              child: Row(
                children: [
                  Expanded(child: Text(repeatLabel(rule))),
                  if (rule == _repeat)
                    const Icon(Icons.check, color: KairosColors.accent),
                ],
              ),
            ),
        ],
      ),
    );
    if (chosen != null) setState(() => _repeat = chosen);
  }

  Future<void> _chooseLocation() async {
    final choice = await showLocationPicker(
      context: context,
      attachments: widget.attachments,
      initial: _locationPoint,
      canRemove: _location != null,
    );
    if (choice == null) return;
    setState(() {
      _location = choice.name;
      _locationPoint = choice.point;
    });
  }

  /// Puts the item in one of [lists], a new list, or none.
  Future<void> _chooseList(List<AgendaList> lists) async {
    // A chosen list, or -1 to make a new one.
    final chosen = await showDialog<int?>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('List'),
        children: [
          for (final list in lists)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, list.id),
              child: Row(
                children: [
                  Icon(
                    Icons.circle,
                    size: 14,
                    color: agendaListColor(list.colorIndex),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text(list.name)),
                  if (list.id == _listId)
                    const Icon(Icons.check, color: KairosColors.accent),
                ],
              ),
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, -1),
            child: const Row(
              children: [
                Icon(Icons.add, size: 18),
                SizedBox(width: 8),
                Text(AgendaItemSheet.newListText),
              ],
            ),
          ),
        ],
      ),
    );
    if (chosen == null || !mounted) return;
    if (chosen != -1) {
      setState(() => _listId = chosen);
      return;
    }
    final list = await showAgendaListEditor(context);
    if (list == null) return;
    final saved = await widget.service.saveList(list);
    if (mounted) setState(() => _listId = saved.id);
  }

  /// Attaches a photo, or (when one is attached) replaces or removes it.
  Future<void> _choosePhoto() async {
    final replacing = _photo != null;
    final action = await showModalBottomSheet<_PhotoAction>(
      context: context,
      backgroundColor: KairosColors.surface,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: Text(replacing ? 'Take a new photo' : 'Take photo'),
              onTap: () => Navigator.pop(context, _PhotoAction.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(
                replacing
                    ? 'Choose another from gallery'
                    : 'Choose from gallery',
              ),
              onTap: () => Navigator.pop(context, _PhotoAction.gallery),
            ),
            if (replacing)
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: const Text('Remove photo'),
                onTap: () => Navigator.pop(context, _PhotoAction.remove),
              ),
          ],
        ),
      ),
    );
    if (action == null) return;
    if (action == _PhotoAction.remove) {
      setState(() => _photo = null);
      return;
    }
    final source = action == _PhotoAction.camera
        ? PhotoSource.camera
        : PhotoSource.gallery;
    final path = await widget.attachments.pickPhoto(source);
    if (path == null || !mounted) return;
    setState(() {
      _pickedPhotos.add(path);
      _photo = path;
    });
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) return;
    final minute = _minuteOfDay;
    final location = _location;
    final photo = _photo;
    final item = widget.item.copyWith(
      title: title,
      notes: _notes.text.trim(),
      date: _date,
      clearDate: _date == null,
      minuteOfDay: minute,
      clearTime: minute == null,
      repeat: _date == null ? RepeatRule.never : _repeat,
      alarm: _alarm && minute != null,
      location: location,
      locationPoint: _locationPoint,
      clearLocation: location == null,
      photoPath: photo,
      clearPhoto: photo == null,
      listId: _listId,
      clearList: _listId == null,
    );
    _keptPhoto = photo;
    await widget.service.save(item);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this item?'),
        content: Text(widget.item.title),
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
    await widget.service.delete(widget.item);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final date = _date;
    final minute = _minuteOfDay;
    final location = _location;
    final photo = _photo;

    return Padding(
      // Sits above the keyboard.
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.radio_button_unchecked,
                  color: KairosColors.textMuted,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    key: AgendaItemSheet.titleKey,
                    controller: _title,
                    autofocus: _isNew,
                    textCapitalization: TextCapitalization.sentences,
                    style: textTheme.titleMedium?.copyWith(
                      color: KairosColors.textPrimary,
                    ),
                    decoration: _plainField('Title'),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(left: 36, top: 8),
              child: TextField(
                key: AgendaItemSheet.notesKey,
                controller: _notes,
                minLines: 1,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                style: textTheme.bodyMedium?.copyWith(
                  color: KairosColors.textSecondary,
                ),
                decoration: _plainField('Notes'),
              ),
            ),
            if (location != null)
              Padding(
                padding: const EdgeInsets.only(left: 36, top: 12),
                child: Row(
                  children: [
                    const Icon(
                      Icons.near_me_outlined,
                      size: 16,
                      color: KairosColors.textSecondary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        location,
                        style: textTheme.bodyMedium?.copyWith(
                          color: KairosColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (photo != null)
              Padding(
                padding: const EdgeInsets.only(left: 36, top: 12),
                child: Align(
                  alignment: Alignment.centerLeft,
                  // Tap to replace or remove it.
                  child: GestureDetector(
                    key: AgendaItemSheet.photoPreviewKey,
                    onTap: _choosePhoto,
                    child: Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.file(
                            File(photo),
                            width: 96,
                            height: 96,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Container(
                              width: 96,
                              height: 96,
                              color: KairosColors.surfaceRaised,
                            ),
                          ),
                        ),
                        const Positioned(
                          right: 6,
                          bottom: 6,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: Colors.black54,
                              shape: BoxShape.circle,
                            ),
                            child: Padding(
                              padding: EdgeInsets.all(4),
                              child: Icon(
                                Icons.autorenew,
                                size: 16,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 16),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _Chip(
                    tooltip: AgendaItemSheet.dateTooltip,
                    icon: Icons.calendar_today_outlined,
                    label: date == null
                        ? null
                        : relativeDayLabel(date, widget.today),
                    active: date != null,
                    onTap: _pickDate,
                    onClear: date == null ? null : _clearDate,
                    clearTooltip: AgendaItemSheet.clearDateTooltip,
                  ),
                  // Time, alarm, and repeat only apply to a dated item.
                  if (date != null) ...[
                    _Chip(
                      tooltip: AgendaItemSheet.timeTooltip,
                      icon: Icons.schedule,
                      label: minute == null
                          ? null
                          : formatMinuteOfDay(context, minute),
                      active: minute != null,
                      onTap: _pickTime,
                      onClear: minute == null ? null : _clearTime,
                      clearTooltip: AgendaItemSheet.clearTimeTooltip,
                    ),
                    _Chip(
                      tooltip: AgendaItemSheet.alarmTooltip,
                      icon: Icons.alarm,
                      active: _alarm,
                      onTap: _toggleAlarm,
                    ),
                    _Chip(
                      tooltip: AgendaItemSheet.repeatTooltip,
                      icon: Icons.repeat,
                      label: _repeat == RepeatRule.never
                          ? null
                          : repeatLabel(_repeat),
                      active: _repeat != RepeatRule.never,
                      onTap: _chooseRepeat,
                    ),
                  ],
                  StreamBuilder<List<AgendaList>>(
                    stream: _lists,
                    builder: (context, snapshot) {
                      final lists = snapshot.data ?? const <AgendaList>[];
                      AgendaList? list;
                      for (final candidate in lists) {
                        if (candidate.id == _listId) list = candidate;
                      }
                      return _Chip(
                        tooltip: AgendaItemSheet.listTooltip,
                        icon: Icons.list,
                        label: list?.name,
                        active: list != null,
                        onTap: () => _chooseList(lists),
                        onClear: list == null
                            ? null
                            : () => setState(() => _listId = null),
                        clearTooltip: AgendaItemSheet.clearListTooltip,
                      );
                    },
                  ),
                  _Chip(
                    tooltip: AgendaItemSheet.locationTooltip,
                    icon: Icons.near_me_outlined,
                    active: location != null,
                    onTap: _chooseLocation,
                  ),
                  _Chip(
                    tooltip: AgendaItemSheet.photoTooltip,
                    icon: Icons.photo_camera_outlined,
                    active: photo != null,
                    onTap: _choosePhoto,
                    onClear: photo == null
                        ? null
                        : () => setState(() => _photo = null),
                    clearTooltip: AgendaItemSheet.clearPhotoTooltip,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                if (!_isNew)
                  TextButton.icon(
                    key: AgendaItemSheet.deleteKey,
                    onPressed: _delete,
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Delete'),
                    style: TextButton.styleFrom(
                      foregroundColor: KairosColors.textSecondary,
                    ),
                  ),
                const Spacer(),
                ValueListenableBuilder(
                  valueListenable: _title,
                  builder: (context, value, _) => FilledButton(
                    key: AgendaItemSheet.saveKey,
                    onPressed: value.text.trim().isEmpty ? null : _save,
                    style: FilledButton.styleFrom(
                      backgroundColor: KairosColors.accent,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: KairosColors.surfaceRaised,
                      disabledForegroundColor: KairosColors.textMuted,
                    ),
                    child: Text(_isNew ? 'Add' : 'Save'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// A rounded option chip, as in the reference: an icon, an optional label,
/// and (when [onClear] is given) a small remove button. Active chips are
/// brand red.
class _Chip extends StatelessWidget {
  const _Chip({
    required this.tooltip,
    required this.icon,
    required this.active,
    required this.onTap,
    this.label,
    this.onClear,
    this.clearTooltip,
  });

  final String tooltip;
  final IconData icon;
  final String? label;
  final bool active;
  final VoidCallback onTap;
  final VoidCallback? onClear;
  final String? clearTooltip;

  @override
  Widget build(BuildContext context) {
    final foreground = active ? Colors.white : KairosColors.textSecondary;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: active ? KairosColors.accent : KairosColors.surfaceRaised,
        borderRadius: BorderRadius.circular(20),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Tooltip(
              message: tooltip,
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(20),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    14,
                    10,
                    onClear == null ? 14 : 4,
                    10,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, size: 18, color: foreground),
                      if (label != null) ...[
                        const SizedBox(width: 6),
                        Text(
                          label!,
                          style: TextStyle(
                            color: foreground,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            if (onClear != null)
              IconButton(
                tooltip: clearTooltip,
                onPressed: onClear,
                visualDensity: VisualDensity.compact,
                iconSize: 16,
                color: foreground,
                icon: const Icon(Icons.close),
              ),
          ],
        ),
      ),
    );
  }
}

/// What the photo options sheet chose.
enum _PhotoAction { camera, gallery, remove }

/// A borderless, unfilled field decoration (overriding the theme's boxed
/// fields), so the sheet reads like the reference: plain lines of text.
InputDecoration _plainField(String hint) => InputDecoration(
  hintText: hint,
  hintStyle: const TextStyle(color: KairosColors.textMuted),
  isCollapsed: true,
  // The theme's boxed fields add padding even to collapsed ones.
  contentPadding: EdgeInsets.zero,
  filled: false,
  border: InputBorder.none,
  enabledBorder: InputBorder.none,
  focusedBorder: InputBorder.none,
);
