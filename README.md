# Kairos

A local-first personal daybook for Android: daily planning and a freeform,
hand-drawn-style notebook, organized around the day.

Open the app and you're in **today**. Each day has two parts, always shown
together:

- **Agenda**: tasks with due dates and times, custom lists, reminders,
  locations and photo attachments.
- **Daily Note**: an infinite, sketchy canvas for that day's journal entry.

Move to yesterday or tomorrow and you get that day's version of both.

## Features

- **Tasks and lists**: create, edit, complete and reschedule tasks; today,
  upcoming, overdue and completed groupings; color-coded custom lists.
- **Reminders**: local notifications scheduled for a task's due time.
- **Places and photos**: attach a location (map picker) or photos to a task.
- **Daily Note canvas**: pan and zoom, freehand drawing, rectangles, diamonds,
  ellipses, lines, arrows, text and images, with a hand-drawn look. Includes
  selection, styling (stroke, fill, opacity), an eraser, and undo/redo.
- **Local-first storage**: everything lives in an on-device SQLite database
  (Drift). The app works fully offline.
- **Optional sync**: sign in with Google to sync between your own devices via
  Google Drive's private app-data folder. Conflicts merge per item and per
  canvas element, so the newer change wins.
- **Profile and onboarding**: name, avatar or photo, and a guided first run.

## Project structure

A Dart [pub workspace](https://dart.dev/tools/pub/workspaces) monorepo:

| Path | Purpose |
| --- | --- |
| `apps/kairos` | The installable Flutter app (Android) |
| `packages/core` | Pure Dart domain models and logic (agenda, canvas, profile, sync merge) |
| `packages/widgets` | Shared theme, fonts and UI building blocks |
| `packages/agenda_ui` | Agenda screens and widgets |
| `packages/canvas` | Daily Note canvas rendering and gestures |
| `packages/persistence` | Drift (SQLite) database and stores |
| `packages/platform_integrations` | Notifications, location, photos, Google sign-in |
| `packages/sync` | Cross-device sync engine and Google Drive storage |

## Getting started

Requirements: Flutter (stable channel, Dart SDK ^3.13) and an Android device
or emulator.

```bash
flutter pub get
cd apps/kairos
flutter run
```

Google sign-in and sync are optional. To enable them, see
[apps/kairos/README.md](apps/kairos/README.md).

## Development

```bash
dart format .
flutter analyze
flutter test        # run inside a package or apps/kairos
```

The Drift database code is generated. After changing tables in
`packages/persistence`, regenerate it:

```bash
cd packages/persistence
dart run build_runner build
```

## Platform support

Android is the current target. iOS, macOS and Windows are planned for later.

## License

[MIT](LICENSE). Bundled fonts (Plus Jakarta Sans and Excalifont) are
distributed under the SIL Open Font License; see `packages/widgets/fonts/`.
