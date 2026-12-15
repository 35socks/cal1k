# CLAUDE.md — Day Tracker (iOS)

A personal day organiser for iOS that follows the user's college timetable. Personal activities (gigs, rehearsals, sessions) are kept separate from the college day. The original product brief is summarised below, and README.md describes the features as built.

## Product rules (from the brief: do not regress)

- **Platform and stack.** Native only: Swift, SwiftUI, SwiftData, EventKit, WidgetKit, iOS 17+.
  - No React Native, Flutter, Electron or Node.
  - No backend, account or API key.
  - Everything must work offline.
- **Tabs.** Today, Schedule, Activities, Settings.
- **College days are focused.**
  - On a college day, Today shows classes plus only the activities marked *visible everywhere*.
  - Activities marked *personal days only* appear on non-college days.
  - *Hidden from timetable* activities appear only in the Activities tab.
  - Widgets follow exactly the same rules.
- **Exceptions apply to one date only.** Cancelling, moving, re-timing or changing the room of one occurrence must never alter the recurring class.
- **Sub-events stay inside their parent.** They live inside an activity, or standalone on a day. They never appear in calendar grids or as timeline rows.
- **Calendar integration is optional and read-only.** It uses EventKit; Google arrives through the iOS account. There must be no duplicates, and imported items must be clearly badged.
- **Distribution is an unsigned IPA from GitHub Actions.** The workflow must not use certificates, profiles or secrets.
- **Design.** Minimal and native.
  - System fonts and SF Symbols.
  - Hairline borders rather than shadows, generous spacing, restrained motion.
  - Colour is reserved for classes and categories.
  - No gradients, glassmorphism or decorative clutter.
  - No placeholder buttons or fake features.

## Architecture

- `Packages/DayCore`: pure logic shared by the app and the widget. Contents:
  - `DayKey` (y/m/d), plus times stored as minutes after midnight;
  - the spec value types;
  - `ScheduleEngine` (recurrence, exceptions, college-day status, visibility, now/next);
  - `Fmt`, `DeepLink`, `SharedStore` (App Group JSON snapshot).

  Put any new scheduling rule here, with a test.
- `DayTracker/Models`: SwiftData `@Model` classes. They are persistence only; each one maps to and from a DayCore spec. Every property has a default value so schema migrations stay lightweight.
- `DayTracker/Services/Store.swift`: the single source of truth.
  - Views read `store.data` and `store.engine`, and call `store.upsertX/deleteX` to change anything.
  - After each change, `onChange` publishes the widget snapshot and re-plans notifications.
  - Do not use `#Predicate` or fetch SwiftData directly from views. The data set is small, so lookups filter in memory.
- `DayTracker/App/Router.swift`: owns the selected tab, the schedule mode and date, and the global sheets. Deep links (`daytracker://today|day/…|class/<id>/<day>|activity/<id>[/<day>]`) arrive here from widgets and notifications.
- `Widgets/`: `TodayProvider` reads the snapshot and computes entries using `ScheduleEngine`. Entries are created at every start/end time, on the hour, and at midnight.
- Platform-specific SwiftUI calls are wrapped in `Views/Components/Theme.swift`, so the rest of the code also compiles for macOS (used by the local type-check).

## Commands

- `xcodegen generate`: regenerates `DayTracker.xcodeproj` from `project.yml`. Run it after adding or removing files.
- `swift test --package-path Packages/DayCore`: runs the unit tests. This needs Xcode.
- `Scripts/run-core-tests-local.sh`: runs the same tests with only the Command Line Tools installed.
- `Scripts/typecheck-macos.sh`: type-checks the app and the widget against the macOS SDK. It needs no Xcode.
- CI is `.github/workflows/build.yml`: tests, then a Release iphoneos build with `CODE_SIGNING_ALLOWED=NO`, then an IPA. The workflow verifies that `PlugIns/DayTrackerWidgets.appex` is in the IPA and uploads it as an artifact. It creates a Release on `v*` tags.

## Conventions

- Swift 5 language mode (`SWIFT_VERSION 5.0`).
- `Store`, `Router`, `CalendarSyncService` and `NotificationService` are `@MainActor`.
- Use the `Theme` tokens and the `.card()` modifier, and reuse `TimelineList`/`TimelineRow` for any day listing.
- Keep the user's data private. Nothing leaves the device.
- On exFAT volumes macOS creates `._*` files. They are git-ignored and excluded in `project.yml`; delete them before running the scripts (`find . -name '._*' -delete`).
