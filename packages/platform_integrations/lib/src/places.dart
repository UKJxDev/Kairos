import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:kairos_core/kairos_core.dart';

/// Why a place couldn't be found, in words for the user.
final class PlaceUnavailable implements Exception {
  const PlaceUnavailable(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Where the phone is now.
///
/// Asks for location permission if needed. Throws [PlaceUnavailable] when
/// location is off or permission is refused.
Future<GeoPoint> currentPosition() async {
  if (!await Geolocator.isLocationServiceEnabled()) {
    throw const PlaceUnavailable('Location is turned off on this phone.');
  }
  var permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
  }
  if (permission == LocationPermission.denied ||
      permission == LocationPermission.deniedForever) {
    throw const PlaceUnavailable('Kairos isn\'t allowed to use location.');
  }

  final position = await Geolocator.getCurrentPosition(
    locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
  );
  return GeoPoint(position.latitude, position.longitude);
}

/// A short address for [point], e.g. "219, Sector 5, Hari Nagar Ashram,
/// New Delhi", or null when none is found (e.g. offline).
Future<String?> addressAt(GeoPoint point) async {
  final List<Placemark> places;
  try {
    places = await Geocoding().placemarkFromCoordinates(
      point.latitude,
      point.longitude,
    );
  } on Exception {
    return null;
  }
  if (places.isEmpty) return null;
  final place = places.first;
  final postalCode = place.postalCode ?? '';
  final parts = <String>[];
  void add(String? part) {
    part = part?.trim();
    if (part == null || part.isEmpty || parts.contains(part)) return;
    // The state, PIN / post code, and country only lengthen it.
    if (part == place.country || part == place.administrativeArea) return;
    if (postalCode.isNotEmpty && part.contains(postalCode)) return;
    parts.add(part);
  }

  // On Android the street is the whole address line.
  (place.street ?? '').split(',').forEach(add);
  add(place.subLocality);
  add(place.locality ?? place.subAdministrativeArea);
  return parts.isEmpty ? null : parts.join(', ');
}

/// Where the place or address [query] is, or null when nothing matches.
Future<GeoPoint?> findPlace(String query) async {
  try {
    final found = await Geocoding().locationFromAddress(query);
    if (found.isEmpty) return null;
    return GeoPoint(found.first.latitude, found.first.longitude);
  } on Exception {
    return null;
  }
}
