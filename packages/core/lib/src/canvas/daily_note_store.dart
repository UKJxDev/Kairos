import 'dart:async';

import 'canvas_rebase.dart';
import 'canvas_state.dart';

/// Where each day's Daily Note canvas is kept. Implemented by the
/// persistence layer (and by [InMemoryDailyNoteStore] for tests).
abstract interface class DailyNoteStore {
  /// The canvas for [day] (at local midnight); empty when there is none.
  Future<CanvasState> load(DateTime day);

  /// The canvas for [day] now and whenever it changes, including changes
  /// made elsewhere (e.g. by sync).
  Stream<CanvasState> watch(DateTime day);

  /// Keeps [canvas] as [day]'s note and returns what is stored.
  ///
  /// With [base] (the stored canvas the edits started from), changes stored
  /// since then are kept rather than overwritten: the stored canvas becomes
  /// [rebaseCanvas] of the three, which can differ from [canvas].
  Future<CanvasState> save(
    DateTime day,
    CanvasState canvas, {
    CanvasState? base,
  });
}

/// A [DailyNoteStore] kept in memory.
final class InMemoryDailyNoteStore implements DailyNoteStore {
  final _notes = <DateTime, CanvasState>{};
  final _changes = StreamController<DateTime>.broadcast();

  @override
  Future<CanvasState> load(DateTime day) async =>
      _notes[day] ?? CanvasState.empty;

  @override
  Stream<CanvasState> watch(DateTime day) async* {
    yield _notes[day] ?? CanvasState.empty;
    await for (final changed in _changes.stream) {
      if (changed == day) yield _notes[day] ?? CanvasState.empty;
    }
  }

  @override
  Future<CanvasState> save(
    DateTime day,
    CanvasState canvas, {
    CanvasState? base,
  }) async {
    final stored = _notes[day] ?? CanvasState.empty;
    final result = base == null
        ? canvas
        : rebaseCanvas(base: base, local: canvas, remote: stored);
    if (result.isBlank) {
      _notes.remove(day);
    } else {
      _notes[day] = result;
    }
    _changes.add(day);
    return result;
  }
}
