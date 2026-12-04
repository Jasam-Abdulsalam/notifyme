# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

notifyme alerts you when movie ticket booking opens. The current version is a personal test, not meant to be public. It watches **Dune: Part Three (IMAX) at Broadway Cinemas, Coimbatore** on BookMyShow and sends an Android notification when a new date opens there. The watch is hard-coded in `app/lib/watch_config.dart` (`kDuneAtBroadway`). A later version may let users pick a district, theatre and movie.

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
- Keep the check interval gentle (currently 20 min, `checkEvery`).

## Architecture (`app/lib/`)

The checking runs in an **Android foreground service** (`flutter_foreground_task`). It shows a silent, low-importance notification and keeps running when the app is closed or the phone restarts. The UI is only a viewer.

- `watch_service.dart`: the service setup, with `startWatchTask` as its top-level entry point. The service runs in a **separate Dart isolate** from the UI. Its `TaskHandler` runs `Watcher.runCheck()` on start, when the UI sends `checkNowMessage`, and when a check is due. The service type is `specialUse` on purpose: `dataSync` has a 6-hour/day limit on Android 15+. The manifest declares the matching `<service>` and permissions.
- **Battery design: the service never keeps the phone awake** (`allowWakeLock: false`). The local plugin `packages/wake_alarm` (Kotlin) handles waking:
  - It sets a chained `setExactAndAllowWhileIdle` alarm every `checkEvery`.
  - Each alarm takes a partial wake lock (4-minute safety timeout) and schedules the next alarm.
  - The service's 30 s repeat tick only compares the clock with `_nextDue`, with a 2-minute early allowance so the alarm's wake-up isn't missed. When a check is due it runs it, then calls `WakeAlarm.releaseWakeLock()`.
  - While the phone sleeps the ticks pause; the alarm is what wakes it.
  - **Exact alarms need the "Alarms & reminders" permission** (Android 12+). Without it the plugin falls back to inexact alarms, which can be late.
  - Ready-made alarm packages were ruled out on purpose: `android_alarm_manager_plus` doesn't await async callbacks, so the phone can sleep mid-check.
- `watcher.dart`: what a single check does.
  1. Loads the buytickets page and reads the date strip.
  2. **First run:** records the currently open dates as "seen", with no alert.
  3. **Later runs:** for each newly open date, loads that date's page to confirm the theatre is listed, since the strip is city-wide. If confirmed, it alerts and marks the date seen; if not, it re-checks next time.
  4. **Block page:** stops checking.
  5. **3 failures in a row:** sends a warning notification.
- `bms_page_reader.dart`: loads a URL in a `HeadlessInAppWebView` (phone-sized, so BookMyShow serves the mobile layout) and runs injected JS.
  - **Date cells:** the smallest elements whose text matches `DAY DD MON`.
  - **Closed dates:** computed `cursor: not-allowed` (they're also grey). Class names are generated hashes, so don't rely on them.
  - **Year:** the page shows none, so it comes from the URL date, rolling over at January.
- `watch_state.dart`: the status and log, saved as JSON through `SharedPreferencesAsync`.
  - **Always use `SharedPreferencesAsync`, not the cached `SharedPreferences`:** the UI and service isolates must see each other's writes.
  - The service sends `'updated'` to the UI, and the UI re-reads the saved state.
  - "Seen" dates are a separate key (`seen_open_dates`) in `watcher.dart`.
- `alert_notifier.dart`: notifications (`flutter_local_notifications`), usable from the service isolate. This package needs core library desugaring, which is turned on in `android/app/build.gradle.kts`.
  - **A date opening triggers an alarm-clock-style alert** (`showAlarm`, requested by the user): alarm sound on the alarm volume, `FLAG_INSISTENT` so it rings until stopped, and a full-screen intent that opens `alarm_screen.dart` over the lock screen.
  - Android fixes a channel's sound when the channel is created, so **change the channel id (`booking_alarm_v1`) to change the sound**.
  - The alarm's details travel as the notification payload (`BookingAlarm`). `main.dart` shows the alarm screen from launch details or from a tap.
  - Problems (checks failing, stopped) use ordinary notifications.

### Look and branding

- **Per-movie theme:** each `WatchConfig` has a `MovieTheme` (`lib/theme/movie_theme.dart`), a `ThemeExtension` read with `MovieTheme.of(context)`. The Dune watch uses `kDesertNightTheme`. Use the theme's colours in screens, never hard-coded colours, so a future movie can have its own look.
- **Fonts:** Cinzel (titles) and Manrope (body) are bundled **variable fonts**. Set weight with the `AppType` helpers (`lib/theme/app_theme.dart`), which use `FontVariation`; `FontWeight` alone has no effect on them.
- **Motion:** shared timings and widgets are in `lib/widgets/motion.dart` (`Reveal`, `Pressable`, `BreathingDot`). Keep animations small; the user asked for micro animations only.
- **Brand vs movie look:** the brand (red on black, `BrandColors` in `lib/widgets/logo.dart`) is **movie-neutral** and is used for the app icon, splash and header. Movie-specific looks (desert for Dune) stay in `MovieTheme`, on the watch and alarm screens only. Don't put movie motifs into the brand. The brand name always uses the `Wordmark` widget (bold lowercase Manrope, "me" in red), never Cinzel, which is a movie display font.
- **Logo:** a notification bell whose body is a cinema ticket (side notches and a tear line), drawn in code (`lib/widgets/logo.dart`). The app icon (including adaptive and monochrome), the splash images and the notification silhouette are **generated from it**. After changing the logo, run `flutter test tool/brand_assets_test.dart` to regenerate `android/app/src/main/res/**`. Don't edit those PNGs by hand.

URLs have the form `.../buytickets/ET00526290/yyyyMMdd`. The watcher opens the earliest seen date that hasn't passed, so the URL stays valid as days pass.
