<div align="center">

<img src="assets/images/hiemal-otaku-logo.png" alt="hiemal" width="440"/>

### black. white. posters do the talking.

**track what u watch. pick up where u left off. that's it.**

a calm, monochrome MyAnimeList client for anime & manga.
zero accent hues — the artwork brings every colour, hiemal keeps the room quiet.

[![Website](https://img.shields.io/badge/website-hiemal.vercel.app-black?style=flat-square)](https://hiemal.vercel.app/)
[![Flutter](https://img.shields.io/badge/built%20with-flutter-02569B?style=flat-square&logo=flutter&logoColor=white)](#)
[![License: GPL-3.0](https://img.shields.io/badge/license-GPL--3.0-black?style=flat-square)](/LICENSE)
[![Platform](https://img.shields.io/badge/platform-android-111111?style=flat-square)](#getting-started)
[![Version](https://img.shields.io/badge/version-0.1.1--alpha-2A2A2A?style=flat-square)](#getting-started)

🌐 **[hiemal.vercel.app](https://hiemal.vercel.app/)** · 📖 **[docs](https://hiemal.vercel.app/docs)**

<img src="store-assets/feature-graphic.png" alt="Hiemal — anime & manga, without the noise" width="640"/>

</div>

A community fork of [DailyAL](https://github.com/JICA98/DailyAL) by Jica98,
continued by Sneg. Unofficial — not affiliated with or endorsed by
MyAnimeList, and it does not use their logo.

---

## screenshots

![Hiemal home](screenshots/home.png)


<div align="center">
  <img src="store-assets/phone-01-home.png" width="23%" alt="this season, sorted — seasonal anime, rankings & news"/>
  <img src="store-assets/phone-02-detail.png" width="23%" alt="know before you start — scores, studios and reviews"/>
  <img src="store-assets/phone-03-profile.png" width="23%" alt="no account needed — your stats stay on this device"/>
  <img src="store-assets/phone-04-explore.png" width="23%" alt="one search, every answer — anime, manga, people, clubs"/>
  <br/>
  <img src="store-assets/phone-05-settings.png" width="23%" alt="set it once, forget it — dubs, tabs, themes, storage"/>
  <img src="store-assets/phone-06-forums.png" width="23%" alt="same show, same people — forums, clubs, episode threads"/>
  <img src="store-assets/phone-07-connect.png" width="23%" alt="your list, everywhere — connect myanimelist, sync stays optional"/>
</div>

<div align="center">
  <img src="trailer/hiemal-trailer.gif" alt="Hiemal trailer" width="640"/>
</div>

## features

- **seasonal, ranked, discovered** — seasonal anime with a pick-year-and-season flow, top rankings, news, animated genre boards, studios and recommendations. calendar keeps it quiet: time only when the episode number is unknown, countdown tucked inside its pill.
- **rich detail pages** — big poster, synopsis, episodes, characters & voice actors, videos, stats and forums. poster hero flights from the rails, with a tilt toward your thumb; edit panel tidied up.
- **your lists, your way** — inline episode/score editing, real sorting (popularity = actual member counts, asc/desc are true reverses), filters, custom home sections — reorder by drag handle or long press in settings, order persists — and bottom navigation.
- **new-episode alerts** — “Episode 12 of … is out” for your watching list: grouped digests, daily cap, quiet hours 23:00–08:00. never spammy.
- **random button** — slot-machine shuffle through your list.
- **search results that wrap** — titles wrap cleanly and sit right, nothing spills or clips.
- **no account needed** — local profile on your device, exportable anytime. MyAnimeList sync is optional.
- **friends, clubs & forums** — the MAL community, inside the app, with animated profile stats.
- **monochrome by design** — frost/black/greys only; depth is one grey step plus a hairline. springs, staggers and crossfades everywhere, smoother section transitions and rapid taps handled, reduced motion respected.
- **quiet frost touches** — a frost horse drifts behind Settings → About → Special Thanks, snowfall and stars and all. leave Settings untouched for 8 seconds and frost crystallisation creeps in; touch anything and it thaws.
- **android only (for now)** — built and tested on Android. the ios/desktop/web shells in the tree are untested and unsupported.

## getting started

Grab the latest **Android APK** from [Releases](../../releases/latest) and
install it — no API key or account needed to start browsing. Sign in with
MyAnimeList only if you want sync.

Build from source (Flutter SDK, pinned Android toolchain in `android/`:
Gradle 9.5, AGP 9.3, Kotlin 2.4, compileSdk 36, Java 17):

```bash
flutter pub get
flutter run -d <device>     # or: flutter emulators --launch <avd>
flutter build apk --release # release APK
flutter analyze             # must stay at 0 errors
flutter test
```

## under the hood

| area | where |
| --- | --- |
| design system | `lib/theme/design_system.dart`, `lib/widgets/hiemal/` |
| home / explore | `lib/pages/homepage.dart`, `lib/widgets/home/` |
| detail pages | `lib/screens/contentdetailedscreen.dart`, `lib/pages/animedetailed/` |
| local profile | `lib/util/local_profile_service.dart` |
| episode notifications | `lib/notifservice.dart`, `lib/util/episode_alert_planner.dart` |
| local API | `dal-api/` (in-process by default; `dal-rust-api/` is the optional deployment) |

Data sources: MyAnimeList API v2, Tenrai (`api.tenrai.org`) and LiveChart
(airing schedule). MAL credentials belong in the gitignored
`assets/local/env.local` — never commit secrets.

## contributing

Contributions are welcome — see [CONTRIBUTING.md](CONTRIBUTING.md) for setup
(including your own MAL client keys), checks and house rules. Everyone
follows the [code of conduct](CODE_OF_CONDUCT.md); security issues go
through [SECURITY.md](SECURITY.md), privately.

For any problem or question, contact me at
**[contact@sneg.dev](mailto:contact@sneg.dev)**.

## thanks ❤️

**DailyAL** for the road this fork grew from · **MyAnimeList** for the API ·
**Mochy** for design inspiration · the anime community for being amazing.

## license

MIT — see [LICENSE](/LICENSE). The original copyright notice is kept.

<p align="center"><picture><source media="(prefers-color-scheme: dark)" srcset="assets/images/sneg-signature-white.png"/><img src="assets/images/sneg-signature-black.png" alt="Sneg" width="180"/></picture></p>

posters carry the colour. hiemal carries the rest.
