# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

notifyme alerts you when movie ticket booking opens. The current version is a personal test, not meant to be public. It watches BookMyShow pages and alerts when a new date opens at a chosen theatre. The user can have **several watches** (movie + theatre + format), each with its own alert style (alarm or notification) and look. Watches are added by **browsing BookMyShow inside the app** and tapping "Watch this page". The first watch was **Dune: Part Three (IMAX) at Broadway Cinemas, Coimbatore** (`kDuneAtBroadway`, now only used to migrate older installs).

Work is delivered in phases on branch `multi-watch`, one commit per phase, with the user testing in between: 1) multiple watches, add by browsing, alarm vs notification; 2) quiet hours, date/time filters, showtimes in the alert (done); 3) smart checking, built as a simple schedule the user sets (busy hours), not self-learning (done). Telegram and WhatsApp share were dropped by the user. A link to one exact show isn't possible without clicking through the site, so alerts link to the date's page.

- `app/`: the Flutter app (Android only). This is where the work happens.
- `web/`: an earlier Next.js prototype with sample catalog data. Kept for reference only and not used by the app. Its `AGENTS.md` warns that its Next.js version differs from what you may know, so read `web/node_modules/next/dist/docs/` before touching it.
- `.github/workflows/gate-check.yml`: a one-off, manually run check of whether a cloud runner can fetch a ticketing page. It answered the question: cloud fetches get blocked.

## Commands

Run from `app/`:

```bash
flutter run                      # build and install on a connected Android phone
flutter analyze                  # lint (flutter_lints)
flutter test                     # all tests
flutter test --plain-name "rolls into next year"   # a single test by name
flutter test tool/brand_assets_test.dart         # regenerate icon/splash PNGs from the logo
flutter build apk --debug        # check that the Android build works
```

## Constraints that shape the design

- **BookMyShow is behind Cloudflare.** Plain HTTP requests (curl, `package:http`) get a 403 "you have been blocked", even from a home connection. Pages load only in a real browser engine (WebView) on the phone.
- **Don't add Cloudflare-evasion tricks:** no faked fingerprints or user agents, no captcha solving, no IP rotation. If a block or challenge page is detected, the watcher stops and notifies the user to check by hand. This was agreed with the user; keep it.
- Keep the check interval gentle: `CheckSchedule` in `filters.dart` checks every 20 min normally, every 10 min in busy hours (don't go lower: more page loads make a block likelier) and every 60 min in quiet hours.

## Architecture (`app/lib/`)

The checking runs in an **Android foreground service** (`flutter_foreground_task`). It shows a silent, low-importance notification and keeps running when the app is closed or the phone restarts. The UI is a viewer and editor of the saved watch list; the service does all checking.

- `watch_service.dart`: the service setup, with `startWatchTask` as its top-level entry point. The service runs in a **separate Dart isolate** from the UI. Its `TaskHandler` keeps one `Watcher` per saved watch and runs a **round** (every watch, one after another, guarded by `_busy`) on start and when a check is due. The UI sends commands with `WatchService.checkNow([id])`, `simulateOpen(id)` and `watchesChanged()` (re-reads the list; a new watch is checked at once). The service type is `specialUse` on purpose: `dataSync` has a 6-hour/day limit on Android 15+. The manifest declares the matching `<service>` and permissions.
- **Battery design: the service never keeps the phone awake** (`allowWakeLock: false`). The local plugin `packages/wake_alarm` (Kotlin) handles waking:
  - It sets a chained `setExactAndAllowWhileIdle` alarm. Each alarm takes a partial wake lock (10-minute safety timeout, room for several watches) and schedules a fallback next alarm one `checkEvery` ahead.
  - After each round the service moves the next alarm with `WakeAlarm.scheduleAt(_nextDue)`, where `_nextDue` comes from `CheckSchedule.nextAfter` (also checking right as busy hours start or quiet hours end). Changing busy or quiet hours sends `WatchService.scheduleChanged()` so the service re-times the next check.
  - The service's 30 s repeat tick only compares the clock with `_nextDue`, with a 2-minute early allowance so the alarm's wake-up isn't missed. When a check is due it runs it, then calls `WakeAlarm.releaseWakeLock()`.
  - While the phone sleeps the ticks pause; the alarm is what wakes it.
  - **Exact alarms need the "Alarms & reminders" permission** (Android 12+). Without it the plugin falls back to inexact alarms, which can be late.
  - Ready-made alarm packages were ruled out on purpose: `android_alarm_manager_plus` doesn't await async callbacks, so the phone can sleep mid-check.
- `watch_config.dart` / `watch_store.dart`: a watch (`WatchConfig`: id, movie, format, city, theatre, page URL, `AlertStyle`, theme id) and the saved list (key `watches`). The store migrates the pre-multi-watch keys (`watch_state`, `seen_open_dates`) to the Dune watch on first load; a fresh install starts empty. `remove` also deletes that watch's state and seen keys.
- `watcher.dart`: what a single check of one watch does.
  1. Loads the buytickets page and reads the date strip.
  2. **First run:** records the currently open dates as "seen", with no alert.
  3. **Later runs:** for each newly open date, loads that date's page to confirm the theatre is listed, since the strip is city-wide. If confirmed, it alerts and marks the date seen; if not, it re-checks next time.
  4. **Filters** (`filters.dart`, per watch): `onlyDates` skips other dates (marked seen). `showsBetween` reads the theatre's show times from the date page (`Showtimes.atTheatre`, lines after the theatre's name up to the next theatre) and waits, leaving the date unseen, until a show is in the window. If no times can be read it alerts anyway. Chosen dates are left out of the first-run baseline, and changing the filters makes the chosen dates get looked at again (`Watcher.config` setter).
  5. **Quiet hours** (app-wide `DailyHours` setting `kQuietHours`; busy hours are `kBusyHours`): an opening shows a silent `booking_quiet` notification, and an alarm-style watch keeps the alarm in `pending_alarms:<id>`. `ringHeldAlarms` rings it on the first round after quiet hours end (so up to `checkEvery` late). Opening the alert in the app drops it. Test alerts ignore quiet hours.
  6. **Block page:** stops checking.
  7. **3 failures in a row:** sends a warning notification.
- `bms_page_reader.dart`: loads a URL in a `HeadlessInAppWebView` (phone-sized, so BookMyShow serves the mobile layout) and runs injected JS.
  - **Date cells:** the smallest elements whose text matches `DAY DD MON`.
  - **Closed dates:** computed `cursor: not-allowed` (they're also grey). Class names are generated hashes, so don't rely on them.
  - **Year:** the page shows none, so it comes from the URL date, rolling over at January.
- `watch_state.dart`: one watch's status and log, saved as JSON through `SharedPreferencesAsync` under `watch_state:<id>`.
  - **Always use `SharedPreferencesAsync`, not the cached `SharedPreferences`:** the UI and service isolates must see each other's writes.
  - The service sends `'updated'` to the UI, and the UI re-reads the saved state.
  - "Seen" dates are a separate key per watch (`seen_open_dates:<id>`, `WatchStore.seenKeyFor`).
- `alert_notifier.dart`: notifications (`flutter_local_notifications`), usable from the service isolate. This package needs core library desugaring, which is turned on in `android/app/build.gradle.kts`.
  - `showBooking(alarm, ring:)` alerts per the watch's `AlertStyle`: a loud notification (`booking_open` channel) or **an alarm-clock-style alert** (`showAlarm`, requested by the user): alarm sound on the alarm volume, `FLAG_INSISTENT` so it rings until stopped, and a full-screen intent that opens `alarm_screen.dart` over the lock screen.
  - Android fixes a channel's sound when the channel is created, so **change the channel id (`booking_alarm_v1`) to change the sound**.
  - The alarm's details travel as the notification payload (`BookingAlarm`, including `watchId`). Its notification id is `BookingAlarm.idFor(watchId, dateKey)`, stable so the same opening never shows twice. `main.dart` shows the alarm screen, in that watch's look, from launch details or from a tap.
  - Problems (checks failing, stopped) use ordinary notifications.

- Screens: `home_screen.dart` (brand look: Start/Stop, the watch list, Add), `watch_detail_screen.dart` (one watch in its own look: status, dates, Check now, Test alert, alert style, look, remove), `add_watch_screen.dart` (a visible `InAppWebView` on BookMyShow; "Watch this page" is enabled on `/buytickets/ET…/yyyyMMdd` pages, reads suggestions with `page_info.dart`, then a confirm sheet). Shared widgets are in `lib/widgets/common.dart`; screens that show service data use its `ServiceUpdates` mixin.

### Look and branding

- **Per-watch theme:** each `WatchConfig` picks a `MovieTheme` by id from `kMovieThemes` (`lib/theme/movie_theme.dart`), a `ThemeExtension` read with `MovieTheme.of(context)`. `kCinemaTheme` (brand black and red, Manrope titles) is the default and the app's own look; the Dune watch uses `kDesertNightTheme` (Cinzel, drawn dunes). Use the theme's colours and `displayFont` in screens, never hard-coded colours or fonts. To add a look, add an entry to `kMovieThemes`.
- **Fonts:** Cinzel and Manrope are bundled **variable fonts**. Titles use `AppType.display(..., family: m.displayFont)`. Set weight with the `AppType` helpers (`lib/theme/app_theme.dart`), which use `FontVariation`; `FontWeight` alone has no effect on them.
- **Motion:** shared timings and widgets are in `lib/widgets/motion.dart` (`Reveal`, `Pressable`, `BreathingDot`). Keep animations small; the user asked for micro animations only.
- **Brand vs movie look:** the brand (red on black, `BrandColors` in `lib/widgets/logo.dart`) is **movie-neutral** and is used for the app icon, splash and header. Movie-specific looks (desert for Dune) stay in `MovieTheme`, on the watch and alarm screens only. Don't put movie motifs into the brand. The brand name always uses the `Wordmark` widget (bold lowercase Manrope, "me" in red), never Cinzel, which is a movie display font.
- **Logo:** a notification bell whose body is a cinema ticket (side notches and a tear line), drawn in code (`lib/widgets/logo.dart`). The app icon (including adaptive and monochrome), the splash images and the notification silhouette are **generated from it**. After changing the logo, run `flutter test tool/brand_assets_test.dart` to regenerate `android/app/src/main/res/**`. Don't edit those PNGs by hand.

URLs have the form `.../buytickets/ET00526290/yyyyMMdd`, optionally with a query that `WatchConfig.urlFor` keeps. The watcher opens the earliest seen date that hasn't passed, so the URL stays valid as days pass.
