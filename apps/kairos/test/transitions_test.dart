import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kairos/main.dart';
import 'package:kairos/src/day_header.dart';
import 'package:kairos/src/profile/profile_avatar.dart';
import 'package:kairos/src/profile/profile_page.dart';
import 'package:kairos_agenda_ui/kairos_agenda_ui.dart';
import 'package:kairos_canvas/kairos_canvas.dart';
import 'package:kairos_core/kairos_core.dart';
import 'package:kairos_widgets/kairos_widgets.dart';

DateTime fixedNow() => DateTime(2026, 9, 14, 9, 30);

Future<void> pumpApp(WidgetTester tester) async {
  // A phone-sized screen, like the Redmi's.
  tester.view
    ..devicePixelRatio = 2.6
    ..physicalSize = const Size(1080, 2340);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    const KairosApp(
      now: fixedNow,
      profile: Profile(firstName: 'Asha', onboarded: true),
    ),
  );
  await tester.pumpAndSettle();
}

/// The route showing [page].
ModalRoute<dynamic> routeOf(WidgetTester tester, Finder page) =>
    ModalRoute.of(tester.element(page))!;

/// How opaque [what] currently is, through every fade above it.
double opacityOf(WidgetTester tester, Finder what) {
  var opacity = 1.0;
  for (final fade in tester.widgetList<FadeTransition>(
    find.ancestor(of: what, matching: find.byType(FadeTransition)),
  )) {
    opacity *= fade.opacity.value;
  }
  return opacity;
}

void main() {
  testWidgets('the Agenda page grows out of its card, and shrinks back', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.byTooltip(AgendaSection.expandTooltip));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));

    final page = find.byType(AgendaPage);
    expect(routeOf(tester, page), isA<ExpandPageRoute<void>>());
    // Early on, the page is still fading in over the growing card.
    expect(opacityOf(tester, page), lessThan(1));

    await tester.pumpAndSettle();
    expect(opacityOf(tester, page), 1);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(page, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the full-screen Daily Note grows out of its card; its bars '
      'arrive after it', (tester) async {
    await pumpApp(tester);
    await tester.ensureVisible(find.byType(DailyNoteSection));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(DailyNoteSection.expandTooltip));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    final page = find.byType(DailyNotePage);
    expect(routeOf(tester, page), isA<ExpandPageRoute<void>>());
    final menu = find.descendant(
      of: page,
      matching: find.byTooltip(DailyNoteEditor.menuTooltip),
    );
    expect(opacityOf(tester, menu), lessThan(1)); // Still on its way in.

    await tester.pumpAndSettle();
    expect(opacityOf(tester, menu), 1);
  });

  testWidgets('the profile slides in from the left as the picture flies up '
      'from the home page, and flies back', (tester) async {
    await pumpApp(tester);
    // Including the home page's, hidden once the profile covers it.
    final heroes = find.byWidgetPredicate(
      (widget) => widget is Hero && widget.tag == profileHeroTag,
      skipOffstage: false,
    );
    expect(heroes, findsOneWidget); // The profile button's.

    await tester.tap(find.byTooltip(DayHeader.profileTooltip));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));

    final page = find.byType(ProfilePage);
    expect(routeOf(tester, page), isA<SlideFromLeftRoute<void>>());
    // The parts come in one after another: a later one is fainter.
    final account = find.text('ACCOUNT');
    final name = find.text('Asha').first;
    expect(opacityOf(tester, account), lessThan(opacityOf(tester, name)));

    await tester.pumpAndSettle();
    // Both pictures are tagged alike, so the picture flew between them.
    expect(heroes, findsNWidgets(2));
    expect(opacityOf(tester, account), 1);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(page, findsNothing);
    expect(tester.takeException(), isNull);
  });
}
