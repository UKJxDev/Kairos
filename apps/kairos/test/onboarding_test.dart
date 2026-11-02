import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kairos/main.dart';
import 'package:kairos/src/daily_view.dart';
import 'package:kairos/src/day_header.dart';
import 'package:kairos/src/profile/account_services.dart';
import 'package:kairos/src/profile/avatars.dart';
import 'package:kairos/src/profile/onboarding.dart';
import 'package:kairos/src/profile/profile_avatar.dart';
import 'package:kairos/src/profile/profile_form.dart';
import 'package:kairos/src/profile/profile_page.dart';
import 'package:kairos_core/kairos_core.dart';

DateTime fixedNow() => DateTime(2026, 9, 14, 9, 30);

/// The app on an in-memory profile store, with fake sign-in and photos.
class Harness {
  Harness({Profile profile = const Profile()})
    : store = InMemoryProfileStore(profile),
      initial = profile;

  final InMemoryProfileStore store;
  final Profile initial;
  var notificationRequests = 0;
  var notificationsAllowed = false;
  var signOuts = 0;
  SignedInAccount? account = const SignedInAccount(
    email: 'asha.rao@gmail.com',
    displayName: 'Asha Rao',
  );
  Object? signInError;
  String? nextPhoto = '/profile/new.jpg';
  final deleted = <String>[];

  late final services = AccountServices(
    signIn: () async {
      if (signInError != null) throw signInError!;
      return account;
    },
    signOut: () async => signOuts++,
    requestNotifications: () async {
      notificationRequests++;
      notificationsAllowed = true;
    },
    notificationsEnabled: () async => notificationsAllowed,
    pickPhoto: ({required fromCamera}) async => nextPhoto,
    deletePhoto: (path) async => deleted.add(path),
  );

  Future<void> pump(WidgetTester tester) async {
    // A phone-sized screen, like the Redmi's.
    tester.view
      ..devicePixelRatio = 2.6
      ..physicalSize = const Size(1080, 2340);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      KairosApp(
        now: fixedNow,
        profile: initial,
        profiles: store,
        account: services,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<Profile> saved() => store.load();
}

final continueButton = find.byKey(Onboarding.continueKey);
final googleButton = find.byKey(Onboarding.googleKey);

bool enabled(WidgetTester tester) =>
    tester.widget<FilledButton>(continueButton).onPressed != null;

Future<void> next(WidgetTester tester) async {
  await tester.tap(continueButton);
  await tester.pumpAndSettle();
}

/// Goes from the welcome to the email step.
Future<void> toEmail(WidgetTester tester) async {
  await next(tester);
  await next(tester);
}

void main() {
  testWidgets('first launch: welcome, reminders, then email', (tester) async {
    final app = Harness();
    await app.pump(tester);

    expect(find.text(Onboarding.welcomeTitle), findsOneWidget);
    expect(find.text('Your thoughts stay yours.'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget); // The illustration.
    expect(find.byType(DailyView), findsNothing);

    await next(tester);
    expect(find.text(Onboarding.remindersTitle), findsOneWidget);
    expect(app.notificationRequests, 0);

    await next(tester);
    expect(app.notificationRequests, 1); // Asked when continuing.
    expect(find.text(Onboarding.emailTitle), findsOneWidget);
    expect(enabled(tester), isFalse); // Until signed in.
  });

  testWidgets('signing in with Google fills in the email and name', (
    tester,
  ) async {
    final app = Harness();
    await app.pump(tester);
    await toEmail(tester);

    await tester.tap(googleButton);
    await tester.pumpAndSettle();
    expect(find.text('asha.rao@gmail.com'), findsOneWidget);
    expect(enabled(tester), isTrue);

    await next(tester);
    expect(find.text(Onboarding.profileTitle), findsOneWidget);
    String field(Key key) =>
        tester.widget<TextField>(find.byKey(key)).controller!.text;
    expect(field(ProfileForm.firstNameKey), 'Asha');
    expect(field(ProfileForm.lastNameKey), 'Rao');

    await next(tester); // Done.
    expect(find.byType(DailyView), findsOneWidget);
    final saved = await app.saved();
    expect(saved.onboarded, isTrue);
    expect(saved.email, 'asha.rao@gmail.com');
    expect(saved.name, 'Asha Rao');
  });

  testWidgets('one can carry on without an account, but needs a name', (
    tester,
  ) async {
    final app = Harness();
    await app.pump(tester);
    await toEmail(tester);

    await tester.tap(find.text(Onboarding.skipText));
    await tester.pumpAndSettle();
    expect(find.text(Onboarding.profileTitle), findsOneWidget);
    expect(enabled(tester), isFalse);

    await tester.enterText(find.byKey(ProfileForm.firstNameKey), 'Ujjwal');
    await tester.pump();
    expect(enabled(tester), isTrue);
    await next(tester);

    expect(find.byType(DailyView), findsOneWidget);
    final saved = await app.saved();
    expect(saved.signedIn, isFalse);
    expect(saved.firstName, 'Ujjwal');
    expect(saved.onboarded, isTrue);
  });

  testWidgets('a cancelled sign-in changes nothing; a failure says why', (
    tester,
  ) async {
    final app = Harness()..account = null;
    await app.pump(tester);
    await toEmail(tester);

    await tester.tap(googleButton);
    await tester.pumpAndSettle();
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(enabled(tester), isFalse);

    app.signInError = 'No connection.';
    await tester.tap(googleButton);
    await tester.pumpAndSettle();
    expect(find.text('No connection.'), findsOneWidget);
  });

  testWidgets('Android Back steps back through onboarding', (tester) async {
    final app = Harness();
    await app.pump(tester);
    await toEmail(tester);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text(Onboarding.remindersTitle), findsOneWidget);
  });

  testWidgets('the avatar can use initials on a colour, or a photo', (
    tester,
  ) async {
    final app = Harness();
    await app.pump(tester);
    await toEmail(tester);
    await tester.tap(find.text(Onboarding.skipText));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(ProfileForm.firstNameKey), 'Asha');
    await tester.pump();

    await tester.tap(find.byTooltip(EditableAvatar.tooltip));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(avatarColorKey(3)));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<ProfileAvatar>(
            find.descendant(
              of: find.byType(EditableAvatar),
              matching: find.byType(ProfileAvatar),
            ),
          )
          .profile
          .avatarColor,
      3,
    );

    await tester.tap(find.byTooltip(EditableAvatar.tooltip));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Photo'));
    await tester.pumpAndSettle();
    await next(tester);

    expect((await app.saved()).photoPath, '/profile/new.jpg');
  });

  /// The profile page's scrolling list.
  final profileList = find
      .descendant(
        of: find.byType(ProfilePage),
        matching: find.byType(Scrollable),
      )
      .first;

  Future<void> openProfile(WidgetTester tester) async {
    await tester.tap(find.byTooltip(DayHeader.profileTooltip));
    await tester.pumpAndSettle();
  }

  group('After onboarding', () {
    const onboarded = Profile(
      firstName: 'Asha',
      lastName: 'Rao',
      email: 'asha.rao@gmail.com',
      photoPath: '/profile/old.jpg',
      onboarded: true,
    );

    testWidgets('launches straight into the day, with the profile at the '
        'top left', (tester) async {
      final app = Harness(profile: onboarded);
      await app.pump(tester);

      expect(find.byType(DailyView), findsOneWidget);
      final profileButton = find.byTooltip(DayHeader.profileTooltip);
      final pill = find.byKey(DayHeader.dateButtonKey);
      expect(
        tester.getCenter(profileButton).dx,
        lessThan(tester.getTopLeft(pill).dx),
      );
      expect(
        tester.getCenter(profileButton).dy,
        closeTo(tester.getCenter(pill).dy, 4),
      );
    });

    testWidgets('the profile page edits the name and photo, saving as it '
        'goes', (tester) async {
      final app = Harness(profile: onboarded);
      await app.pump(tester);
      await tester.tap(find.byTooltip(DayHeader.profileTooltip));
      await tester.pumpAndSettle();
      expect(find.byType(ProfilePage), findsOneWidget);
      expect(find.text('asha.rao@gmail.com'), findsWidgets);

      await tester.enterText(find.byKey(ProfileForm.firstNameKey), 'Ashwini');
      await tester.pump();
      expect((await app.saved()).firstName, 'Ashwini');

      await tester.tap(find.byTooltip(EditableAvatar.tooltip));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Camera'));
      await tester.pumpAndSettle();
      expect((await app.saved()).photoPath, '/profile/new.jpg');
      expect(app.deleted, ['/profile/old.jpg']); // The replaced photo.

      await tester.pageBack();
      await tester.pumpAndSettle();
      final avatar = tester.widget<ProfileAvatar>(
        find.descendant(
          of: find.byTooltip(DayHeader.profileTooltip),
          matching: find.byType(ProfileAvatar),
        ),
      );
      expect(avatar.profile.firstName, 'Ashwini');
    });

    testWidgets('disconnecting Google asks first and keeps everything else', (
      tester,
    ) async {
      final app = Harness(profile: onboarded);
      await app.pump(tester);
      await openProfile(tester);

      await tester.tap(find.text(ProfilePage.disconnectText));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Disconnect'));
      await tester.pumpAndSettle();

      expect(app.signOuts, 1);
      final saved = await app.saved();
      expect(saved.signedIn, isFalse);
      expect(saved.name, 'Asha Rao');
      expect(find.text('No account'), findsOneWidget);

      await tester.tap(find.text(ProfilePage.signInText));
      await tester.pumpAndSettle();
      expect((await app.saved()).email, 'asha.rao@gmail.com');
    });

    testWidgets('a drawn avatar can be the picture', (tester) async {
      final app = Harness(profile: onboarded);
      await app.pump(tester);
      await openProfile(tester);

      await tester.tap(find.text('Change picture'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(avatarKey(Avatar.owl)));
      await tester.pumpAndSettle();

      final saved = await app.saved();
      expect(saved.avatar, 'owl');
      expect(saved.photoPath, isNull); // The avatar replaces the photo,
      expect(app.deleted, ['/profile/old.jpg']); // whose file goes.
      expect(find.byType(AvatarPicture), findsWidgets);
    });

    testWidgets('the time format can follow the phone or be fixed', (
      tester,
    ) async {
      final app = Harness(profile: onboarded);
      await app.pump(tester);
      await openProfile(tester);

      await tester.scrollUntilVisible(
        find.text('24-hour'),
        200,
        scrollable: profileList,
      );
      await tester.tap(find.text('24-hour'));
      await tester.pumpAndSettle();
      expect((await app.saved()).use24HourTime, isTrue);
      expect(
        MediaQuery.alwaysUse24HourFormatOf(
          tester.element(find.byType(ProfilePage)),
        ),
        isTrue,
      );

      await tester.tap(find.text('Phone'));
      await tester.pumpAndSettle();
      expect((await app.saved()).use24HourTime, isNull);
    });

    testWidgets('notifications can be allowed from the profile', (
      tester,
    ) async {
      final app = Harness(profile: onboarded);
      await app.pump(tester);
      await openProfile(tester);

      await tester.scrollUntilVisible(
        find.text(ProfilePage.allowText),
        200,
        scrollable: profileList,
      );
      await tester.ensureVisible(find.text(ProfilePage.allowText));
      await tester.pumpAndSettle();
      await tester.tap(find.text(ProfilePage.allowText));
      await tester.pumpAndSettle();

      expect(app.notificationRequests, 1);
      expect(find.text('Allowed'), findsOneWidget);
    });

    testWidgets('logging out returns to the welcome screens with a fresh '
        'profile', (tester) async {
      final app = Harness(profile: onboarded);
      await app.pump(tester);
      await openProfile(tester);

      await tester.scrollUntilVisible(
        find.text(ProfilePage.logOutText),
        200,
        scrollable: profileList,
      );
      await tester.tap(find.text(ProfilePage.logOutText));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, ProfilePage.logOutText));
      await tester.pumpAndSettle();

      expect(find.text(Onboarding.welcomeTitle), findsOneWidget);
      expect(find.byType(ProfilePage), findsNothing);
      expect(app.signOuts, 1);
      expect(app.deleted, ['/profile/old.jpg']);
      expect(await app.saved(), const Profile());
    });
  });
}
