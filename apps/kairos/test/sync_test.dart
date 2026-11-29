import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kairos/src/profile/account_services.dart';
import 'package:kairos/src/profile/profile_page.dart';
import 'package:kairos/src/sync/sync_controller.dart';
import 'package:kairos_core/kairos_core.dart';
import 'package:kairos_sync/kairos_sync.dart';

final class FakeBackend implements SyncBackend {
  bool on = false;
  DateTime? last;
  bool allow = true;
  var syncs = 0;
  var prepared = 0;
  var changedElsewhere = false;
  var checks = 0;
  Object? failure;
  AppliedSync result = AppliedSync.none;
  final changes = StreamController<void>.broadcast();

  @override
  Future<bool> enabled() async => on;

  @override
  Future<void> setEnabled(bool enabled) async => on = enabled;

  @override
  Future<DateTime?> lastSyncedAt() async => last;

  @override
  Future<void> setLastSyncedAt(DateTime time) async => last = time;

  @override
  Future<bool> requestAccess() async => allow;

  @override
  Future<void> prepareFirstSync() async => prepared++;

  @override
  Future<SyncReport> sync() async {
    syncs++;
    if (failure case final failure?) throw failure;
    return SyncReport(applied: result, devices: 1);
  }

  @override
  Future<bool> othersChanged() async {
    checks++;
    return changedElsewhere;
  }

  @override
  Stream<void> get localChanges => changes.stream;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeBackend backend;
  late SyncController sync;

  setUp(() {
    backend = FakeBackend();
    sync = SyncController(
      backend,
      settle: const Duration(milliseconds: 10),
      poll: const Duration(milliseconds: 20),
    );
  });
  tearDown(() => sync.dispose());

  group('SyncController', () {
    test('starts off and does nothing until turned on', () async {
      await sync.start();
      expect(sync.enabled, isFalse);
      expect(backend.syncs, 0);
    });

    test('syncs at start when it was left on', () async {
      backend.on = true;
      await sync.start();
      await pumpEventQueue();
      expect(backend.syncs, 1);
      expect(sync.lastSyncedAt, isNotNull);
    });

    test('turning on asks for Drive access, then syncs', () async {
      await sync.start();
      await sync.enable();
      expect(sync.enabled, isTrue);
      expect(backend.on, isTrue);
      expect(backend.syncs, 1);
      expect(sync.error, isNull);
    });

    test('refused Drive access leaves it off, saying why', () async {
      backend.allow = false;
      await sync.start();
      await sync.enable();
      expect(sync.enabled, isFalse);
      expect(sync.error, contains('Google Drive'));
      expect(backend.syncs, 0);
    });

    test(
      'a storage failure is reported, and whether access is needed',
      () async {
        await sync.start();
        backend.failure = const SyncStorageException(
          'Allow Kairos to use Google Drive to sync.',
          needsPermission: true,
        );
        await sync.enable();
        expect(sync.error, 'Allow Kairos to use Google Drive to sync.');
        expect(sync.needsPermission, isTrue);
        expect(sync.syncing, isFalse);
      },
    );

    test('a change syncs shortly after, once for a burst', () async {
      await sync.start();
      await sync.enable();
      backend.syncs = 0;
      // Past the quiet spell after the last sync.
      await Future<void>.delayed(const Duration(seconds: 2, milliseconds: 50));
      for (var i = 0; i < 3; i++) {
        backend.changes.add(null);
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(backend.syncs, 1);
    });

    test('changes do nothing while off', () async {
      await sync.start();
      backend.changes.add(null);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(backend.syncs, 0);
    });

    test('announces what a sync changed', () async {
      backend.result = const AppliedSync(itemIds: {4}, profile: true);
      final seen = <AppliedSync>[];
      sync.applied.listen(seen.add);
      await sync.start();
      await sync.enable();
      await pumpEventQueue();
      expect(seen.single.itemIds, {4});
    });

    test('only a device\'s first sync prepares for it', () async {
      await sync.start();
      await sync.enable();
      await sync.syncNow();
      expect(backend.prepared, 1);
      expect(backend.syncs, 2);
    });

    test('while on, checks for other devices\' changes and syncs when '
        'there are some', () async {
      await sync.start();
      await sync.enable();
      await Future<void>.delayed(const Duration(milliseconds: 70));
      expect(backend.checks, greaterThan(1));
      expect(backend.syncs, 1, reason: 'nothing changed elsewhere');

      backend.changedElsewhere = true;
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(backend.syncs, greaterThan(1));
    });

    test('no checking while off', () async {
      await sync.start();
      await Future<void>.delayed(const Duration(milliseconds: 70));
      expect(backend.checks, 0);
      await sync.enable();
      await sync.disable();
      final checks = backend.checks;
      await Future<void>.delayed(const Duration(milliseconds: 70));
      expect(backend.checks, checks);
    });

    test('turning off stops at once', () async {
      await sync.start();
      await sync.enable();
      await sync.disable();
      expect(sync.enabled, isFalse);
      expect(backend.on, isFalse);
      await sync.syncNow();
      expect(backend.syncs, 1);
    });
  });

  group('Profile page sync', () {
    Future<void> pumpProfile(WidgetTester tester, {String? email}) async {
      await sync.start();
      await tester.pumpWidget(
        MaterialApp(
          home: ProfilePage(
            profile: Profile(
              firstName: 'Ujjwal',
              email: email,
              onboarded: true,
            ),
            services: AccountServices.none,
            onChanged: (_) {},
            onLogOut: () {},
            sync: sync,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text(ProfilePage.syncText),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
    }

    SwitchListTile toggle(WidgetTester tester) => tester.widget(
      find.widgetWithText(SwitchListTile, ProfilePage.syncText),
    );

    testWidgets('needs a Google account', (tester) async {
      await pumpProfile(tester);
      expect(toggle(tester).onChanged, isNull);
      expect(
        find.text('Sign in with Google to sync your devices.'),
        findsOneWidget,
      );
    });

    testWidgets('turning it on syncs and says when', (tester) async {
      await pumpProfile(tester, email: 'u@gmail.com');
      await tester.tap(find.text(ProfilePage.syncText));
      await tester.pumpAndSettle();

      expect(toggle(tester).value, isTrue);
      expect(find.text('Last synced just now'), findsOneWidget);
      expect(backend.syncs, 1);

      await tester.ensureVisible(find.text(ProfilePage.syncNowText));
      await tester.tap(find.text(ProfilePage.syncNowText));
      await tester.pumpAndSettle();
      expect(backend.syncs, 2);
      await sync.disable(); // stops the periodic check
    });

    testWidgets('a failure shows, with a way to allow access again', (
      tester,
    ) async {
      backend.failure = const SyncStorageException(
        'Allow Kairos to use Google Drive to sync.',
        needsPermission: true,
      );
      await pumpProfile(tester, email: 'u@gmail.com');
      await tester.tap(find.text(ProfilePage.syncText));
      await tester.pumpAndSettle();

      expect(
        find.text('Allow Kairos to use Google Drive to sync.'),
        findsOneWidget,
      );
      backend.failure = null;
      await tester.ensureVisible(find.text(ProfilePage.allowDriveText));
      await tester.tap(find.text(ProfilePage.allowDriveText));
      await tester.pumpAndSettle();
      expect(find.text('Last synced just now'), findsOneWidget);
      await sync.disable(); // stops the periodic check
    });

    testWidgets('disconnecting Google turns sync off', (tester) async {
      await pumpProfile(tester, email: 'u@gmail.com');
      await tester.tap(find.text(ProfilePage.syncText));
      await tester.pumpAndSettle();
      expect(sync.enabled, isTrue);

      // Above the Sync section, so scroll back up to it.
      await tester.scrollUntilVisible(
        find.text(ProfilePage.disconnectText),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(ProfilePage.disconnectText));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Disconnect'));
      await tester.pumpAndSettle();
      expect(sync.enabled, isFalse);
    });
  });
}
