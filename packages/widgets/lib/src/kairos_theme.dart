import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The single light palette used across Kairos: a soft lavender-white page,
/// white cards, and royal blue as the one accent.
abstract final class KairosColors {
  /// The page behind everything.
  static const background = Color(0xFFF1F3FB);

  /// Cards, sheets and dialogs.
  static const surface = Color(0xFFFFFFFF);

  /// Pills, chips, fields and tonal buttons: a light blue tint.
  static const surfaceRaised = Color(0xFFE6EBFC);
  static const outline = Color(0xFFE0E4F2);
  static const textPrimary = Color(0xFF15172E);
  static const textSecondary = Color(0xFF5E6382);
  static const textMuted = Color(0xFFA0A4BD);

  /// Royal blue, for primary actions and the current selection.
  static const accent = Color(0xFF2F5BE6);

  /// Content on [accent].
  static const onAccent = Color(0xFFFFFFFF);

  /// Errors and destructive actions.
  static const danger = Color(0xFFD64545);

  /// Confirmations (e.g. a connected account).
  static const success = Color(0xFF2F9E5A);
}

/// The one soft, blue-tinted shadow that lifts white cards, pills and
/// round buttons off the page.
abstract final class KairosShadows {
  static const soft = [
    BoxShadow(color: Color(0x0F2F3A8F), blurRadius: 24, offset: Offset(0, 8)),
  ];
}

/// Kairos's typefaces, bundled with this package: Plus Jakarta Sans for all
/// UI text, and Excalifont for canvas text.
abstract final class KairosText {
  static const _package = 'kairos_widgets';

  /// The UI typeface, as a [ThemeData.fontFamily].
  static const family = 'packages/$_package/PlusJakartaSans';

  /// A bold heading style of [fontSize] (the date, page and section titles).
  static TextStyle heading(double fontSize, {Color? color}) => TextStyle(
    fontFamily: family,
    fontWeight: FontWeight.w700,
    fontSize: fontSize,
    color: color ?? KairosColors.textPrimary,
    height: 1.2,
    letterSpacing: -0.02 * fontSize,
  );

  /// Excalifont, the hand-drawn face of text on the Daily Note canvas.
  static TextStyle hand(double fontSize, {Color? color}) => TextStyle(
    fontFamily: 'Excalifont',
    package: _package,
    fontSize: fontSize,
    color: color ?? KairosColors.textPrimary,
    height: 1.25,
  );

  /// Adds the bundled fonts' licenses to the app's license page. Call once at
  /// startup.
  static void registerLicenses() {
    LicenseRegistry.addLicense(() async* {
      final text = await rootBundle.loadString(
        'packages/$_package/fonts/PlusJakartaSans-OFL.txt',
      );
      yield LicenseEntryWithLineBreaks(['Plus Jakarta Sans'], text);
    });
    LicenseRegistry.addLicense(() async* {
      final text = await rootBundle.loadString(
        'packages/$_package/fonts/Excalifont-OFL.txt',
      );
      yield LicenseEntryWithLineBreaks(['Excalifont'], text);
    });
  }
}

/// Dark status and navigation bar icons over the light page.
const kairosSystemOverlay = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: Brightness.dark,
  statusBarBrightness: Brightness.light,
  systemNavigationBarColor: KairosColors.background,
  systemNavigationBarIconBrightness: Brightness.dark,
);

/// Builds the one Kairos theme. There are no light/dark variants.
ThemeData buildKairosTheme() {
  const scheme = ColorScheme.light(
    surface: KairosColors.background,
    onSurface: KairosColors.textPrimary,
    onSurfaceVariant: KairosColors.textSecondary,
    surfaceContainerLowest: KairosColors.surface,
    surfaceContainerLow: KairosColors.surface,
    surfaceContainer: KairosColors.surface,
    surfaceContainerHigh: KairosColors.surface,
    surfaceContainerHighest: KairosColors.surfaceRaised,
    primary: KairosColors.accent,
    onPrimary: KairosColors.onAccent,
    primaryContainer: KairosColors.surfaceRaised,
    onPrimaryContainer: KairosColors.accent,
    secondary: KairosColors.textSecondary,
    onSecondary: KairosColors.surface,
    secondaryContainer: KairosColors.surfaceRaised,
    onSecondaryContainer: KairosColors.accent,
    error: KairosColors.danger,
    outline: KairosColors.outline,
    outlineVariant: KairosColors.outline,
  );

  final fieldBorder = OutlineInputBorder(
    borderRadius: BorderRadius.circular(18),
    borderSide: BorderSide.none,
  );
  const pill = StadiumBorder();
  const sheetShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
  );

  final theme = ThemeData(
    colorScheme: scheme,
    fontFamily: KairosText.family,
    scaffoldBackgroundColor: KairosColors.background,
    // Back buttons are white circles, like the other round buttons.
    actionIconTheme: ActionIconThemeData(
      backButtonIconBuilder: (_) => const _RoundBackIcon(),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: KairosColors.background,
      foregroundColor: KairosColors.textPrimary,
      surfaceTintColor: Colors.transparent,
      systemOverlayStyle: kairosSystemOverlay,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: KairosColors.surfaceRaised,
      hintStyle: const TextStyle(color: KairosColors.textMuted),
      contentPadding: const EdgeInsets.all(16),
      border: fieldBorder,
      enabledBorder: fieldBorder,
      focusedBorder: fieldBorder.copyWith(
        borderSide: const BorderSide(color: KairosColors.accent, width: 1.5),
      ),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: KairosColors.accent,
      selectionColor: KairosColors.accent.withValues(alpha: 0.2),
      selectionHandleColor: KairosColors.accent,
    ),
    dividerTheme: const DividerThemeData(
      color: KairosColors.outline,
      thickness: 1,
      space: 1,
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: KairosColors.textSecondary,
        disabledForegroundColor: KairosColors.textMuted,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: KairosColors.accent,
        disabledForegroundColor: KairosColors.textMuted,
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: pill,
        textStyle: const TextStyle(
          fontFamily: KairosText.family,
          fontWeight: FontWeight.w600,
          fontSize: 16,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: pill,
        textStyle: const TextStyle(
          fontFamily: KairosText.family,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: KairosColors.accent,
      foregroundColor: KairosColors.onAccent,
      shape: CircleBorder(),
      elevation: 4,
      highlightElevation: 6,
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: KairosColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: sheetShape,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: KairosColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: KairosColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {TargetPlatform.android: _SoftPageTransitionsBuilder()},
    ),
  );
  return theme.copyWith(textTheme: _kairosTextTheme(theme.textTheme));
}

/// Material's type scale tuned for Plus Jakarta Sans: bold, slightly tight
/// headlines; semibold titles; and none of Roboto's extra letter spacing.
TextTheme _kairosTextTheme(TextTheme base) {
  TextStyle? headline(TextStyle? style) =>
      style?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.4);
  TextStyle? title(TextStyle? style) =>
      style?.copyWith(fontWeight: FontWeight.w600, letterSpacing: 0);
  TextStyle? body(TextStyle? style) => style?.copyWith(letterSpacing: 0);
  return base.copyWith(
    displayLarge: headline(base.displayLarge),
    displayMedium: headline(base.displayMedium),
    displaySmall: headline(base.displaySmall),
    headlineLarge: headline(base.headlineLarge),
    headlineMedium: headline(base.headlineMedium),
    headlineSmall: headline(base.headlineSmall),
    titleLarge: title(base.titleLarge),
    titleMedium: title(base.titleMedium),
    titleSmall: title(base.titleSmall),
    bodyLarge: body(base.bodyLarge),
    bodyMedium: body(base.bodyMedium),
    bodySmall: body(base.bodySmall),
    labelLarge: body(base.labelLarge),
    labelMedium: body(base.labelMedium),
    labelSmall: body(base.labelSmall),
  );
}

/// The back arrow in a white circle. (No shadow: the button's bounds
/// would clip it into a square.)
class _RoundBackIcon extends StatelessWidget {
  const _RoundBackIcon();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        color: KairosColors.surface,
        shape: BoxShape.circle,
      ),
      child: SizedBox.square(
        dimension: 40,
        child: Icon(
          Icons.arrow_back_rounded,
          size: 22,
          color: KairosColors.textPrimary,
        ),
      ),
    );
  }
}

/// Pages fade in while rising slightly, and the page beneath dims a little:
/// a quiet change of view rather than a sweep across the screen.
class _SoftPageTransitionsBuilder extends PageTransitionsBuilder {
  const _SoftPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final incoming = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    final outgoing = CurvedAnimation(
      parent: secondaryAnimation,
      curve: Curves.easeOutCubic,
    );
    return FadeTransition(
      opacity: Tween(begin: 1.0, end: 0.85).animate(outgoing),
      child: FadeTransition(
        opacity: incoming,
        child: SlideTransition(
          position: Tween(
            begin: const Offset(0, 0.04),
            end: Offset.zero,
          ).animate(incoming),
          child: child,
        ),
      ),
    );
  }
}
