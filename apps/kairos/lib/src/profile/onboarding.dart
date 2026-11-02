import 'package:flutter/material.dart';
import 'package:kairos_core/kairos_core.dart';
import 'package:kairos_widgets/kairos_widgets.dart';

import 'account_services.dart';
import 'profile_form.dart';

/// Kairos's first launch: a welcome, a word about reminders (asking for
/// notifications), signing in with Google (or carrying on without an
/// account), and setting up the profile. Calls [onDone] with the finished,
/// onboarded profile.
class Onboarding extends StatefulWidget {
  const Onboarding({
    super.key,
    required this.services,
    required this.onDone,
    this.initial = const Profile(),
  });

  final AccountServices services;
  final ValueChanged<Profile> onDone;
  final Profile initial;

  static const continueKey = ValueKey('onboarding-continue');
  static const googleKey = ValueKey('onboarding-google');
  static const skipText = 'Continue without an account';
  static const welcomeTitle = 'Make space for what matters.';
  static const remindersTitle = 'Stay on top of your day';
  static const emailTitle = 'Your email';
  static const profileTitle = 'Set up your profile';

  @override
  State<Onboarding> createState() => _OnboardingState();
}

class _OnboardingState extends State<Onboarding> {
  static const _steps = 4;
  int _step = 0;
  late Profile _profile = widget.initial;
  bool _signingIn = false;
  String? _signInError;

  void _next() => setState(() => _step++);

  Future<void> _allowReminders() async {
    await widget.services.requestNotifications();
    if (mounted) _next();
  }

  Future<void> _signIn() async {
    setState(() {
      _signingIn = true;
      _signInError = null;
    });
    try {
      final account = await widget.services.signIn();
      if (!mounted || account == null) return;
      final (first, last) = account.names;
      setState(() {
        _profile = _profile.copyWith(
          email: account.email,
          // Keep anything already typed.
          firstName: _profile.firstName.isEmpty ? first : null,
          lastName: _profile.lastName.isEmpty ? last : null,
        );
      });
    } catch (error) {
      if (mounted) setState(() => _signInError = error.toString());
    } finally {
      if (mounted) setState(() => _signingIn = false);
    }
  }

  void _finish() => widget.onDone(_profile.copyWith(onboarded: true));

  @override
  Widget build(BuildContext context) {
    // Android's Back steps back through onboarding.
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _step--);
      },
      child: Scaffold(
        backgroundColor: KairosColors.background,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
            child: Column(
              children: [
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 320),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    // Each step fades in, drifting a little from the right.
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                        position: Tween(
                          begin: const Offset(0.06, 0),
                          end: Offset.zero,
                        ).animate(animation),
                        child: child,
                      ),
                    ),
                    child: KeyedSubtree(
                      key: ValueKey(_step),
                      child: switch (_step) {
                        0 => _welcome(context),
                        1 => _reminders(context),
                        2 => _email(context),
                        _ => _profileStep(context),
                      },
                    ),
                  ),
                ),
                // While typing, the dots give their room to the fields.
                if (MediaQuery.viewInsetsOf(context).bottom == 0) ...[
                  _Dots(count: _steps, current: _step),
                  const SizedBox(height: 20),
                ],
                _primaryButton(),
                const SizedBox(height: 12),
                _footnote(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _primaryButton() {
    final (label, onPressed) = switch (_step) {
      0 => ('Continue', _next),
      1 => ('Continue', _allowReminders),
      2 => ('Continue', _profile.signedIn ? _next : null),
      _ => ('Done', _profile.firstName.trim().isEmpty ? null : _finish),
    };
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: FilledButton(
        key: Onboarding.continueKey,
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: KairosColors.accent,
          foregroundColor: Colors.white,
          disabledBackgroundColor: KairosColors.surfaceRaised,
          disabledForegroundColor: KairosColors.textMuted,
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        ),
        child: Text(label),
      ),
    );
  }

  Widget _footnote() {
    const style = TextStyle(color: KairosColors.textMuted, fontSize: 14);
    return switch (_step) {
      0 => const Text('Your thoughts stay yours.', style: style),
      1 => const Text(
        'You can change permissions anytime in Settings.',
        style: style,
      ),
      2 => TextButton(
        onPressed: _profile.signedIn ? null : _next,
        child: const Text(Onboarding.skipText),
      ),
      _ => const Text('Your profile stays on this phone.', style: style),
    };
  }

  Widget _welcome(BuildContext context) => _Page(
    illustration: 'assets/onboarding/plan_your_day.png',
    title: Onboarding.welcomeTitle,
    body: 'Plan your day. Capture your thoughts.\nKeep it all in one place.',
  );

  Widget _reminders(BuildContext context) => _Page(
    title: Onboarding.remindersTitle,
    body:
        'Allow notifications to get your agenda reminders on time. '
        'You\'re always in control.',
    illustration: 'assets/onboarding/reminders.png',
    illustrationBelow: true,
  );

  Widget _email(BuildContext context) {
    final email = _profile.email;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 32),
          _Title(Onboarding.emailTitle),
          const SizedBox(height: 12),
          const _Body(
            'Sign in with your Gmail account to get started. '
            'Kairos keeps your days on this phone.',
          ),
          const SizedBox(height: 28),
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              boxShadow: KairosShadows.soft,
            ),
            child: Material(
              color: KairosColors.surface,
              borderRadius: BorderRadius.circular(24),
              child: InkWell(
                key: Onboarding.googleKey,
                borderRadius: BorderRadius.circular(24),
                onTap: _signingIn ? null : _signIn,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 18,
                  ),
                  child: Row(
                    children: [
                      const _GoogleMark(),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          email ?? 'Continue with Google',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            color: KairosColors.textPrimary,
                          ),
                        ),
                      ),
                      if (_signingIn)
                        const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      else if (email != null)
                        const Icon(
                          Icons.check_circle,
                          color: KairosColors.success,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (email != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: TextButton(
                onPressed: _signIn,
                child: const Text('Use a different account'),
              ),
            ),
          if (_signInError != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                _signInError!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: KairosColors.danger),
              ),
            ),
        ],
      ),
    );
  }

  Widget _profileStep(BuildContext context) => SingleChildScrollView(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 32),
        _Title(Onboarding.profileTitle),
        const SizedBox(height: 12),
        const _Body('Add your name and a picture. It stays on this phone.'),
        const SizedBox(height: 28),
        ProfileForm(
          profile: _profile,
          services: widget.services,
          onChanged: (profile) => setState(() => _profile = profile),
        ),
      ],
    ),
  );
}

class _Page extends StatelessWidget {
  const _Page({
    required this.title,
    required this.body,
    required this.illustration,
    this.illustrationBelow = false,
  });

  final String title;
  final String body;
  final String illustration;
  final bool illustrationBelow;

  @override
  Widget build(BuildContext context) {
    final picture = Flexible(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: ColoredBox(
          color: KairosColors.surface,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Image.asset(illustration, fit: BoxFit.contain),
          ),
        ),
      ),
    );
    final words = [_Title(title), const SizedBox(height: 14), _Body(body)];
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: illustrationBelow
          ? [...words, const SizedBox(height: 28), picture]
          : [picture, const SizedBox(height: 32), ...words],
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text);

  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(text, textAlign: TextAlign.center, style: KairosText.heading(32));
}

class _Body extends StatelessWidget {
  const _Body(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: TextAlign.center,
    style: const TextStyle(
      fontSize: 17,
      height: 1.4,
      color: KairosColors.textSecondary,
    ),
  );
}

class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.current});

  final int count;
  final int current;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      for (var i = 0; i < count; i++)
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          margin: const EdgeInsets.symmetric(horizontal: 4),
          // The current step stretches into a short pill.
          width: i == current ? 24 : 9,
          height: 9,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(5),
            color: i == current ? KairosColors.accent : KairosColors.outline,
          ),
        ),
    ],
  );
}

/// A simple Google "G" in Google's colours.
class _GoogleMark extends StatelessWidget {
  const _GoogleMark();

  @override
  Widget build(BuildContext context) => Container(
    width: 28,
    height: 28,
    decoration: const BoxDecoration(
      color: KairosColors.surfaceRaised,
      shape: BoxShape.circle,
    ),
    alignment: Alignment.center,
    child: const Text(
      'G',
      style: TextStyle(
        color: Color(0xFF4285F4),
        fontWeight: FontWeight.w700,
        fontSize: 18,
      ),
    ),
  );
}
