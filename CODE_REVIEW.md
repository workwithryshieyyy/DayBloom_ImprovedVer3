# DayBloom code review and revision notes

## Fixes made in this revision

- Removed arrival recording from the active database API and added a version 12 database migration that removes old arrival-only records while preserving completed time blocks.
- Fixed task completion history: unchecking a completed task now removes today's completion record so Progress does not keep counting a reopened task as completed.
- Prevented a recurring task from being checked off on a weekday when it is not scheduled.
- Made the Pending task filter show recurring tasks only on their selected weekdays; the All filter still shows the full task library.
- Fixed daily plan totals so a task and its linked Calendar block count as one item rather than two.
- Updated the corresponding logic test to assert that linked work is counted once.
- Improved the visual styling with palette-tinted page surfaces, softer card outlines, rounder cards, and a gradient welcome header on Home.
- Made the GitHub workflow generate Android platform files only when the repository does not already contain an `android/` directory.
- Updated the README so it no longer advertises arrival or punctuality tracking.

## Important remaining work

- The Calendar supports per-date overrides for a recurring activity's title, category, time, fixed/essential settings, and alternative. The Task editor still edits the recurring task series rather than offering a full per-occurrence task editor for description, priority, duration, deadline, and other task fields. That feature needs a dedicated occurrence-edit flow and database override fields before it can honestly be called complete.
- The linked task/Calendar behavior still needs device-level testing for create, edit, delete, complete, reopen, and recurring weekday changes.
- Consider adding an in-app backup/export option because the current SQLite data is stored locally on the device.
- Consider adding an undo action after task deletion and a clearer confirmation when editing or deleting an entire recurring series.

## Validation status

- Confirmed the repository contains `pubspec.yaml`, `lib/main.dart`, the source screens, tests, and the GitHub Actions workflow.
- Parsed `pubspec.yaml` and the workflow YAML successfully.
- Checked that no arrival button or active arrival-recording API remains in the Dart UI/runtime code. Legacy arrival migration references remain only so older app databases can be upgraded safely.
- The Flutter SDK is not installed in this execution environment, so `flutter analyze`, `flutter test`, and `flutter build apk --release` could not be run here. Run those checks in GitHub Actions before treating this revision as release-ready.


## 1.5.0 changes

- Added per-user custom task lists with an Inbox default and a schema migration from database version 14 to 15. Existing tasks are assigned to Inbox during migration.
- Added create, rename, and delete list actions. Deleting a list moves its tasks to Inbox; Inbox cannot be renamed or deleted.
- Added list selection to task creation/editing and list filtering to the Tasks screen.
- Separated the Calendar date grid and hourly timeline builders (they previously shared the same `_grid` method name).
- Made narrow timeline blocks use compact text and hide secondary controls to reduce clipping.
- Replaced the Rescue My Day long introduction with a concise summary and expandable Read more section.
- Updated CI to Java 21 and disable the Android Lint CommentDetector that crashed in the image_picker_android dependency.

## 1.5.0 validation limits

The database list schema was exercised in a temporary SQLite check and the YAML files were parsed. The Flutter SDK is not installed in the authoring environment, so Dart analysis, Flutter widget tests, and an APK build have not been run here. GitHub Actions remains the required build verification step.
