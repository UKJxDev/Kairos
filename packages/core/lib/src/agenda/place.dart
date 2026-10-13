import 'dart:async';

/// A point on the Earth, in degrees.
final class GeoPoint {
  const GeoPoint(this.latitude, this.longitude);

  final double latitude;
  final double longitude;

  @override
  bool operator ==(Object other) =>
      other is GeoPoint &&
      other.latitude == latitude &&
      other.longitude == longitude;

  @override
  int get hashCode => Object.hash(latitude, longitude);

  @override
  String toString() => 'GeoPoint($latitude, $longitude)';
}

/// A place the user saved under a name, such as "Home" or "Office", to pick
/// again later.
final class SavedPlace {
  const SavedPlace({
    this.id,
    required this.label,
    required this.address,
    required this.point,
  });

  /// Null until the place has been saved.
  final int? id;
  final String label;
  final String address;
  final GeoPoint point;

  @override
  bool operator ==(Object other) =>
      other is SavedPlace &&
      other.id == id &&
      other.label == label &&
      other.address == address &&
      other.point == point;

  @override
  int get hashCode => Object.hash(id, label, address, point);

  @override
  String toString() => 'SavedPlace($id, "$label", "$address", $point)';
}

/// Where saved places are kept. Implemented by the persistence layer (and by
/// [InMemorySavedPlaceStore] for tests).
abstract interface class SavedPlaceStore {
  /// All saved places in the order they were saved, updated whenever they
  /// change.
  Stream<List<SavedPlace>> watchAll();

  /// Inserts [place]; returns it as stored, with its id.
  Future<SavedPlace> add(SavedPlace place);

  Future<void> delete(int id);
}

/// A [SavedPlaceStore] kept in memory.
final class InMemorySavedPlaceStore implements SavedPlaceStore {
  final _places = <int, SavedPlace>{};
  final _changes = StreamController<void>.broadcast();
  var _nextId = 1;

  @override
  Stream<List<SavedPlace>> watchAll() async* {
    yield [..._places.values];
    await for (final _ in _changes.stream) {
      yield [..._places.values];
    }
  }

  @override
  Future<SavedPlace> add(SavedPlace place) async {
    final stored = SavedPlace(
      id: _nextId++,
      label: place.label,
      address: place.address,
      point: place.point,
    );
    _places[stored.id!] = stored;
    _changes.add(null);
    return stored;
  }

  @override
  Future<void> delete(int id) async {
    _places.remove(id);
    _changes.add(null);
  }
}
