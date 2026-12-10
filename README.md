# Taskspace

An Android student planner built with Flutter for managing tasks, weekly class schedules, and Brightspace coursework locally on your device.

## Objectives

- Keep assignments, quizzes, personal tasks, and weekly classes in one app.
- Help students stay on top of deadlines through Brightspace syncing, local notifications, and home-screen widgets.
- Store all planner data locally so it works offline, with manual JSON backup and restore.

## Features

- Home screen showing today's classes and tasks, overdue items, and shortcuts to add tasks or classes.
- Task creation and editing with optional deadlines, do dates, priorities, notes, recurring schedules (daily, weekly, monthly), and an Undo toast when completing or reopening items.
- Subjects, folders, and tags for organizing tasks, along with search, filters, sorting, and grouping.
- Calendar view (month grid or week strip with Day, Week, and Month agendas) alongside a weekly class timetable filtered by subject.
- Brightspace sign-in to pick courses, sync assignments and quizzes without duplicates, sort new imports into folders, and mark items done when submissions are confirmed.
- Default and per-item notification reminders for task deadlines, early alerts, and weekly classes, plus alerts when a Brightspace session expires.
- Scrollable Android home-screen widgets for upcoming tasks and today's classes that open directly to the matching tab.
- Manual JSON export and import (via file or clipboard, with Merge or Replace modes, excluding Brightspace session data) and System, Light, and Dark themes.

## Screenshots

| Home | Tasks | Schedule (Calendar) |
| :---: | :---: | :---: |
| <img src="docs/screenshots/home.png" alt="Home screen" width="240" /> | <img src="docs/screenshots/tasks.png" alt="Tasks screen" width="240" /> | <img src="docs/screenshots/schedule-calendar.png" alt="Schedule calendar screen" width="240" /> |

| Schedule (Classes) | Android Widgets | Settings |
| :---: | :---: | :---: |
| <img src="docs/screenshots/schedule-classes.png" alt="Schedule classes screen" width="240" /> | <img src="docs/screenshots/widgets.png" alt="Android home-screen widgets" width="240" /> | <img src="docs/screenshots/settings.png" alt="Settings screen" width="240" /> |

## Technology stack

| Area | Tools |
| --- | --- |
| App & UI | Flutter, Dart, Material 3 |
| State & routing | Riverpod, GoRouter |
| Local database | SQLite, Drift |
| Brightspace sync | Dio, WebView Flutter, Flutter Secure Storage |
| Reminders & background tasks | Flutter Local Notifications, Timezone, Workmanager |
| Android widgets | Home Widget, Kotlin |

## System requirements

- Flutter 3.50.0 (Dart 3.14.0) or a compatible stable release
- Android Studio with the Android SDK
- JDK 21 or 25 (compatible with Gradle 9.5)
- Git
- An Android emulator or device running Android 7.0 (API 24) or later

## Installation and running

```sh
git clone https://github.com/meinarus/taskspace.git
cd taskspace
flutter doctor
flutter pub get
```

Run on a connected Android device or emulator:

```sh
flutter devices
flutter run -d <device-id>
```

Build a release APK for sideloading (`build/app/outputs/flutter-apk/app-release.apk`):

```sh
flutter build apk --release
```

If `flutter doctor` flags unaccepted Android licenses, run `flutter doctor --android-licenses`. If Flutter uses the wrong Java version, point it to JDK 21 or 25 with `flutter config --jdk-dir="<path-to-jdk>"`.

## Database setup

Taskspace uses a local SQLite database through Drift, so there is no external server or manual schema setup. The app creates and migrates the database automatically on startup.

After changing tables in `lib/data/database/`, regenerate the Drift code:

```sh
dart run build_runner build
```

## Project structure

```text
assets/icon/            App icon source files
docs/screenshots/       App screenshots used in README
lib/
  main.dart             App entry point
  app/                  App shell, routing, and providers
  data/
    database/           Drift SQLite tables and migrations
    repositories/       Data repositories
    services/           Brightspace sync, reminders, backup, and widgets
  domain/models/        Data models
  ui/
    core/               Theme and shared widgets
    features/           Home, Tasks, Schedule, Organization, Brightspace, Backup, Settings
android/                Android config, native channels, and home widgets
test/                   Unit, repository, and widget tests
```

## Checks

```sh
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
flutter build apk --release
```

## Team

Group 7:
- [@meinarus](https://github.com/meinarus)
- [@SeanBot05](https://github.com/SeanBot05)
- [@KranM](https://github.com/KranM)
- [@Nazxcs88](https://github.com/Nazxcs88)
