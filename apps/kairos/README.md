# Kairos app

The installable Kairos Flutter app (Android only for now; iOS, macOS and Windows are deferred to later phases). See the README at the repository root.

## Google sign-in

Sign-in with Gmail needs a web OAuth client ID. Copy the template and fill in
your own client ID (`config/google.json` is gitignored):

```bash
cp config/google.example.json config/google.json
```

Then pass it to every run or build:

```bash
flutter run --dart-define-from-file=config/google.json
flutter build apk --dart-define-from-file=config/google.json
```

Without it the app still works; "Continue with Google" just says sign-in
isn't set up. Each signing key (your machine's debug key, and later the
release key) must be registered as an Android OAuth client for
`com.kairos.kairos` in the same Google Cloud project.
