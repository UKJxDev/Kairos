import 'package:kairos_core/kairos_core.dart';

/// The device features onboarding and the profile use, supplied by the app
/// (fakes in tests).
final class AccountServices {
  const AccountServices({
    required this.signIn,
    required this.signOut,
    required this.requestNotifications,
    required this.notificationsEnabled,
    required this.pickPhoto,
    required this.deletePhoto,
  });

  /// Asks the user to choose a Google account; null if they cancelled.
  /// Throws, with words for the user, when sign-in isn't possible.
  final Future<SignedInAccount?> Function() signIn;
  final Future<void> Function() signOut;

  /// Asks to show notifications (agenda reminders).
  final Future<void> Function() requestNotifications;

  /// Whether notifications are allowed.
  final Future<bool> Function() notificationsEnabled;

  /// Takes ([fromCamera]) or picks a photo and returns its stored path, or
  /// null if the user cancelled.
  final Future<String?> Function({required bool fromCamera}) pickPhoto;

  /// Removes a stored photo that's no longer used.
  final Future<void> Function(String path) deletePhoto;

  /// No device features: sign-in is unavailable, nothing is asked.
  static final none = AccountServices(
    signIn: () async => throw const _Unavailable(),
    signOut: () async {},
    requestNotifications: () async {},
    notificationsEnabled: () async => false,
    pickPhoto: ({required fromCamera}) async => null,
    deletePhoto: (_) async {},
  );
}

final class _Unavailable implements Exception {
  const _Unavailable();

  @override
  String toString() => 'Google sign-in isn\'t available.';
}
