import 'dart:convert';

import 'canvas_element.dart';

/// The contents of one Daily Note canvas: its elements, back to front.
///
/// Immutable: every operation returns a new canvas and leaves this one
/// unchanged.
final class CanvasState {
  /// Creates a canvas holding a copy of [elements]. Later changes to the
  /// given list do not affect this canvas.
  CanvasState(Iterable<CanvasElement> elements)
    : elements = List.unmodifiable(elements);

  static final empty = CanvasState(const []);

  /// The canvas's elements, from the back (drawn first) to the front.
  final List<CanvasElement> elements;

  /// True when there is nothing on the canvas.
  bool get isBlank => elements.isEmpty;

  CanvasElement? byId(String id) {
    for (final element in elements) {
      if (element.id == id) return element;
    }
    return null;
  }

  /// An id no element on this canvas has: `el-N`, one more than the highest
  /// such number in use.
  String nextId() => 'el-${_highestNumber() + 1}';

  int _highestNumber() {
    var highest = 0;
    for (final element in elements) {
      final dash = element.id.lastIndexOf('-');
      final number = int.tryParse(element.id.substring(dash + 1));
      if (number != null && number > highest) highest = number;
    }
    return highest;
  }

  /// Returns a canvas with [element] added at the front.
  CanvasState withElement(CanvasElement element) =>
      CanvasState([...elements, element]);

  /// Returns a canvas in which each element with the id of one of [updated]
  /// is replaced by it. Elements not on the canvas are ignored.
  CanvasState withUpdated(Iterable<CanvasElement> updated) {
    final byId = {for (final element in updated) element.id: element};
    return CanvasState([
      for (final element in elements) byId[element.id] ?? element,
    ]);
  }

  /// Returns a canvas without the elements whose ids are in [ids].
  CanvasState without(Set<String> ids) => CanvasState([
    for (final element in elements)
      if (!ids.contains(element.id)) element,
  ]);

  /// Returns a canvas with the elements in [ids] moved in front of all
  /// others, keeping their order among themselves.
  CanvasState broughtToFront(Set<String> ids) => CanvasState([
    for (final element in elements)
      if (!ids.contains(element.id)) element,
    for (final element in elements)
      if (ids.contains(element.id)) element,
  ]);

  /// Returns a canvas with the elements in [ids] moved behind all others,
  /// keeping their order among themselves.
  CanvasState sentToBack(Set<String> ids) => CanvasState([
    for (final element in elements)
      if (ids.contains(element.id)) element,
    for (final element in elements)
      if (!ids.contains(element.id)) element,
  ]);

  /// Returns a canvas with a copy of each element in [ids], shifted by
  /// [offset] and given a new id and a seed from [newSeed], in front of
  /// everything; and the new copies' ids, in order.
  (CanvasState, List<String>) withDuplicates(
    Set<String> ids, {
    required CanvasPoint offset,
    required int Function() newSeed,
  }) {
    var number = _highestNumber();
    final copies = [
      for (final element in elements)
        if (ids.contains(element.id))
          element.copyWith(
            id: 'el-${++number}',
            x: element.x + offset.x,
            y: element.y + offset.y,
            seed: newSeed(),
            locked: false,
          ),
    ];
    return (
      CanvasState([...elements, ...copies]),
      [for (final copy in copies) copy.id],
    );
  }

  /// Every image file the canvas refers to.
  Set<String> get imagePaths => {
    for (final element in elements) ?element.imagePath,
  };

  String toJson() => jsonEncode({
    'version': 1,
    'elements': [for (final element in elements) element.toJson()],
  });

  /// Reads a canvas written by [toJson].
  factory CanvasState.fromJson(String source) {
    final json = jsonDecode(source) as Map<String, Object?>;
    return CanvasState([
      for (final element in (json['elements'] as List?) ?? const [])
        CanvasElement.fromJson(element as Map<String, Object?>),
    ]);
  }

  @override
  bool operator ==(Object other) {
    if (other is! CanvasState || other.elements.length != elements.length) {
      return false;
    }
    for (var i = 0; i < elements.length; i++) {
      if (other.elements[i] != elements[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll(elements);
}
