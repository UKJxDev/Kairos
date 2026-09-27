import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:kairos_core/kairos_core.dart';

import 'canvas_style.dart';

/// One day's Daily Note while it's open: its canvas, undo history, and the
/// style for new elements. Every completed change is saved to [store].
///
/// Shared by everything showing the day (the home page's card and the
/// full-screen canvas), so they always agree.
///
/// Changes stored from elsewhere while it's open (e.g. by sync) are taken
/// in alongside this device's edits, never overwritten by them: each save
/// tells the store which stored canvas the edits started from. Taking such
/// changes in clears undo, so undoing can't silently remove them.
class DailyNoteController extends ChangeNotifier {
  DailyNoteController({required this.store, required this.day}) {
    _load();
  }

  final DailyNoteStore store;

  /// The day, at local midnight.
  final DateTime day;

  final _history = CanvasHistory();
  final _random = math.Random();

  CanvasState _canvas = CanvasState.empty;
  CanvasState get canvas => _canvas;

  /// The canvas as last known to be stored: what edits are based on.
  CanvasState _stored = CanvasState.empty;

  /// Saves started but not finished.
  var _pending = 0;

  /// Whether a change is under way ([preview] without [commit] yet), e.g.
  /// mid-drag. Its frames are worked out from the canvas as it began, so
  /// changes from elsewhere wait until it ends ([_missed]).
  var _previewing = false;
  CanvasState? _missed;
  StreamSubscription<CanvasState>? _watch;

  /// Whether the stored canvas has been read (edits wait until then).
  bool get loaded => _loaded;
  bool _loaded = false;

  CanvasStyle _style = const CanvasStyle();
  CanvasStyle get style => _style;
  set style(CanvasStyle value) {
    _style = value;
    notifyListeners();
  }

  bool get canUndo => _history.canUndo;
  bool get canRedo => _history.canRedo;

  /// Saves run one after another, so the last change is the one kept.
  Future<void> _saving = Future.value();
  bool _disposed = false;

  Future<void> _load() async {
    final stored = await store.load(day);
    if (_disposed) return;
    _canvas = _stored = stored;
    _loaded = true;
    _watch = store.watch(day).listen(_onStored);
    notifyListeners();
  }

  /// The stored canvas changed. Own saves are reconciled when they finish;
  /// anything else came from elsewhere.
  void _onStored(CanvasState stored) {
    if (_disposed || _pending > 0 || stored == _stored) return;
    if (_previewing) {
      _missed = stored;
      return;
    }
    _takeIn(stored, base: _stored);
  }

  /// Takes in [stored], which changed from [base] elsewhere, keeping this
  /// device's edits since [base].
  void _takeIn(CanvasState stored, {required CanvasState base}) {
    _canvas = rebaseCanvas(base: base, local: _canvas, remote: stored);
    _stored = stored;
    _history.clear();
    notifyListeners();
  }

  /// A new seed for an element's hand-drawn wobble.
  int newSeed() => _random.nextInt(1 << 31);

  /// Shows [canvas] without recording it, e.g. each frame of a drag. Call
  /// [commit] when the change is complete.
  void preview(CanvasState canvas) {
    _previewing = true;
    _canvas = canvas;
    notifyListeners();
  }

  /// Records the change from [before] to the current canvas (or to [after],
  /// when given) as one undo step, and saves it. Nothing is recorded when
  /// nothing changed.
  void commit(CanvasState before, [CanvasState? after]) {
    _previewing = false;
    final missed = _missed;
    _missed = null;
    if (after != null) _canvas = after;
    if (_canvas == before) {
      // Nothing to save; take in what arrived meanwhile.
      if (missed != null && missed != _stored) {
        _takeIn(missed, base: _stored);
      } else {
        notifyListeners();
      }
      return;
    }
    _history.record(before);
    // The save keeps whatever arrived meanwhile (see [_save]).
    _save();
    notifyListeners();
  }

  /// Replaces the canvas with [next] as one undo step.
  void apply(CanvasState next) => commit(_canvas, next);

  void undo() {
    final previous = _history.undo(_canvas);
    if (previous == null) return;
    _canvas = previous;
    _save();
    notifyListeners();
  }

  void redo() {
    final next = _history.redo(_canvas);
    if (next == null) return;
    _canvas = next;
    _save();
    notifyListeners();
  }

  void _save() {
    final canvas = _canvas;
    _pending++;
    _saving = _saving.then((_) async {
      try {
        final stored = await store.save(day, canvas, base: _stored);
        if (_disposed) return;
        if (stored == canvas) {
          _stored = stored;
        } else {
          // Changes from elsewhere were kept alongside this save.
          _takeIn(stored, base: canvas);
        }
      } finally {
        _pending--;
      }
    });
  }

  /// Waits for pending saves, e.g. in tests.
  Future<void> flush() => _saving;

  @override
  void dispose() {
    _disposed = true;
    _watch?.cancel();
    super.dispose();
  }
}
