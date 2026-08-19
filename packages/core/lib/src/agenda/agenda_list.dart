/// A named list of agenda items the user made, such as "Groceries" or
/// "Work". An item is in at most one list.
final class AgendaList {
  const AgendaList({this.id, required this.name, this.colorIndex = 0});

  /// Null until the list has been saved.
  final int? id;
  final String name;

  /// Which of the app's list colours it uses.
  final int colorIndex;

  AgendaList copyWith({String? name, int? colorIndex}) => AgendaList(
    id: id,
    name: name ?? this.name,
    colorIndex: colorIndex ?? this.colorIndex,
  );

  @override
  bool operator ==(Object other) =>
      other is AgendaList &&
      other.id == id &&
      other.name == name &&
      other.colorIndex == colorIndex;

  @override
  int get hashCode => Object.hash(id, name, colorIndex);

  @override
  String toString() => 'AgendaList($id, "$name")';
}
