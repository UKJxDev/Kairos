import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:kairos_agenda_ui/kairos_agenda_ui.dart';
import 'package:kairos_core/kairos_core.dart';
import 'package:kairos_persistence/kairos_persistence.dart';
import 'package:kairos_platform_integrations/kairos_platform_integrations.dart';
import 'package:kairos_widgets/kairos_widgets.dart';

import 'src/daily_view.dart';
import 'src/profile/account_services.dart';
import 'src/profile/onboarding.dart';
import 'src/profile/profile_page.dart';
import 'src/sync/app_sync_backend.dart';
import 'src/sync/sync_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  KairosText.registerLicenses();
  SystemChrome.setSystemUIOverlayStyle(kairosSystemOverlay);

  // The app's services: the local database, the phone's notifications,
  // photos, and location.
  final photos = PhotoFiles();
  final database = KairosDatabase.open();
  final reminders = await LocalReminderScheduler.initialize();
  final agenda = AgendaService(
    store: DriftAgendaStore(database),
    reminders: reminders,
    deletePhotoFile: photos.delete,
  );
  final canvasImages = PhotoFiles(folderName: 'canvas_images');
  // Re-register existing alarms, so they use the current alarm channel.
  await agenda.rescheduleAlarms();
  final attachments = AgendaAttachments(
    pickPhoto: (source) =>
        photos.pick(fromCamera: source == PhotoSource.camera),
    currentPosition: currentPosition,
    addressAt: addressAt,
    findPlace: findPlace,
    savedPlaces: DriftSavedPlaceStore(database),
    discardPhoto: photos.delete,
  );

  final profiles = DriftProfileStore(database);
  final profilePhotos = PhotoFiles(folderName: 'profile');
  final google = GoogleAccounts();
  final account = AccountServices(
    signIn: google.signIn,
    signOut: google.signOut,
    requestNotifications: reminders.requestPermission,
    notificationsEnabled: reminders.areEnabled,
    pickPhoto: profilePhotos.pick,
    deletePhoto: profilePhotos.delete,
  );

  // Sync with the user's other devices through their Google Drive, when
  // they've turned it on. Items changed by sync get their alarms updated.
  final sync = SyncController(
    AppSyncBackend(database, google, await appFilesFolder()),
  );
  sync.applied.listen((applied) => agenda.refreshAlarms(applied.itemIds));
  await sync.start();

  runApp(
    KairosApp(
      agenda: agenda,
      attachments: attachments,
      notes: DriftDailyNoteStore(database),
      pickImage: () => canvasImages.pick(fromCamera: false),
      profile: await profiles.load(),
      profiles: profiles,
      account: account,
      sync: sync,
    ),
  );
}

/// The app. Opens on onboarding until it's done (and the profile saved),
/// then on the Daily View.
class KairosApp extends StatefulWidget {
  const KairosApp({
    super.key,
    this.now = DateTime.now,
    this.agenda,
    this.attachments,
    this.notes,
    this.pickImage,
    this.profile = const Profile(onboarded: true),
    this.profiles,
    this.account,
    this.sync,
  });

  /// Source of the current time, so tests can fix "today".
  final DateTime Function() now;

  /// The Agenda's service. Without one (e.g. in tests), items are kept in
  /// memory and no alarms are scheduled.
  final AgendaService? agenda;

  /// Device features for agenda items. Without them, photo and current
  /// location are unavailable, and saved places are kept in memory.
  final AgendaAttachments? attachments;

  /// Where Daily Notes are kept. Without it (e.g. in tests), they're kept in
  /// memory.
  final DailyNoteStore? notes;

  /// Picks an image for the Daily Note canvas.
  final Future<String?> Function()? pickImage;

  /// The profile at launch. By default (e.g. in tests) onboarding is
  /// already done.
  final Profile profile;

  /// Where profile changes are saved; without it, they're kept in memory.
  final ProfileStore? profiles;

  /// Google sign-in, notifications, and photos for onboarding and the
  /// profile. Without them, sign-in is unavailable.
  final AccountServices? account;

  /// Sync with the user's other devices; without it (e.g. in tests), the
  /// profile has no sync settings.
  final SyncController? sync;

  @override
  State<KairosApp> createState() => _KairosAppState();
}

class _KairosAppState extends State<KairosApp> {
  late Profile _profile = widget.profile;
  final _navigator = GlobalKey<NavigatorState>();

  AccountServices get _account => widget.account ?? AccountServices.none;
  StreamSubscription<AppliedSync>? _synced;

  @override
  void initState() {
    super.initState();
    // A profile changed on another device shows here too.
    _synced = widget.sync?.applied.listen((applied) async {
      final profiles = widget.profiles;
      if (!applied.profile || profiles == null) return;
      final profile = await profiles.load();
      if (mounted) setState(() => _profile = profile);
    });
  }

  @override
  void dispose() {
    _synced?.cancel();
    super.dispose();
  }

  void _save(Profile profile) {
    setState(() => _profile = profile);
    widget.profiles?.save(profile);
  }

  /// Opens the profile, sliding in from the profile button's side while
  /// the picture flies up from it.
  void _openProfile() => _navigator.currentState!.push(
    SlideFromLeftRoute<void>(
      builder: (_) => ProfilePage(
        profile: _profile,
        services: _account,
        onChanged: _save,
        onLogOut: _logOut,
        sync: widget.sync,
      ),
    ),
  );

  /// Back to the welcome screens with a fresh profile; the agenda and notes
  /// stay.
  void _logOut() {
    // Stop syncing first, so the cleared profile stays on this phone.
    widget.sync?.disable();
    final photo = _profile.photoPath;
    if (photo != null) _account.deletePhoto(photo);
    _navigator.currentState!.popUntil((route) => route.isFirst);
    _save(const Profile());
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigator,
      title: 'Kairos',
      theme: buildKairosTheme(),
      debugShowCheckedModeBanner: false,
      // The profile's time format, unless it follows the phone.
      builder: (context, child) {
        final use24Hour = _profile.use24HourTime;
        if (use24Hour == null) return child!;
        return MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(alwaysUse24HourFormat: use24Hour),
          child: child!,
        );
      },
      // Fades between onboarding and the day.
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 350),
        child: _profile.onboarded
            ? DailyView(
                now: widget.now,
                agenda: widget.agenda,
                notes: widget.notes,
                pickImage: widget.pickImage,
                attachments: widget.attachments ?? AgendaAttachments.none,
                profile: _profile,
                onOpenProfile: _openProfile,
              )
            : Onboarding(services: _account, initial: _profile, onDone: _save),
      ),
    );
  }
}
