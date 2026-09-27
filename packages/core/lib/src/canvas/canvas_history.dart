import 'canvas_state.dart';

/// Undo and redo for one canvas: the states before (and, after undoing,
/// after) each recorded change.
///
/// Record a change once it is complete — a finished drag, not every frame
/// of it — so each undo step is one meaningful change.
final class CanvasHistory {
  /// Keeps at most [limit] steps to undo.
  CanvasHistory({this.limit = 200});

  final int limit;
  final _undo = <CanvasState>[];
  final _redo = <CanvasState>[];

  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  /// Records that the canvas was [before] and has now changed. Clears redo.
  void record(CanvasState before) {
    _undo.add(before);
    if (_undo.length > limit) _undo.removeAt(0);
    _redo.clear();
  }

  /// Forgets every step, e.g. when the canvas changed in a way the steps
  /// don't know about.
  void clear() {
    _undo.clear();
    _redo.clear();
  }

  /// The state to go back to from [current], or null when there is none.
  CanvasState? undo(CanvasState current) {
    if (_undo.isEmpty) return null;
    _redo.add(current);
    return _undo.removeLast();
  }

  /// The state to go forward to from [current], or null when there is none.
  CanvasState? redo(CanvasState current) {
    if (_redo.isEmpty) return null;
    _undo.add(current);
    return _redo.removeLast();
  }
}
