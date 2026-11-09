import 'canvas_element.dart';
import 'canvas_state.dart';

/// Combines this device's edits with changes made elsewhere to the same
/// canvas (e.g. arriving by sync while the note is open).
///
/// [base] is the canvas both started from, [local] has this device's edits,
/// and [remote] is what's stored now. For each element:
///
/// - added or changed in [local]: [local]'s copy;
/// - removed in [local]: removed;
/// - untouched in [local]: [remote]'s copy (so edits and removals made
///   elsewhere stand);
/// - only in [remote]: kept.
///
/// Elements keep [local]'s stacking order, with ones only [remote] has in
/// front. When either side made no changes, the result is simply the other.
CanvasState rebaseCanvas({
  required CanvasState base,
  required CanvasState local,
  required CanvasState remote,
}) {
  if (local == base) return remote;
  if (remote == base) return local;

  final before = {for (final e in base.elements) e.id: e};
  final there = {for (final e in remote.elements) e.id: e};
  final here = {for (final e in local.elements) e.id};
  final result = <CanvasElement>[];
  for (final element in local.elements) {
    final original = before[element.id];
    if (original == null || original != element) {
      result.add(element);
    } else if (there[element.id] case final latest?) {
      result.add(latest);
    }
  }
  for (final element in remote.elements) {
    if (!here.contains(element.id) && !before.containsKey(element.id)) {
      result.add(element);
    }
  }
  return CanvasState(result);
}
