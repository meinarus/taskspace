# Taskspace

A student task and class schedule planner with Brightspace integration.

## Development status

Taskspace opens on the **Home** overview showing today’s unified timeline (classes, due tasks, and planned do-date tasks), overdue items, and upcoming deadlines, with bottom navigation to **Home**, **Tasks**, **Schedule**, and **Settings**.

Open **Schedule** to switch between **Today** (date navigator, month calendar jump, and chronological agenda), **Week** (7-day interactive strip and grouped day cards), and **Classes** (weekly recurring timetable with subject filters and daily hour totals).

Task management supports quick capture via a keyboard-friendly bottom sheet and full detail/edit screens with optional deadlines, optional **Do dates**, priorities, reminders, repeat rules, and notes. Tasks are saved locally and remain available after restarting the app.

Tasks can have one subject, one folder, and multiple tags. Open **Settings → Organization** to manage **Subjects**, **Folders**, **Tags**, and **Recurring tasks**. Deleting a group keeps its tasks and removes the assignment.

Open **Settings → Brightspace** to connect your school account, choose courses, and tap **Sync now** to import supported assignments and quizzes. Re-syncing updates existing imported tasks without creating duplicates. **Manage** lets you change course selection anytime. Courses do not need to be pinned in Brightspace.

Open **Schedule → Classes** to record and edit your weekly classes by subject, weekday, time range, location, and optional reminders. Tasks with deadlines also support optional local notification reminders, and **Settings → Notifications** lets you toggle task, class, and reconnect notifications.

Two separate Android home-screen widgets (**Upcoming tasks** and **Today’s classes**) keep upcoming deadlines and today’s or upcoming classes visible on the home screen and open Taskspace directly to the corresponding tab.

Open **Settings → Backup & restore** to export your tasks, organization groups, and class schedules to a JSON file or clipboard (excluding Brightspace session credentials), or import from a saved file or pasted JSON using **Merge** or **Replace** mode.

The interface supports **System**, **Light**, and **Dark** themes from **Settings → Appearance**. The app creates and upgrades its SQLite database automatically.

In **Tasks**, search by title, notes, or subject, use quick filter pills (**All**, **High Priority**, **Due Soon**, **Completed**), or open **View & filter** to group, sort, and filter by subject, folder, date, priority, and tags.

Set a deadline on a manual task to make it repeat daily, weekly, or monthly. Completing it adds the next pending task and keeps the completed one in your history. If you finish late, Taskspace skips missed dates. To stop repeating, edit the pending task and choose **Does not repeat**.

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

## Connecting Brightspace

Enter your school’s HTTPS Brightspace address and sign in on the page that opens. Tap **Continue**, choose your courses, and save the selection. **Refresh courses** loads your latest accessible enrollments.

Use **All**, **Pinned**, or a semester tab to browse your courses. Pinned appears when you have courses pinned in Brightspace. Semester tabs use the school’s semester names when available. Searching filters the current tab, and selections stay checked as you move between tabs.

The **Select all** checkbox applies to courses matching the current tab and search. A dash means some are selected; a check means all are selected. Tap the checked box to clear that group. Courses outside those results keep their selection. Tap **Save courses** to keep your changes.

Taskspace saves the session securely on the device. It does not store your school password. If Brightspace expires the session, use **Reconnect Brightspace** to sign in again. Your course choices stay saved, and you can still manage the saved selection offline.

Tap **Sync coursework** anytime or leave **Auto-sync coursework** enabled after selecting at least one course to import active assignments and quizzes as tasks linked to a matching subject. When auto-sync is enabled, Taskspace syncs automatically after saving courses, when opening or resuming the app (throttled to every 15 minutes), and periodically in the background on Android when connected. Later syncs update the same tasks when coursework changes. Taskspace keeps any notes you've edited, along with your priority, folder, and labels.

When Brightspace confirms an assignment submission or a finished quiz attempt, Taskspace marks the task complete. If Brightspace can't confirm completion, the task keeps its current status. Changes you make in Taskspace stay in Taskspace.

Disconnecting removes the saved connection and course choices from Taskspace. It keeps your tasks and does not sign you out on other devices. Android automatic backup and device transfer are disabled to keep the saved session on this device.

The login flow needs verification against the school’s live sign-in page on Android. Automated checks cover the API responses, session handling, and course selection.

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
    core/theme/         Shared crimson Material 3 theme and color tokens
    core/widgets/       Reusable cards, pills, segmented controls, and sheet headers
    features/tasks/     Task list, quick add, view/filter sheet, details, and forms
    features/home/      Home overview with Today timeline, overdue, do-date, and upcoming tasks
    features/backup/    Manual JSON backup export/import (file, clipboard, merge, replace)
    features/planner/   Calendar date grouping and agenda snapshot providers
    features/organization/  Subjects, folders, tags, and group views
    features/brightspace/   Account connection, course selection, and coursework sync
    features/schedule/      Unified Today/Week/Classes schedule and class forms
    features/settings/      Theme, organization hub, notifications, Brightspace, and backup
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
