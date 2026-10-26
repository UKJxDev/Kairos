import 'package:flutter/material.dart';
import 'package:kairos_core/kairos_core.dart';
import 'package:kairos_widgets/kairos_widgets.dart';

import 'account_services.dart';
import 'avatars.dart';
import 'profile_avatar.dart';

/// What the avatar sheet chose.
sealed class _Pick {
  const _Pick();
}

final class _PhotoPick extends _Pick {
  const _PhotoPick({required this.fromCamera});

  final bool fromCamera;
}

final class _AvatarPick extends _Pick {
  const _AvatarPick(this.avatar);

  final Avatar avatar;
}

final class _InitialsPick extends _Pick {
  const _InitialsPick(this.color);

  final int color;
}

/// Lets the user change the profile picture: take or choose a photo, pick a
/// drawn avatar, or use initials on a colour. Returns the changed profile,
/// or null when nothing changed. A replaced photo's file is removed.
Future<Profile?> showAvatarSheet({
  required BuildContext context,
  required Profile profile,
  required AccountServices services,
}) async {
  final pick = await showModalBottomSheet<_Pick>(
    context: context,
    backgroundColor: KairosColors.surface,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => _AvatarSheet(profile: profile),
  );
  if (pick == null) return null;
  final oldPhoto = profile.photoPath;
  final Profile updated;
  switch (pick) {
    case _PhotoPick(:final fromCamera):
      final path = await services.pickPhoto(fromCamera: fromCamera);
      if (path == null) return null;
      updated = profile.copyWith(photoPath: path, clearAvatar: true);
    case _AvatarPick(:final avatar):
      updated = profile.copyWith(clearPhoto: true, avatar: avatar.name);
    case _InitialsPick(:final color):
      updated = profile.copyWith(
        clearPhoto: true,
        clearAvatar: true,
        avatarColor: color,
      );
  }
  if (oldPhoto != null && oldPhoto != updated.photoPath) {
    await services.deletePhoto(oldPhoto);
  }
  return updated;
}

/// Key of the avatar sheet's initials colour [index].
Key avatarColorKey(int index) => ValueKey('avatar-color-$index');

/// Key of the avatar sheet's drawn [avatar].
Key avatarKey(Avatar avatar) => ValueKey('avatar-${avatar.name}');

class _AvatarSheet extends StatelessWidget {
  const _AvatarSheet({required this.profile});

  final Profile profile;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    Widget option(IconData icon, String label, _Pick pick) => Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Material(
          color: KairosColors.surfaceRaised,
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => Navigator.pop(context, pick),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Column(
                children: [
                  Icon(icon, color: KairosColors.accent),
                  const SizedBox(height: 6),
                  Text(
                    label,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    /// [children] four to a row, each a square filling its share.
    Widget grid(List<Widget> children) => LayoutBuilder(
      builder: (context, constraints) {
        const gap = 14.0;
        final side = (constraints.maxWidth - gap * 3) / 4;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final child in children)
              SizedBox.square(dimension: side, child: child),
          ],
        );
      },
    );

    Widget choice({
      required Key key,
      required bool selected,
      required _Pick pick,
      required Widget child,
    }) => InkResponse(
      key: key,
      onTap: () => Navigator.pop(context, pick),
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? KairosColors.accent : Colors.transparent,
            width: 3,
          ),
        ),
        child: Padding(padding: const EdgeInsets.all(3), child: child),
      ),
    );

    final noPicture = profile.photoPath == null && profile.avatar == null;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(child: ProfileAvatar(profile: profile, size: 112)),
            const SizedBox(height: 20),
            Row(
              children: [
                option(
                  Icons.photo_camera_outlined,
                  'Camera',
                  const _PhotoPick(fromCamera: true),
                ),
                option(
                  Icons.photo_library_outlined,
                  'Photo',
                  const _PhotoPick(fromCamera: false),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Text('Choose an avatar', style: textTheme.titleMedium),
            const SizedBox(height: 12),
            grid([
              for (final avatar in Avatar.values)
                choice(
                  key: avatarKey(avatar),
                  selected:
                      profile.photoPath == null &&
                      profile.avatar == avatar.name,
                  pick: _AvatarPick(avatar),
                  child: AvatarPicture(avatar, size: 72),
                ),
            ]),
            const SizedBox(height: 24),
            Text('Or your initials', style: textTheme.titleMedium),
            const SizedBox(height: 12),
            grid([
              for (final (index, _) in avatarColors.indexed)
                choice(
                  key: avatarColorKey(index),
                  selected: noPicture && profile.avatarColor == index,
                  pick: _InitialsPick(index),
                  child: ProfileAvatar(
                    profile: profile.copyWith(
                      clearPhoto: true,
                      clearAvatar: true,
                      avatarColor: index,
                    ),
                    size: 72,
                  ),
                ),
            ]),
          ],
        ),
      ),
    );
  }
}

/// The profile's picture and name: an avatar to tap and change, and first
/// and last name fields. Every change is reported through [onChanged].
class ProfileForm extends StatefulWidget {
  const ProfileForm({
    super.key,
    required this.profile,
    required this.services,
    required this.onChanged,
    this.autofocus = false,
    this.showAvatar = true,
  });

  final Profile profile;

  /// Whether the form starts with the avatar (the profile page shows it in
  /// its own header).
  final bool showAvatar;
  final AccountServices services;
  final ValueChanged<Profile> onChanged;
  final bool autofocus;

  static const firstNameKey = ValueKey('profile-first-name');
  static const lastNameKey = ValueKey('profile-last-name');

  @override
  State<ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends State<ProfileForm> {
  late final _first = TextEditingController(text: widget.profile.firstName);
  late final _last = TextEditingController(text: widget.profile.lastName);

  @override
  void didUpdateWidget(ProfileForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Names filled in from outside (e.g. from Google).
    if (widget.profile.firstName != _first.text) {
      _first.text = widget.profile.firstName;
    }
    if (widget.profile.lastName != _last.text) {
      _last.text = widget.profile.lastName;
    }
  }

  @override
  void dispose() {
    _first.dispose();
    _last.dispose();
    super.dispose();
  }

  Future<void> _changeAvatar() async {
    final updated = await showAvatarSheet(
      context: context,
      profile: widget.profile,
      services: widget.services,
    );
    if (updated != null && mounted) widget.onChanged(updated);
  }

  /// A tinted rounded field (the theme's), with [hint].
  InputDecoration _field(String hint) => InputDecoration(hintText: hint);

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(fontSize: 18, color: KairosColors.textPrimary);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showAvatar) ...[
          Center(
            child: EditableAvatar(
              profile: widget.profile,
              onTap: _changeAvatar,
            ),
          ),
          const SizedBox(height: 28),
        ],
        TextField(
          key: ProfileForm.firstNameKey,
          controller: _first,
          autofocus: widget.autofocus,
          style: style,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          decoration: _field('First name'),
          onChanged: (value) =>
              widget.onChanged(widget.profile.copyWith(firstName: value)),
        ),
        const SizedBox(height: 12),
        TextField(
          key: ProfileForm.lastNameKey,
          controller: _last,
          style: style,
          textCapitalization: TextCapitalization.words,
          decoration: _field('Last name (optional)'),
          onChanged: (value) =>
              widget.onChanged(widget.profile.copyWith(lastName: value)),
        ),
      ],
    );
  }
}
