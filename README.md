# Taskspace

A student task and class schedule planner with Brightspace integration.

## Development status

Task management is available: create, view, edit, delete, and complete tasks with optional deadlines, priorities, and notes. Tasks are saved locally and remain available after restarting the app.

Tasks can have one subject, one folder, and multiple labels. Open **Organize tasks** to manage these groups and browse their tasks. Deleting a group keeps its tasks and removes the assignment.

The interface supports light and dark themes. The app creates and upgrades its SQLite database automatically.

## Planned features

- Brightspace course selection and assignment/quiz synchronization without duplicate entries.
- Weekly class schedules, a daily overview, and planner views.
- Task and class reminders, recurring tasks, search, and filtering.
- Separate Android home-screen widgets for tasks and classes.
- Manual backup and restore.

## Stack

| Purpose | Technology |
| --- | --- |
| App and interface | Flutter, Dart, Material 3 |
| State and navigation | Riverpod, GoRouter |
| Local database | SQLite, Drift |
| Brightspace integration | Dio, WebView Flutter, Flutter Secure Storage |
| Reminders and background work | Flutter Local Notifications, Workmanager |
| Android widgets | Home Widget and native Android code |

## Getting started

Requirements:

- Flutter 3.50.0 with Dart 3.14.0, or a compatible stable release.
- Android Studio with the Android SDK.
- JDK 21 or 25, compatible with Gradle 9.5.
- Git.
- An Android emulator or device running Android 7.0 (API 24) or later.

```sh
git clone https://github.com/meinarus/taskspace.git
cd taskspace
flutter doctor
flutter pub get
flutter devices
flutter run -d <device-id>
```

Replace `<device-id>` with an Android device listed by `flutter devices`.

If `flutter doctor` reports unaccepted Android SDK licenses, run `flutter doctor --android-licenses` and review them.

If Flutter selects an incompatible Java version, point it to your JDK 21 or 25 installation:

```sh
flutter config --jdk-dir="<path-to-jdk>"
```

This setting applies to all Flutter projects on your machine.

## Project structure

```text
lib/
  main.dart             App entry point and ProviderScope
  app/                  App configuration and routing
  data/
    database/           Local database implementation
    repositories/       Planner data access
    services/           External APIs and platform services
  domain/models/        Application models
  ui/
    core/theme/         Shared Material theme
    features/tasks/     Task list, details, forms, and state management
    features/organization/  Subjects, folders, labels, and group views
test/                   Automated tests
android/                Android configuration and native code
```

## Checks

Run these before committing:

```sh
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
flutter build apk --debug
```

After changing the database tables, regenerate the Drift code:

```sh
dart run build_runner build
```

## Team workflow

Use Trello to assign work and track progress. Create a feature branch for each task, make focused commits, and open a pull request for review.

Use Conventional Commits, for example:

```text
feat: add task creation
fix: prevent duplicate imports
docs: update setup instructions
```

Keep credentials and signing keys out of Git.

## Team

Group 7.
