import 'package:flutter/material.dart';
import 'package:kairos_core/kairos_core.dart';
import 'package:kairos_widgets/kairos_widgets.dart';

import '../sync/sync_controller.dart';
import 'account_services.dart';
import 'profile_avatar.dart';
import 'profile_form.dart';

/// The profile, opened from the home page: picture and name, the Google
/// account, sync, preferences, about, and logging out. Every change is reported
/// through [onChanged] as it happens.
class ProfilePage extends StatefulWidget {
  const ProfilePage({
    super.key,
    required this.profile,
    required this.services,
    required this.onChanged,
    required this.onLogOut,
    this.sync,
  });

  final Profile profile;
  final AccountServices services;
  final ValueChanged<Profile> onChanged;

  /// Called once the user confirms logging out.
  final VoidCallback onLogOut;

  /// Sync with the user's other devices; without it, no Sync section.
  final SyncController? sync;

  static const signInText = 'Sign in with Google';
  static const disconnectText = 'Disconnect Google account';
  static const logOutText = 'Log out';
  static const allowText = 'Allow';
  static const licencesText = 'Open-source licences';
  static const syncText = 'Sync with Google Drive';
  static const syncNowText = 'Sync now';
  static const allowDriveText = 'Allow access';

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  late Profile _profile = widget.profile;
  bool _busy = false;
  String? _error;
  bool? _notifications;

  @override
  void initState() {
    super.initState();
    _checkNotifications();
  }

  Future<void> _checkNotifications() async {
    final enabled = await widget.services.notificationsEnabled();
    if (mounted) setState(() => _notifications = enabled);
  }

  void _update(Profile profile) {
    setState(() => _profile = profile);
    widget.onChanged(profile);
  }

  Future<void> _changePicture() async {
    final updated = await showAvatarSheet(
      context: context,
      profile: _profile,
      services: widget.services,
    );
    if (updated != null && mounted) _update(updated);
  }

  Future<void> _signIn() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final account = await widget.services.signIn();
      if (account != null && mounted) {
        final (first, last) = account.names;
        _update(
          _profile.copyWith(
            email: account.email,
            firstName: _profile.firstName.isEmpty ? first : null,
            lastName: _profile.lastName.isEmpty ? last : null,
          ),
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirm({
    required String title,
    required String message,
    required String action,
  }) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _disconnect() async {
    final confirmed = await _confirm(
      title: 'Disconnect Google account?',
      message:
          'Kairos forgets ${_profile.email}. Your name, agenda, and notes '
          'stay on this phone.',
      action: 'Disconnect',
    );
    if (!confirmed) return;
    await widget.sync?.disable();
    await widget.services.signOut();
    if (mounted) _update(_profile.copyWith(clearEmail: true));
  }

  Future<void> _logOut() async {
    final confirmed = await _confirm(
      title: 'Log out of Kairos?',
      message:
          'Your profile is cleared and Kairos returns to its welcome '
          'screens. Your agenda and notes stay on this phone.',
      action: ProfilePage.logOutText,
    );
    if (!confirmed) return;
    await widget.services.signOut();
    widget.onLogOut();
  }

  Future<void> _allowNotifications() async {
    await widget.services.requestNotifications();
    await _checkNotifications();
  }

  @override
  Widget build(BuildContext context) {
    final email = _profile.email;
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: KairosColors.background,
      appBar: AppBar(
        backgroundColor: KairosColors.background,
        scrolledUnderElevation: 0,
        title: const Text('Profile'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
        children: [
          // Who: picture, name, and account at a glance.
          Center(
            // Flies here from the home page's profile button.
            child: EditableAvatar(
              profile: _profile,
              onTap: _changePicture,
              heroTag: profileHeroTag,
            ),
          ),
          const SizedBox(height: 14),
          // The rest arrives one part after another.
          RouteStagger(
            index: 0,
            child: Column(
              children: [
                Text(
                  _profile.name.isEmpty ? 'Your name' : _profile.name,
                  textAlign: TextAlign.center,
                  style: KairosText.heading(26),
                ),
                const SizedBox(height: 4),
                Text(
                  email ?? 'Using Kairos without an account',
                  textAlign: TextAlign.center,
                  style: textTheme.bodyMedium?.copyWith(
                    color: KairosColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: _changePicture,
                  icon: const Icon(Icons.face_outlined, size: 18),
                  label: const Text('Change picture'),
                ),
              ],
            ),
          ),
          _Section(
            index: 1,
            title: 'Name',
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: ProfileForm(
                profile: _profile,
                services: widget.services,
                showAvatar: false,
                onChanged: _update,
              ),
            ),
          ),
          _Section(
            index: 2,
            title: 'Account',
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      _IconBubble(
                        email == null
                            ? Icons.person_outline
                            : Icons.mail_outline,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              email ?? 'No account',
                              style: textTheme.titleMedium,
                            ),
                            Text(
                              email == null
                                  ? 'Kairos works fully without one.'
                                  : 'Signed in with Google',
                              style: textTheme.bodySmall?.copyWith(
                                color: KairosColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  OutlinedButton(
                    onPressed: _busy
                        ? null
                        : email == null
                        ? _signIn
                        : _disconnect,
                    style: OutlinedButton.styleFrom(
                      backgroundColor: KairosColors.surfaceRaised,
                      foregroundColor: KairosColors.accent,
                      side: BorderSide.none,
                      minimumSize: const Size.fromHeight(48),
                    ),
                    child: _busy
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(
                            email == null
                                ? ProfilePage.signInText
                                : ProfilePage.disconnectText,
                          ),
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(
                        _error!,
                        style: const TextStyle(color: KairosColors.danger),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (widget.sync case final sync?)
            _Section(
              index: 3,
              title: 'Sync',
              child: _SyncSettings(sync: sync, signedIn: email != null),
            ),
          _Section(
            index: 4,
            title: 'Preferences',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                  child: Text('Time format', style: textTheme.titleSmall),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                  child: SegmentedButton<bool?>(
                    showSelectedIcon: false,
                    style: SegmentedButton.styleFrom(
                      backgroundColor: KairosColors.surfaceRaised,
                      selectedBackgroundColor: KairosColors.accent,
                      selectedForegroundColor: KairosColors.onAccent,
                      foregroundColor: KairosColors.textPrimary,
                      side: const BorderSide(color: KairosColors.surface),
                      textStyle: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    segments: const [
                      ButtonSegment(value: null, label: Text('Phone')),
                      ButtonSegment(value: false, label: Text('12-hour')),
                      ButtonSegment(value: true, label: Text('24-hour')),
                    ],
                    selected: {_profile.use24HourTime},
                    onSelectionChanged: (choice) => _update(
                      choice.single == null
                          ? _profile.copyWith(clearTimeFormat: true)
                          : _profile.copyWith(use24HourTime: choice.single),
                    ),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const _IconBubble(Icons.notifications_outlined),
                  title: const Text('Reminder notifications'),
                  subtitle: Text(
                    _notifications == true
                        ? 'Allowed'
                        : 'Needed for agenda alarms',
                  ),
                  trailing: _notifications == false
                      ? TextButton(
                          onPressed: _allowNotifications,
                          child: const Text(ProfilePage.allowText),
                        )
                      : null,
                ),
              ],
            ),
          ),
          _Section(
            index: 5,
            title: 'About',
            child: Column(
              children: [
                const ListTile(
                  leading: _IconBubble(Icons.lock_outline),
                  title: Text('Private by design'),
                  subtitle: Text(
                    'Your agenda, notes, and profile are kept on this phone.',
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const _IconBubble(Icons.description_outlined),
                  title: const Text(ProfilePage.licencesText),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => showLicensePage(
                    context: context,
                    applicationName: 'Kairos',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),
          RouteStagger(
            index: 6,
            child: OutlinedButton.icon(
              onPressed: _logOut,
              icon: const Icon(Icons.logout),
              label: const Text(ProfilePage.logOutText),
              style: OutlinedButton.styleFrom(
                backgroundColor: KairosColors.danger.withValues(alpha: 0.08),
                foregroundColor: KairosColors.danger,
                side: BorderSide.none,
                minimumSize: const Size.fromHeight(52),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The Sync section: the switch with what sync is doing (or what went
/// wrong), and buttons to sync now or allow Drive access again.
class _SyncSettings extends StatelessWidget {
  const _SyncSettings({required this.sync, required this.signedIn});

  final SyncController sync;

  /// Sync goes through the Google account, so it needs one.
  final bool signedIn;

  String _status(BuildContext context) {
    if (!signedIn) return 'Sign in with Google to sync your devices.';
    if (sync.syncing) return 'Syncing…';
    if (sync.error case final error?) return error;
    if (!sync.enabled) {
      return 'Keeps your days in step across your devices, through your own '
          'Google Drive.';
    }
    final last = sync.lastSyncedAt;
    return last == null
        ? 'Not synced yet'
        : 'Last synced ${_ago(context, last, DateTime.now())}';
  }

  /// [time] said relative to [now]: "just now", "5 min ago", "at 9:30", or
  /// a date.
  static String _ago(BuildContext context, DateTime time, DateTime now) {
    final since = now.difference(time);
    if (since.inMinutes < 1) return 'just now';
    if (since.inMinutes < 60) return '${since.inMinutes} min ago';
    final localizations = MaterialLocalizations.of(context);
    if (DateUtils.isSameDay(time, now)) {
      final clock = localizations.formatTimeOfDay(
        TimeOfDay.fromDateTime(time),
        alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
      );
      return 'today at $clock';
    }
    return 'on ${localizations.formatShortMonthDay(time)}';
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: sync,
    builder: (context, _) {
      final failed = signedIn && !sync.syncing && sync.error != null;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile(
            secondary: const _IconBubble(Icons.sync),
            title: const Text(ProfilePage.syncText),
            subtitle: Text(
              _status(context),
              style: failed
                  ? const TextStyle(color: KairosColors.danger)
                  : null,
            ),
            value: signedIn && sync.enabled,
            onChanged: signedIn
                ? (on) => on ? sync.enable() : sync.disable()
                : null,
          ),
          if (signedIn && sync.enabled) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: sync.needsPermission
                    ? TextButton.icon(
                        onPressed: sync.enable,
                        icon: const Icon(Icons.lock_open, size: 18),
                        label: const Text(ProfilePage.allowDriveText),
                      )
                    : TextButton.icon(
                        onPressed: sync.syncing ? null : sync.syncNow,
                        icon: const Icon(Icons.sync, size: 18),
                        label: const Text(ProfilePage.syncNowText),
                      ),
              ),
            ),
          ],
        ],
      );
    },
  );
}

/// A settings icon in a tinted circle, like the section-card icons.
class _IconBubble extends StatelessWidget {
  const _IconBubble(this.icon);

  final IconData icon;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: KairosColors.surfaceRaised,
      shape: BoxShape.circle,
    ),
    child: Padding(
      padding: const EdgeInsets.all(8),
      child: Icon(icon, size: 20, color: KairosColors.accent),
    ),
  );
}

/// A titled group of settings on a soft white card.
class _Section extends StatelessWidget {
  const _Section({
    required this.index,
    required this.title,
    required this.child,
  });

  /// Its place in the page's arrival order (see [RouteStagger]).
  final int index;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      RouteStagger(index: index, child: _card(context));

  Widget _card(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            title.toUpperCase(),
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: KairosColors.textSecondary,
              fontWeight: FontWeight.w600,
              letterSpacing: 1,
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            boxShadow: KairosShadows.soft,
          ),
          child: Material(
            color: KairosColors.surface,
            borderRadius: BorderRadius.circular(24),
            clipBehavior: Clip.antiAlias,
            child: child,
          ),
        ),
      ],
    ),
  );
}
