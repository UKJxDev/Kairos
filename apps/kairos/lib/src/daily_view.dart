import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:kairos_agenda_ui/kairos_agenda_ui.dart';
import 'package:kairos_canvas/kairos_canvas.dart';
import 'package:kairos_core/kairos_core.dart';

import 'day_header.dart';

/// The default screen: one day, with its Agenda above its Daily Note.
///
/// Agenda items are kept by [agenda], and Daily Notes by [notes] (both in
/// the local database in the app).
class DailyView extends StatefulWidget {
  const DailyView({
    super.key,
    this.now = DateTime.now,
    this.agenda,
    this.notes,
    this.pickImage,
    this.profile,
    this.onOpenProfile,
    required this.attachments,
  });

  /// Source of the current time, so tests can fix "today".
  final DateTime Function() now;

  /// The Agenda's service; without one, items are kept in memory only.
  final AgendaService? agenda;
  final AgendaAttachments attachments;

  /// Where Daily Notes are kept; without one, they're kept in memory only.
  final DailyNoteStore? notes;

  /// Picks an image for the Daily Note canvas; without it, there's no image
  /// tool.
  final Future<String?> Function()? pickImage;

  /// The profile, shown at the top left; tapping it calls [onOpenProfile].
  final Profile? profile;
  final VoidCallback? onOpenProfile;

  @override
  State<DailyView> createState() => _DailyViewState();
}

class _DailyViewState extends State<DailyView> with WidgetsBindingObserver {
  late DateTime _selectedDay = _today();

  late final AgendaService _agenda =
      widget.agenda ??
      AgendaService(
        store: InMemoryAgendaStore(),
        reminders: const _NoReminders(),
        deletePhotoFile: (_) async {},
        now: widget.now,
      );

  /// Fires just after the next midnight, so "today" (the go-to-today
  /// button's number and the Today / Yesterday / Tomorrow label) moves on
  /// while the app stays open. The selected day itself doesn't move: the
  /// user may be in the middle of writing that day's note.
  Timer? _midnightTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scheduleMidnightRefresh();
  }

  @override
  void dispose() {
    _retireTimer?.cancel();
    _disposeRetired();
    _note.dispose();
    _midnightTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _scheduleMidnightRefresh() {
    _midnightTimer?.cancel();
    final now = widget.now();
    final nextMidnight = DateTime(now.year, now.month, now.day + 1);
    // A second's margin so "now" is safely in the new day when it fires.
    _midnightTimer = Timer(
      nextMidnight.difference(now) + const Duration(seconds: 1),
      _refreshToday,
    );
  }

  /// Redraws with the current "today" and plans the next refresh.
  void _refreshToday() {
    if (!mounted) return;
    setState(() {});
    _scheduleMidnightRefresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The day may have changed while the app was in the background, and
    // timers don't run reliably there.
    if (state == AppLifecycleState.resumed) _refreshToday();
  }

  late final DailyNoteStore _notes = widget.notes ?? InMemoryDailyNoteStore();

  /// The selected day's Daily Note, shared by its card and full-screen page.
  late DailyNoteController _note = _noteFor(_selectedDay);

  DailyNoteController _noteFor(DateTime day) =>
      DailyNoteController(store: _notes, day: DateUtils.dateOnly(day));

  /// Notes of days just left, still fading out.
  final _retired = <DailyNoteController>[];
  Timer? _retireTimer;

  void _disposeRetired() {
    for (final note in _retired) {
      note.dispose();
    }
    _retired.clear();
  }

  /// Shows [day], with its own Daily Note.
  void _showDay(DateTime day) {
    setState(() {
      _selectedDay = DateUtils.dateOnly(day);
      if (_note.day != _selectedDay) {
        final previous = _note;
        _note = _noteFor(_selectedDay);
        // Once the old day has faded out. Its pending saves still finish.
        _retired.add(previous);
        _retireTimer?.cancel();
        _retireTimer = Timer(_dayFade * 2, _disposeRetired);
      }
    });
  }

  DateTime _today() => DateUtils.dateOnly(widget.now());

  void _moveBy(int days) {
    // Calendar arithmetic rather than Duration, so DST changes can't shift
    // the date.
    _showDay(
      DateTime(_selectedDay.year, _selectedDay.month, _selectedDay.day + days),
    );
  }

  void _goToToday() => _showDay(_today());

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDay,
      currentDate: _today(),
      // The archive is meant to be unbounded; the picker needs some range.
      firstDate: DateTime(1900),
      lastDate: DateTime(2200),
    );
    if (picked != null && mounted) _showDay(picked);
  }

  @override
  Widget build(BuildContext context) {
    // The screen's height ignoring the keyboard, so opening the keyboard
    // doesn't shrink the Daily Note; the page scrolls instead.
    // viewPadding (unlike padding) is unaffected by the keyboard.
    final screenHeight =
        MediaQuery.sizeOf(context).height -
        MediaQuery.viewPaddingOf(context).vertical;
    // Ample room to write and draw: most of a screen.
    final noteHeight = math.max(_minNoteHeight, screenHeight * _noteShare);

    return Scaffold(
      body: SafeArea(
        // One page that scrolls: the header, the whole Agenda however many
        // items it has, then the Daily Note.
        child: SingleChildScrollView(
          // While the canvas holds a touch (drawing, moving the selection,
          // two-finger zoom), the page stays put.
          physics: _canvasHoldsTouch
              ? const NeverScrollableScrollPhysics()
              : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DayHeader(
                date: _selectedDay,
                today: _today(),
                onPreviousDay: () => _moveBy(-1),
                onNextDay: () => _moveBy(1),
                onPickDate: _pickDate,
                onToday: _goToToday,
                profile: widget.profile,
                onProfile: widget.onOpenProfile,
              ),
              // A gentle cross-fade when the day changes.
              AnimatedSwitcher(
                duration: _dayFade,
                layoutBuilder: (current, previous) => Stack(
                  fit: StackFit.passthrough,
                  alignment: Alignment.topCenter,
                  children: [...previous, ?current],
                ),
                child: Padding(
                  key: ValueKey(_selectedDay),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AgendaSection(
                        service: _agenda,
                        attachments: widget.attachments,
                        day: _selectedDay,
                        today: _today(),
                      ),
                      const SizedBox(height: _sectionGap),
                      SizedBox(
                        height: noteHeight,
                        child: DailyNoteSection(
                          controller: _note,
                          pickImage: widget.pickImage,
                          onTouchHeld: _holdTouch,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Whether the Daily Note's canvas is handling the current touch, so the
  /// page mustn't scroll.
  bool _canvasHoldsTouch = false;

  void _holdTouch(bool held) {
    if (held != _canvasHoldsTouch) setState(() => _canvasHoldsTouch = held);
  }
}

/// The Daily Note card's share of the screen's height, and its least
/// height (e.g. in landscape).
const double _noteShare = 0.78;
const double _minNoteHeight = 420;

/// Space between the Agenda and the Daily Note.
const double _sectionGap = 12;

/// How long changing day takes to fade across.
const _dayFade = Duration(milliseconds: 220);

/// No alarms: used when the app runs without the phone's notifications.
final class _NoReminders implements ReminderScheduler {
  const _NoReminders();

  @override
  Future<void> schedule(AgendaItem item) async {}

  @override
  Future<void> cancel(int itemId) async {}
}
