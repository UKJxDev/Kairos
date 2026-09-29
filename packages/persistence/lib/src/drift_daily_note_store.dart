import 'package:drift/drift.dart';
import 'package:kairos_core/kairos_core.dart';

import 'kairos_database.dart';

/// A [DailyNoteStore] backed by the SQLite [KairosDatabase]: one row per
/// day that has (or had) a note.
///
/// Each save also brings the day's [NoteSyncMeta] up to date, so sync can
/// tell which elements changed. A canvas cleared after it had elements
/// keeps its row, holding the removed elements' tombstones.
final class DriftDailyNoteStore implements DailyNoteStore {
  DriftDailyNoteStore(this._db, {this._clock = systemSyncClock});

  final KairosDatabase _db;
  final SyncClock _clock;

  static int _dayKey(DateTime day) =>
      day.year * 10000 + day.month * 100 + day.day;

  static CanvasState _canvasOf(DailyNoteRow? row) =>
      row == null ? CanvasState.empty : CanvasState.fromJson(row.canvas);

  SimpleSelectStatement<$DailyNotesTable, DailyNoteRow> _query(DateTime day) =>
      _db.select(_db.dailyNotes)..where((row) => row.day.equals(_dayKey(day)));

  Future<DailyNoteRow?> _row(DateTime day) => _query(day).getSingleOrNull();

  @override
  Future<CanvasState> load(DateTime day) async => _canvasOf(await _row(day));

  @override
  Stream<CanvasState> watch(DateTime day) =>
      _query(day).watchSingleOrNull().map(_canvasOf).distinct();

  @override
  Future<CanvasState> save(
    DateTime day,
    CanvasState canvas, {
    CanvasState? base,
  }) => _db.transaction(() async {
    final row = await _row(day);
    final stored = _canvasOf(row);
    // Keep what was stored since [base] (e.g. by sync) alongside the edits.
    final result = base == null
        ? canvas
        : rebaseCanvas(base: base, local: canvas, remote: stored);
    final meta =
        (row == null ? NoteSyncMeta.empty : NoteSyncMeta.fromJson(row.sync))
            .advance(
              before: stored,
              after: result,
              now: _clock(),
              newKey: newSyncId,
            );
    // Nothing drawn now or before: no row needed.
    if (row == null && meta.isEmpty) return result;
    await _db
        .into(_db.dailyNotes)
        .insertOnConflictUpdate(
          DailyNotesCompanion.insert(
            day: Value(_dayKey(day)),
            canvas: result.toJson(),
            sync: Value(meta.toJson()),
          ),
        );
    return result;
  });

  /// The day's sync bookkeeping, e.g. for tests and sync.
  Future<NoteSyncMeta> syncMeta(DateTime day) async {
    final row = await _row(day);
    return row == null ? NoteSyncMeta.empty : NoteSyncMeta.fromJson(row.sync);
  }
}
