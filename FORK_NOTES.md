# Fork notes

Desktop version: this repository is the Windows desktop build; the Android app lives at https://github.com/SnegOwo/hiemal. Android/APK references below belong to that repo.

Local fork of [DailyAL](https://github.com/JICA98/DailyAL) by Sneg.
MIT project; upstream DailyAL's MIT notice (Jica98, Sneg) is kept verbatim in `NOTICE`.

Base: the current `psycho` branch, plus the unmerged upstream PR #112
("Stability and performance fixes, Tenrai replaces Jikan, desktop UX"),
merged locally as the starting point.

## Environment limit

Flutter/Dart SDK is not installed on this machine, so nothing here was
compiled or run. Changes are code-reviewed only. Run before shipping:

```
flutter pub get
flutter analyze
flutter test
```

## Issues

| # | Title | Status |
|---|-------|--------|
| 81 | Typo "Top Manga Bypopularity" | Fixed by the merged PR (English ARB). Other locales are community translations. |
| 99 | Startup page not changing | Fixed: the preference was only applied when the widget map changed; phones kept the deprecated default 0. Now applied once after screen size is known (`lib/screens/homescreen.dart`). |
| 87 | Finish date not auto-filled | Fixed: completing by episode count now sends `finish_date` when `autoAddStartEndDate` is on (`lib/widgets/user/contenteditwidget.dart`). |
| 93 | Studios/producers filter not updated | Fixed: unknown studio no longer sends an invalid studio filter; it falls back to a text search (`lib/screens/moreinfo.dart`). |
| 33 | App doesn't open from MAL links | Improved: `pathPrefix` instead of `pathPattern`, `www.myanimelist.net` added, MAL URLs without a title segment no longer throw (`AndroidManifest.xml`, `lib/util/pathutils.dart`). Android 12+ still requires the user to allow the app for unverified web links. |
| 100 | Not responding after back press from edit screen | Fixed: the edit panel only registers a back handler while the advanced edit view is open, removing nested back handlers (`lib/widgets/user/contenteditwidget.dart`). |
| 106 | Character/person pages sometimes fail | Fixed: falls back to the external API when the local DAL API has no entry (`lib/api/dalapi.dart`). |
| 110 | Decorative graphic exposes contentDescription | Fixed: intro logo excluded from semantics (`lib/screens/intro/introscreen.dart`). Only this decorative element could be identified; more need a device + screen reader. |
| 46 | User list on home ignores list sorting | Fixed: home user list now uses the saved anime/manga list sort (`lib/util/homepageutils.dart`). |
| 96 | Manga sorting broken | Partly fixed: manga title and manga start date sort keys were missing (`lib/widgets/listsortfilter.dart`). The scroll-loop/crash part is not reproducible without a device. |
| 37, 101, 104, 109 | Notifications: dropped/removed shows, repeats, calendar empty | Fixed as one root cause: alerts are now rebuilt from the real Watching/Plan to Watch lists (not the current season), and alerts for shows that left those lists are cancelled (`lib/notifservice.dart`, `lib/widgets/home/anime_calendar.dart`). Takes effect on the next scheduling run. |
| 84 | Crashes / delisted from Google Play | Not code-fixable here: needs the original signing key and Play account. The merged PR's stability fixes may help the crash part. |
| 98 | Cannot update over the old app | Not code-fixable here: it is caused by a signing key / applicationId mismatch between releases. A fork with its own applicationId cannot update the old app either; users must reinstall once. |
| 91 | Manga statistics empty | Open: there is no manga statistics model or widget (only `AnimeStatistics`); needs data-source + UI work. |
| 66 | Seasonal filters applied to all seasons | Open: feature request, not implemented. |
| 111 | Filter list by my score | Open: sorting by my score exists; the filter does not. |
| 67 | Search results don't show list status | Open: search results carry no `my_list_status`; needs matching against the user's list cache. |

## Backend independence

Stripped completely (nothing from the old DailyAL deployment is contacted):

- Server config is bundled: `assets/serverConfig.json` (read with `rootBundle`).
  The upstream config host and `APP_CONFIG_URL` are no longer used.
- No update check / changelog fetch from the upstream GitHub repo.
- No upstream-hosted images: ranking/genre cards render without remote art.
- No store, Discord, Telegram, Ko-fi or Buy-Me-a-Coffee links.
- No dub-info or top-character datasets from other GitHub projects
  (`DubInfoManager` / `TopCharactersManager` are local no-ops now).
- The default backend URL is `http://127.0.0.1:8080` (edit
  `assets/serverConfig.json` for a phone: use your machine's LAN IP).

Third-party data sources kept on purpose:

1. **Tenrai** - MAL data that the MAL API does not provide (search shapes,
   users, videos, statistics, character/person detail).
2. **LiveChart** (`dal-api/lib/handlers/handler_core.dart:394`) - airing
   schedule timestamps used by episode alerts and the calendar.

Everything else talks only to MyAnimeList or the local `dal-api` server.

## MAL app registration (login shows "Hiemal")

The bundled MAL client id is Hiemal's own **public** app (App Type `other`), so
login works out of the box, the consent screen says "Hiemal", and no client
secret exists anywhere. To use your own registration instead:

1. On myanimelist.net, open your API panel (`panel.php?go=api`) and create
   an application named **Hiemal**, App Type `other` (public — no secret), with
   TWO redirect URIs (one per line, keep the existing localhost line):
   `http://localhost:8585/callback` (desktop/web, `CredMal.registeredRedirectUri`)
   and `com.sneg.hiemal://login-callback` (mobile, `CredMal.mobileRedirectUri`).
2. Copy the new client_id into `env.local` (gitignored,
   never commit it), next to `hiemal.exe`, in `%APPDATA%\hiemal\` or the repo root:

   ```
   MAL_CLIENT_ID=<yours>
   ```

3. Rebuild/restart the app (`flutter run` or a new Windows build): at startup
   hiemal reads `env.local` from disk and the first existing file wins
   (next to `hiemal.exe`, `%APPDATA%\hiemal\`, or the working directory).
   Nothing is bundled with the app, so without one of those files there
   are no MAL credentials.

## Rename

Applied (Hiemal by Sneg):

- Dart package `dailyanimelist` -> `hiemal` (all imports updated).
- Android `applicationId` / namespace, iOS/macOS bundle ids, Linux application id
  and Windows metadata: `com.sneg.hiemal` (Android `applicationId` was
  `io.github.jica98`, namespace was `com.teen.dailyanimelist`).
- Login redirect scheme: `com.teen.dailyanimelist` -> `com.sneg.hiemal`. The
  MAL API app registration must use the new redirect URI.
- Display names, window titles, web manifest, desktop entry, MSIX identity,
  release artifact names: Hiemal.
- Stale checked-in native build cache `android/app/.cxx` removed.

`flutter analyze`: 0 errors. `flutter pub get` needs Windows Developer Mode for
plugin symlinks (`start ms-settings:developers`); analysis works without it.
