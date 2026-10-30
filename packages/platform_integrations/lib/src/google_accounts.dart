import 'package:google_sign_in/google_sign_in.dart';
import 'package:kairos_core/kairos_core.dart';

/// Why signing in with Google didn't work, in words for the user.
final class SignInFailed implements Exception {
  const SignInFailed(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Signs in with a Google (Gmail) account on the phone, through Google's
/// own Android sign-in. Nothing is sent to a Kairos server: the app only
/// learns the account's address and name.
final class GoogleAccounts {
  /// The OAuth client ID of the *web* application in the Kairos Google
  /// Cloud project, given at build time with
  /// `--dart-define=GOOGLE_WEB_CLIENT_ID=...`. Android's sign-in needs it,
  /// alongside an Android client registered for the app's package and
  /// signing certificate.
  static const webClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');

  bool _initialized = false;

  /// Whether sign-in has been set up in this build.
  bool get isConfigured => webClientId.isNotEmpty;

  Future<void> _initialize() async {
    if (_initialized) return;
    await GoogleSignIn.instance.initialize(serverClientId: webClientId);
    _initialized = true;
  }

  /// Asks the user to choose a Google account. Returns it, or null if they
  /// cancelled. Throws [SignInFailed] when sign-in isn't possible.
  Future<SignedInAccount?> signIn() async {
    if (!isConfigured) {
      throw const SignInFailed(
        'Google sign-in isn\'t set up in this version of Kairos yet.',
      );
    }
    try {
      await _initialize();
      final account = await GoogleSignIn.instance.authenticate();
      return SignedInAccount(
        email: account.email,
        displayName: account.displayName,
      );
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) return null;
      throw SignInFailed(
        'Couldn\'t sign in with Google (${error.code.name}). '
        'Check your connection and try again.',
      );
    }
  }

  /// Access to Kairos's own hidden folder in the user's Google Drive, where
  /// sync keeps its files (and nothing else in their Drive).
  static const driveScope = 'https://www.googleapis.com/auth/drive.appdata';

  /// An access token for [driveScope], or null when the user hasn't allowed
  /// it (or cancelled). With [prompt], asks them to allow it if needed;
  /// without, never shows anything. Throws [SignInFailed] when Google can't
  /// be asked.
  Future<String?> driveAccessToken({bool prompt = false}) async {
    if (!isConfigured) return null;
    try {
      await _initialize();
      final client = GoogleSignIn.instance.authorizationClient;
      final authorization =
          await client.authorizationForScopes([driveScope]) ??
          (prompt ? await client.authorizeScopes([driveScope]) : null);
      return authorization?.accessToken;
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) return null;
      throw SignInFailed(
        'Couldn\'t get access to Google Drive (${error.code.name}). '
        'Check your connection and try again.',
      );
    }
  }

  /// Drops [token] from the phone's cache, e.g. once Drive has refused it,
  /// so the next [driveAccessToken] fetches a fresh one.
  Future<void> forgetDriveToken(String token) async {
    await _initialize();
    await GoogleSignIn.instance.authorizationClient.clearAuthorizationToken(
      accessToken: token,
    );
  }

  /// Signs out of Google in Kairos.
  Future<void> signOut() async {
    if (!_initialized) return;
    await GoogleSignIn.instance.signOut();
  }
}
