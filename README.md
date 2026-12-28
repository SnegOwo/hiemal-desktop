<div align="center">

<img src="assets/images/hiemal-otaku-logo.png" alt="hiemal" width="440"/>

### black. white. posters do the talking.

**track what u watch. pick up where u left off. that's it.**

a calm, monochrome MyAnimeList and AniList client for anime & manga, on your desktop.
zero accent hues — the artwork brings every colour, hiemal keeps the room quiet.

<p>
  <img alt="you are here: desktop (Windows)" src="https://img.shields.io/badge/you_are_here-desktop_%28Windows%29-7C5CFF?style=for-the-badge"/>
  <a href="https://github.com/SnegOwo/hiemal"><img alt="android version" src="https://img.shields.io/badge/android_version-hiemal-3DDC84?style=for-the-badge&logo=android&logoColor=white"/></a>
</p>

[![Website](https://img.shields.io/badge/website-hiemal.vercel.app-black?style=flat-square)](https://hiemal.vercel.app/)
[![Flutter](https://img.shields.io/badge/built%20with-flutter-02569B?style=flat-square&logo=flutter&logoColor=white)](#)
[![License: MIT](https://img.shields.io/badge/license-MIT-black?style=flat-square)](/LICENSE)
[![Platform](https://img.shields.io/badge/platform-windows%20desktop-111111?style=flat-square)](#getting-started)
[![Version](https://img.shields.io/badge/version-0.1.0--lambda%20BLACK%20ICE-2A2A2A?style=flat-square)](#getting-started)

🌐 **[hiemal.vercel.app](https://hiemal.vercel.app/)** · 📖 **[docs](https://hiemal.vercel.app/docs)** · 📱 **[android app](https://github.com/SnegOwo/hiemal)** · 📝 **[changelog](CHANGELOG.md)**

<img src="store-assets/feature-graphic-black-ice.webp" alt="hiemal 0.1.0-lambda, the BLACK ICE edition: three clicks break the ice over the app" width="800"/>

</div>

The desktop version of **[hiemal](https://github.com/SnegOwo/hiemal)** for Android:
a community fork of [DailyAL](https://github.com/JICA98/DailyAL) by Jica98,
continued by Sneg. Unofficial — not affiliated with or endorsed by
MyAnimeList, and it does not use their logo.

---

## screenshots

![Hiemal home](store-assets/desktop-01-home.png)

![Hiemal detail](store-assets/desktop-02-detail.png)

![Hiemal profile](store-assets/desktop-08-profile.png)

![Hiemal calendar](store-assets/desktop-03-calendar.png)

![Hiemal explore](store-assets/desktop-04-explore.png)

![Hiemal dig one up](store-assets/desktop-06-dig.png)

![Hiemal your year in ice](store-assets/desktop-07-year.png)

![Hiemal settings](store-assets/desktop-05-settings.png)

## features

- **somebody lives in the sidebar** - a snowman. watches along, earns clothes, has opinions. pick it up. don't drop it.
- **dig one up** - can't choose? something from your plan to watch is frozen in a block. hit it three times.
- **ice all the way down** - shows on hold frost over in your list, dropped ones are cracked. ctrl+k, ` - in december your year is frozen on home. break it, walk through it, keep the picture.
- **finishing a show is a moment** - the poster, the hours, a score in one click, and what's next.
- **seasonal, ranked, discovered** - four seasons with their own weather, one click each, top rankings, news, animated genre boards, studios and recommendations.
- **ctrl+k, from anywhere** - any anime, manga or page, as you type, without touching the mouse.
- **keep watching** - home opens on the show you're in the middle of, next episode one click away, with an undo.
- **a calendar worth checking** - your week side by side, a live countdown to the next episode, or everything that airs, day by day. add-to-calendar too.
- **rich detail pages** - artwork across the top, then synopsis, episodes, characters & voice actors, videos, stats and forums on one page.
- **a profile that's yours** - what you scored highest across the top, your list in numbers, one bar for how it stands, and a monthly look back.
- **a sidebar that stays** - sections and what you're watching, always there, even inside a title. ctrl+b folds it down to icons.
- **myanimelist, anilist, or both** - connect either one. connect both and every change goes to both.
- **a tray panel** - click the icon for the show you're on and the next episode, without opening the app.
- **your lists, your way** — inline episode/score editing, real sorting (popularity = actual member counts, asc/desc are true reverses), filters, custom home sections — reorder by drag handle or long press in settings, order persists — and side navigation.
- **new-episode alerts** — “Episode 12 of … is out” for your watching list: grouped digests, daily cap, quiet hours 23:00–08:00. never spammy.
- **random button** — slot-machine shuffle through your list.
- **search results that wrap** — titles wrap cleanly and sit right, nothing spills or clips.
- **no account needed** — local profile on your device, exportable anytime. MyAnimeList and AniList are optional.
- **friends, clubs & forums** — the MAL community, inside the app, with animated profile stats.
- **monochrome by design** — frost/black/greys only; depth is one grey step plus a hairline. springs, staggers and crossfades everywhere; visited sections stay alive so switching never replays an entrance, rapid taps are handled, reduced motion is respected.
- **quiet frost touches** — a frost horse drifts behind Settings → About → Special Thanks, snowfall and stars and all. leave Settings untouched for 8 seconds and frost crystallisation creeps in; touch anything and it thaws.
- **windows desktop** — built and tested on Windows. the mobile app lives in the [hiemal Android repo](https://github.com/SnegOwo/hiemal).

## getting started

Grab the latest **Windows build** from
[Releases](https://github.com/SnegOwo/hiemal-desktop/releases/latest): the
`-setup.exe` installs it for you without asking for an administrator, the
`.zip` runs from any folder. Or build from source (Flutter SDK plus Visual Studio 2022 with the “Desktop development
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
| window, sidebar, ctrl+k, black ice | `lib/widgets/shell/` |
| home / explore | `lib/pages/homepage.dart`, `lib/widgets/home/` |
| detail pages | `lib/screens/contentdetailedscreen.dart`, `lib/pages/animedetailed/` |
| local profile | `lib/util/local_profile_service.dart` |
| episode notifications | `lib/notifservice.dart`, `lib/util/episode_alert_planner.dart` |
| windows shell | `windows/` |
| local API | `hiemal-api/` (runs in-process) |

Data sources: MyAnimeList API v2, AniList GraphQL, Tenrai (`api.tenrai.org`) and LiveChart
(airing schedule). MAL credentials belong in the gitignored `env.local`
(next to `hiemal.exe`, `%APPDATA%\hiemal\`, or the repo root) - never commit
secrets.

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

MIT — see [LICENSE](/LICENSE). DailyAL's original MIT notice is kept in [NOTICE](NOTICE).

<p align="center"><picture><source media="(prefers-color-scheme: dark)" srcset="assets/images/sneg-signature-white.png"/><img src="assets/images/sneg-signature-black.png" alt="Sneg" width="180"/></picture></p>

posters carry the colour. hiemal carries the rest.
