<div align="center">

<img src="assets/images/hiemal-otaku-logo.png" alt="hiemal" width="440"/>

### black. white. posters do the talking.

**track what u watch. pick up where u left off. that's it.**

a calm, monochrome MyAnimeList client for anime & manga, on your desktop.
zero accent hues — the artwork brings every colour, hiemal keeps the room quiet.

<p>
  <img alt="you are here: desktop (Windows)" src="https://img.shields.io/badge/you_are_here-desktop_%28Windows%29-7C5CFF?style=for-the-badge"/>
  <a href="https://github.com/SnegOwo/hiemal"><img alt="android version" src="https://img.shields.io/badge/android_version-hiemal-3DDC84?style=for-the-badge&logo=android&logoColor=white"/></a>
</p>

[![Website](https://img.shields.io/badge/website-hiemal.vercel.app-black?style=flat-square)](https://hiemal.vercel.app/)
[![Flutter](https://img.shields.io/badge/built%20with-flutter-02569B?style=flat-square&logo=flutter&logoColor=white)](#)
[![License: GPL-3.0](https://img.shields.io/badge/license-GPL--3.0-black?style=flat-square)](/LICENSE)
[![Platform](https://img.shields.io/badge/platform-windows%20desktop-111111?style=flat-square)](#getting-started)
[![Version](https://img.shields.io/badge/version-0.1.1--alpha-2A2A2A?style=flat-square)](#getting-started)

🌐 **[hiemal.vercel.app](https://hiemal.vercel.app/)** · 📖 **[docs](https://hiemal.vercel.app/docs)** · 📱 **[android app](https://github.com/SnegOwo/hiemal)**

<img src="store-assets/feature-graphic.png" alt="Hiemal — anime & manga, without the noise" width="640"/>

</div>

The desktop version of **[hiemal](https://github.com/SnegOwo/hiemal)** for Android:
a community fork of [DailyAL](https://github.com/JICA98/DailyAL) by Jica98,
continued by Sneg. Unofficial — not affiliated with or endorsed by
MyAnimeList, and it does not use their logo.

---

## screenshots

![Hiemal home](store-assets/desktop-01-home.png)

![Hiemal detail](store-assets/desktop-02-detail.png)

![Hiemal calendar](store-assets/desktop-03-calendar.png)

![Hiemal explore](store-assets/desktop-04-explore.png)

![Hiemal settings](store-assets/desktop-05-settings.png)

## features

- **seasonal, ranked, discovered** — seasonal anime with a pick-year-and-season flow, top rankings, news, animated genre boards, studios and recommendations. calendar keeps it quiet: time only when the episode number is unknown, countdown tucked inside its pill.
- **rich detail pages** — big poster, synopsis, episodes, characters & voice actors, videos, stats and forums. poster hero flights from the rails; edit panel tidied up.
- **your lists, your way** — inline episode/score editing, real sorting (popularity = actual member counts, asc/desc are true reverses), filters, custom home sections — reorder by drag handle or long press in settings, order persists — and side navigation.
- **new-episode alerts** — “Episode 12 of … is out” for your watching list: grouped digests, daily cap, quiet hours 23:00–08:00. never spammy.
- **random button** — slot-machine shuffle through your list.
- **search results that wrap** — titles wrap cleanly and sit right, nothing spills or clips.
- **no account needed** — local profile on your device, exportable anytime. MyAnimeList sync is optional.
- **friends, clubs & forums** — the MAL community, inside the app, with animated profile stats.
- **monochrome by design** — frost/black/greys only; depth is one grey step plus a hairline. springs, staggers and crossfades everywhere, smoother section transitions and rapid taps handled, reduced motion respected.
- **quiet frost touches** — a frost horse drifts behind Settings → About → Special Thanks, snowfall and stars and all. leave Settings untouched for 8 seconds and frost crystallisation creeps in; touch anything and it thaws.
- **windows desktop** — built and tested on Windows. the mobile app lives in the [hiemal Android repo](https://github.com/SnegOwo/hiemal).

## getting started

Grab the latest **Windows build** from [Releases](../../releases/latest), or build
from source (Flutter SDK plus Visual Studio 2022 with the “Desktop development
with C++” workload):

```bash
flutter pub get
flutter run -d windows      # or: flutter build windows --release
flutter analyze            # must stay at 0 errors
flutter test
```

Looking for the phone app? It is in the
**[hiemal Android repo](https://github.com/SnegOwo/hiemal)**.

## under the hood

| area | where |
| --- | --- |
| design system | `lib/theme/design_system.dart`, `lib/widgets/hiemal/` |
| home / explore | `lib/pages/homepage.dart`, `lib/widgets/home/` |
| detail pages | `lib/screens/contentdetailedscreen.dart`, `lib/pages/animedetailed/` |
| local profile | `lib/util/local_profile_service.dart` |
| episode notifications | `lib/notifservice.dart`, `lib/util/episode_alert_planner.dart` |
| windows shell | `windows/` |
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

GPL-3.0 - see [LICENSE](/LICENSE). DailyAL's original MIT notice is kept in [NOTICE](NOTICE).

<p align="center"><picture><source media="(prefers-color-scheme: dark)" srcset="assets/images/sneg-signature-white.png"/><img src="assets/images/sneg-signature-black.png" alt="Sneg" width="180"/></picture></p>

posters carry the colour. hiemal carries the rest.
