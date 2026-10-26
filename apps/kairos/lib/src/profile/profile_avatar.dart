import 'dart:io';

import 'package:flutter/material.dart';
import 'package:kairos_core/kairos_core.dart';
import 'package:kairos_widgets/kairos_widgets.dart';

import 'avatars.dart';

/// Colours the avatar's initials can sit on; [Profile.avatarColor] picks
/// one.
const avatarColors = [
  KairosColors.accent,
  Color(0xFF8A5A44),
  Color(0xFF3F6B4F),
  Color(0xFF365F86),
  Color(0xFF6B4A85),
  Color(0xFF8A6D2B),
  Color(0xFF4A5560),
  Color(0xFF8C3B5E),
];

/// Links the home page's profile button to the profile page's picture, so
/// the picture flies between them.
const profileHeroTag = 'kairos-profile-avatar';

Color avatarColorOf(Profile profile) =>
    avatarColors[profile.avatarColor % avatarColors.length];

/// The profile's picture: its photo, else its drawn avatar, else its
/// initials on its colour (a person icon without a name).
class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({super.key, required this.profile, this.size = 40});

  final Profile profile;
  final double size;

  @override
  Widget build(BuildContext context) {
    final photo = profile.photoPath;
    final initials = profile.initials;
    final avatar = Avatar.byName(profile.avatar);
    return SizedBox.square(
      dimension: size,
      child: ClipOval(
        child: photo != null
            ? Image.file(
                File(photo),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => _initials(initials),
              )
            : avatar != null
            ? AvatarPicture(avatar, size: size)
            : _initials(initials),
      ),
    );
  }

  Widget _initials(String initials) => ColoredBox(
    color: avatarColorOf(profile),
    child: Center(
      child: initials.isEmpty
          ? Icon(
              Icons.person_outline,
              size: size * 0.55,
              color: KairosColors.onAccent,
            )
          : Text(
              initials,
              style: TextStyle(
                color: KairosColors.onAccent,
                fontSize: size * 0.4,
                fontWeight: FontWeight.w600,
              ),
            ),
    ),
  );
}

/// The avatar with a small camera badge, inviting a tap to change it.
class EditableAvatar extends StatelessWidget {
  const EditableAvatar({
    super.key,
    required this.profile,
    required this.onTap,
    this.size = 112,
    this.heroTag,
  });

  final Profile profile;
  final VoidCallback onTap;
  final double size;

  /// Flies the picture to or from another with this tag on a page change.
  final Object? heroTag;

  static const tooltip = 'Change profile picture';

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: SizedBox.square(
          dimension: size,
          child: Stack(
            children: [
              if (heroTag == null)
                ProfileAvatar(profile: profile, size: size)
              else
                Hero(
                  tag: heroTag!,
                  child: ProfileAvatar(profile: profile, size: size),
                ),
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  width: size * 0.34,
                  height: size * 0.34,
                  decoration: BoxDecoration(
                    color: KairosColors.surfaceRaised,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: KairosColors.background,
                      width: 3,
                    ),
                  ),
                  child: Icon(
                    Icons.photo_camera_outlined,
                    size: size * 0.17,
                    color: KairosColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
