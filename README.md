# Day Tracker

A native iOS day organiser built around a college timetable. Open it on a college morning and you see straight away:

- what day it is,
- which class you're in,
- what's next,
- where you need to be,
- how much of the day is left.

Gigs, rehearsals and sessions live alongside your timetable without cluttering it.

Built with Swift, SwiftUI, SwiftData, EventKit and WidgetKit. It needs iOS 17 or later. There's no account, no server and no API key, and everything works offline.

## Features

| Area | What it does |
|---|---|
| **Today** | Date, a greeting and the college-day status. A hero card shows the current class (time left, a live progress bar, room) or the next one. Below it are a chronological timeline with free-time markers, finished items dimmed and the current item highlighted, plus a day-progress bar and a collapsible checklist for the day. |
| **College mode** | Recurring classes, each with a subject, room, lecturer, colour and notes. Classes can repeat every week, every 2 or 3 weeks, or on selected weekdays, with optional start and end dates. You choose your college days. You can mark a single day "not attending" or turn a day into an extra college day. Holidays and closures are date ranges. College mode can be paused, for example over summer. |
| **Exceptions** | Cancel, move, re-time or change the room of one class on one date. The weekly entry is never changed. One-off changes are listed in the timetable editor and can be undone. |
| **Personal mode** | Activities (rehearsal, gig, recording, studio, meeting, travel, day off and so on) with a location, description, notes, colour, recurrence, multi-day all-day spans, reminders and a "time to leave" alert. |
| **Visibility** | Set per activity: **Hidden from timetable** (shown only in Activities), **Personal days only** (kept off college days) or **Visible everywhere**. Today, the schedule and the widgets all follow the same rules. |
| **Sub-events** | Timed or untimed steps inside an activity ("12:00 pack gear → 16:00 soundcheck → 19:30 set") or inside a day. Each has a checkbox, an optional end time and an optional reminder. They never appear in the calendar grids. For a recurring activity, a step can apply to every occurrence or to one date only. |
| **Schedule** | Week grid (the main view, with side-by-side overlaps, a now line and college days marked), a Day view (status, timeline, checklist, day note) and a Month overview with monthly stats. You can swipe between periods, edit, duplicate ("Duplicate to…" another weekday) and view hidden activities on demand. |
| **Calendar import** | Read-only through EventKit. Google Calendar works with no Google Cloud project, OAuth or API key: add the Google account in iOS Settings and pick its calendars. Imported events never duplicate, are clearly badged, and keep your local choices (visibility, completion, sub-events, notes) across re-syncs. You can turn import off, which removes the imported copies. |
| **Widgets** | Small, Medium and Large Home Screen widgets, plus Lock Screen rectangular and inline. Progress bars and countdowns update live, entries refresh at every class boundary and on the hour, and widgets reload whenever you edit something. They show tomorrow once today is finished. Tapping one opens the relevant class, activity or day. |
| **Notifications** | All optional and local: class starting in *N* minutes, activity reminders, "time to leave" and sub-event reminders. Permission is requested only when you turn them on. |
| **Settings** | Timetable, college days, holidays, default visibility, calendar import, widget options, appearance (system, light or dark, plus accent colour), category colours, notifications, JSON export and restore, delete-all, and About. |

## Project layout

```
calendar1000/
├── DayTracker/                 iOS app target
│   ├── App/                    @main app, root tab view, router (deep links, sheets)
│   ├── Models/                 SwiftData @Model classes (persistence only)
│   ├── ViewModels/             Today summary, Activities grouping, week-grid layout
│   ├── Services/               Store (single source of truth), settings, notifications,
│   │                           widget sync, JSON export
│   ├── Calendar/               EventKit import
│   ├── Views/                  Today, Schedule, Activities, Settings, Editors, Details, Components
│   └── Resources/              Info.plist, entitlements, asset catalog (icon, accent)
├── Widgets/                    WidgetKit extension (provider, views, Info.plist, entitlements)
├── Packages/DayCore/           Shared Swift package used by the app AND the widget:
│   ├── Sources/DayCore/        value types, ScheduleEngine (recurrence/exceptions/
│   │                           visibility), formatting, deep links, App Group store
│   └── Tests/DayCoreTests/     unit tests (swift test)
├── Scripts/                    local helpers (tests/type-check without Xcode, icon renderer)
├── project.yml                 XcodeGen spec (source of truth for the .xcodeproj)
├── DayTracker.xcodeproj        generated from project.yml
└── .github/workflows/build.yml CI: tests → Release build → unsigned IPA
```

### How it fits together

- **DayCore** contains all the scheduling logic as pure, deterministic Swift. The app and the widget both use the same `ScheduleEngine`, so they can never disagree about what's on, what's hidden or what's next.
- **Days and times.** Days are stored as calendar dates (`2026-12-15`) and times as minutes after midnight. They only become real `Date`s at the moment they're displayed. A Monday 09:00 class therefore stays Monday 09:00 through daylight-saving changes and time-zone moves. There are DST tests in the test suite.
- **Store.** All edits go through `Store`, which saves to SwiftData, rebuilds the engine, writes a widget snapshot to the App Group and re-plans notifications.
- **Widget snapshot.** The widget receives the raw schedule, not a pre-computed list. It can therefore calculate any day itself, even if you haven't opened the app for a week.

## Building

### GitHub Actions (no Mac needed)

Push to `main`, open a PR, or run **Actions → Build unsigned IPA → Run workflow**. The workflow:

1. selects the latest stable Xcode on a `macos-latest` runner;
2. generates the project with XcodeGen and runs the DayCore unit tests;
3. builds the app and widget extension in **Release** for `iphoneos` with `CODE_SIGNING_ALLOWED=NO`;
4. packages `Payload/DayTracker.app` into `DayTracker-<version>-<build>-unsigned.ipa`, and **checks that `PlugIns/DayTrackerWidgets.appex` is inside**;
5. uploads the IPA as a build artifact (kept for 30 days);
6. on a `v*` tag, or a manual run with "release" ticked, attaches the IPA to a GitHub Release.

No certificates, provisioning profiles, Apple ID or secrets are used.

### Locally with Xcode

```sh
brew install xcodegen      # only needed after adding or removing files
xcodegen generate
open DayTracker.xcodeproj
```

To run on your own iPhone from Xcode, choose your Personal Team under *Signing & Capabilities* for both targets. A free Apple ID works for 7-day installs. If App Groups won't provision on a free account, change `APP_GROUP_ID` in `project.yml` to something unique and regenerate.

### Without Xcode (Command Line Tools only)

```sh
Scripts/run-core-tests-local.sh   # builds and runs the DayCore tests with a tiny XCTest stand-in
Scripts/typecheck-macos.sh        # type-checks the app + widget against the macOS SDK
```

The type-check is an approximation. It compiles the same sources for macOS, with a hand-written stand-in for SwiftData's `@Model` macro, which only ships with Xcode. The real iOS compile happens in CI.

## Installing the unsigned IPA

iOS will not install an unsigned app. The IPA from CI is meant to be signed by a sideloading or signing service or tool, such as AltStore, SideStore, Sideloadly, or a signing service you trust. It signs the IPA with your Apple ID or certificate.

What to expect:

- **Free Apple IDs** produce installs that expire after 7 days and have to be refreshed. Paid certificates last longer.
- **Bundle IDs** are usually rewritten by the signer. This is fine; deep links use the `daytracker://` URL scheme, which doesn't depend on the bundle ID.
- **Widgets need App Groups.** The app passes the schedule to the widget through the App Group `group.com.calendar1000.daytracker`. If your signing tool drops or renames App Group entitlements, the app still works fully. The widget, however, shows "Can't read schedule", and Settings › Widgets shows "Shared data: Unavailable".
  - CI also produces `*-adhoc-entitlements.ipa`. It is identical to the unsigned IPA except that each binary is ad-hoc signed (`codesign -s -`, no certificate) purely to carry its entitlements. Some tools copy entitlements from the binary, so try this variant if widgets are blank.
  - It still has to be re-signed before it will install.
- **Extensions.** Some services count the widget as an extra app ID. Free accounts allow a limited number of app IDs per week.

## Google Calendar

There's no Google sign-in inside the app. Instead:

1. In the iOS Settings app, open **Apps › Calendar › Calendar Accounts**. On older iOS this is **Calendar › Accounts**.
2. Tap **Add Account › Google**, sign in, and keep **Calendars** switched on.
3. In Day Tracker, go to **Settings › Calendar import**, turn it on, allow access and pick the calendars you want.

Events are copied in read-only. They sync when the app opens and when iOS reports calendar changes, covering 14 days back and 1, 4 or 12 months ahead. Anything iOS doesn't expose through EventKit isn't available, for example Google-specific colours per event, Tasks, and attachments.

## Notes and limitations

- **Widget refreshes are budgeted by iOS.** Countdowns and progress bars animate on their own. Content changes at each class boundary and on the hour, and straight away when you edit something in the app. iOS may delay timeline reloads slightly to save battery.
- **Notifications.** iOS keeps at most 64 pending notifications per app. Day Tracker schedules the soonest ones in a rolling 7-day window and tops them up whenever the app opens. If you don't open the app for more than a week, reminders stop until you do.
- **Calendar import is read-only.** Nothing is written back to your calendars. Imported events can't be renamed or re-timed in the app; change them in Calendar instead.
- **No cloud sync.** Data lives on the device. Use **Settings › Data › Export as JSON** for backups, and **Restore from JSON** to move to a new phone.
