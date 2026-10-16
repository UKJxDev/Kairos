import 'package:kairos_core/kairos_core.dart';

/// Where a photo comes from.
enum PhotoSource { camera, gallery }

/// The device features the Agenda's editor uses, supplied by the app (so
/// this package stays free of platform code), and the user's saved places.
final class AgendaAttachments {
  const AgendaAttachments({
    required this.pickPhoto,
    required this.currentPosition,
    required this.addressAt,
    required this.findPlace,
    required this.savedPlaces,
    required this.discardPhoto,
  });

  /// Takes or picks a photo and returns its stored path, or null if the user
  /// cancelled.
  final Future<String?> Function(PhotoSource source) pickPhoto;

  /// Where the phone is. Throws when it can't be found; the exception's
  /// text is shown to the user.
  final Future<GeoPoint> Function() currentPosition;

  /// A short address for a point on the map, or null when none is found.
  final Future<String?> Function(GeoPoint point) addressAt;

  /// Where a typed place or address is, or null when nothing matches.
  final Future<GeoPoint?> Function(String query) findPlace;

  /// Places saved under a name ("Home", "Office") to pick again.
  final SavedPlaceStore savedPlaces;

  /// Removes a photo file that was picked but ended up unused.
  final Future<void> Function(String path) discardPhoto;

  /// No device features: picking does nothing, location is unavailable, and
  /// saved places are kept in memory.
  static final none = AgendaAttachments(
    pickPhoto: (_) async => null,
    currentPosition: () async => throw const _Unavailable(),
    addressAt: (_) async => null,
    findPlace: (_) async => null,
    savedPlaces: InMemorySavedPlaceStore(),
    discardPhoto: (_) async {},
  );
}

final class _Unavailable implements Exception {
  const _Unavailable();

  @override
  String toString() => 'Location isn\'t available.';
}
