/// The person using Kairos: their name, optional Google account, and avatar.
/// Kept on the phone only.
final class Profile {
  const Profile({
    this.firstName = '',
    this.lastName = '',
    this.email,
    this.photoPath,
    this.avatar,
    this.avatarColor = 0,
    this.use24HourTime,
    this.onboarded = false,
  });

  final String firstName;
  final String lastName;

  /// The Gmail address signed in with, or null without an account.
  final String? email;

  /// The avatar photo's stored file. Shown in preference to [avatar].
  final String? photoPath;

  /// The id of the drawn avatar chosen, or null (initials, without a
  /// photo).
  final String? avatar;

  /// Which of the avatar colours the initials sit on.
  final int avatarColor;

  /// Whether times show on a 24-hour clock; null follows the phone.
  final bool? use24HourTime;

  /// Whether the first-launch onboarding is done.
  final bool onboarded;

  bool get signedIn => email != null;

  /// E.g. "Asha Rao"; empty without a name.
  String get name => [
    firstName.trim(),
    lastName.trim(),
  ].where((part) => part.isNotEmpty).join(' ');

  /// Up to two letters for the avatar, e.g. "AR"; empty without a name.
  String get initials => [firstName.trim(), lastName.trim()]
      .where((part) => part.isNotEmpty)
      .map((part) => String.fromCharCode(part.runes.first).toUpperCase())
      .join();

  Profile copyWith({
    String? firstName,
    String? lastName,
    String? email,
    bool clearEmail = false,
    String? photoPath,
    bool clearPhoto = false,
    String? avatar,
    bool clearAvatar = false,
    int? avatarColor,
    bool? use24HourTime,
    bool clearTimeFormat = false,
    bool? onboarded,
  }) => Profile(
    firstName: firstName ?? this.firstName,
    lastName: lastName ?? this.lastName,
    email: clearEmail ? null : email ?? this.email,
    photoPath: clearPhoto ? null : photoPath ?? this.photoPath,
    avatar: clearAvatar ? null : avatar ?? this.avatar,
    avatarColor: avatarColor ?? this.avatarColor,
    use24HourTime: clearTimeFormat ? null : use24HourTime ?? this.use24HourTime,
    onboarded: onboarded ?? this.onboarded,
  );

  @override
  bool operator ==(Object other) =>
      other is Profile &&
      other.firstName == firstName &&
      other.lastName == lastName &&
      other.email == email &&
      other.photoPath == photoPath &&
      other.avatar == avatar &&
      other.avatarColor == avatarColor &&
      other.use24HourTime == use24HourTime &&
      other.onboarded == onboarded;

  @override
  int get hashCode => Object.hash(
    firstName,
    lastName,
    email,
    photoPath,
    avatar,
    avatarColor,
    use24HourTime,
    onboarded,
  );

  @override
  String toString() => 'Profile("$name", $email, onboarded: $onboarded)';
}

/// A Google account signed in with: what Kairos keeps from it.
final class SignedInAccount {
  const SignedInAccount({required this.email, this.displayName});

  final String email;
  final String? displayName;

  /// [displayName] split into first and last name (the last word is the
  /// last name).
  (String, String) get names {
    final parts = (displayName ?? '').trim().split(RegExp(r'\s+'))
      ..removeWhere((part) => part.isEmpty);
    if (parts.isEmpty) return ('', '');
    if (parts.length == 1) return (parts.single, '');
    return (parts.sublist(0, parts.length - 1).join(' '), parts.last);
  }
}

/// Where the profile is kept. Implemented by the persistence layer (and by
/// [InMemoryProfileStore] for tests).
abstract interface class ProfileStore {
  /// The saved profile, or an empty one (not onboarded) the first time.
  Future<Profile> load();

  Future<void> save(Profile profile);
}

/// A [ProfileStore] kept in memory.
final class InMemoryProfileStore implements ProfileStore {
  InMemoryProfileStore([this._profile = const Profile()]);

  Profile _profile;

  @override
  Future<Profile> load() async => _profile;

  @override
  Future<void> save(Profile profile) async => _profile = profile;
}
