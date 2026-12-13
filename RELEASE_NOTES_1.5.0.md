# DayBloom 1.5.0 — Testing build

## New in this build

- Added Apple Reminders-style task lists: create, rename, and delete your own lists.
- Every task belongs to a list. New accounts start with an Inbox list.
- Deleting a list moves its tasks to Inbox instead of deleting the tasks.
- Existing local databases are migrated to the new list structure; existing tasks are placed in Inbox.
- Reworked the Tasks screen to browse All Lists or a specific list and show the list name on each task.
- Task creation and editing now include a List selector.
- Changed the Rescue My Day introduction to a short explanation with a Read more / Read less expansion.
- Fixed the Calendar's duplicate grid method names so the date picker and hourly timeline use separate builders.
- Made narrow/overlapping timeline blocks more compact to reduce text and control clipping.
- Updated the GitHub Actions build to use Java 21 and disable the specific Android Lint detector that crashed in the image_picker_android dependency.

## Build notes

- Google Drive backup is intentionally not included.
- Scheduled local notifications are not included in this revision.
- The GitHub workflow generates Android platform files when the repository does not contain them.
- Flutter analyze, tests, and APK build must be run by GitHub Actions; the Flutter SDK is not available in the authoring environment, so this archive has not been locally compiled.
