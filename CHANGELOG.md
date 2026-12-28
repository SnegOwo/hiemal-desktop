# Changelog

Desktop release notes for Hiemal. Versions follow `pubspec.yaml`; the `+N`
build number identifies a local build. For history before the Hiemal rename,
see the upstream [DailyAL](https://github.com/JICA98/DailyAL) project.

## 0.1.0-lambda - 2026-12-28

The BLACK ICE one. Hiemal stops being a phone app in a big window.

### Added

- **Frozen over.** The first launch is a sheet of black ice. Break it.
- **A real sidebar.** Names next to the icons, what you're watching under them,
  and it stays when you open a title. Ctrl+B folds it down to icons.
- **Ctrl+K, from anywhere.** Anime, manga and pages as you type. Arrows and
  Enter do the rest.
- **Keep watching.** Home opens on the show you're in the middle of, on its own
  artwork, with the next episode one click away. Clicked too fast? Undo.
- **AniList.** Sign in with it, with MyAnimeList, or with both. Lists, scores,
  progress, stats: all of it. With both, every change goes to both, and where
  they differ you are asked before anything is merged. Switching from one to the
  other breaks the window.
- **A tray panel worth opening.** Click the icon: the show you're on, the next
  episode, the rest of your list. Double-click opens Hiemal, right-click has the
  episodes too.
- **About is a slab of black ice** with the logo frozen in it. Move the light.
- **Somebody lives in the sidebar.** A snowman. It watches along, and earns
  clothes for the episodes you see together. Poke it, pick it up, drop it from
  too high. It sleeps at night, says hello, and knows when it's New Year, or
  your birthday. You can send it outside in About, but why.
- **Dig one up.** Can't pick? Something from your plan to watch is frozen in a
  block. Hit it three times. Short, long or a film, if the evening has limits.
  It's in Explore, and in Ctrl+K.
- **Your year in ice.** From mid December to the end of January, Home has your
  year frozen in a block. Break it and every poster of the year takes off: they
  fly into the number, pile up by month and by score, carry your favourites onto
  the podium under fireworks, and freeze into one snow crystal. Press to scatter
  them, drag to look around, point at one to see what it is. The crystal is
  yours to keep. After that, ask Ctrl+K for "my year".
- **Everything moves.** Posters tip up out of the page in a wave, sections glide
  the way you went, the icon you pick jumps, and Home turns its poster over for
  the next show. Less of it if Windows asks for less.
- **Seasons have weather.** Explore opens on snow, petals, sun and falling
  leaves. One click and you're in that season.
- **Finishing a show is a moment.** The poster, the hours you gave it, and a
  score in one click. Expect comments. Then dig up the next one.
- Shows on hold frost over in your list. Dropped ones are cracked. Your pointer
  clears both.
- Ask Ctrl+K for a blizzard.
- **A calendar worth checking.** Your week side by side, the next episode on its
  own colour counting down the seconds, and a line where now is. Flip through
  weeks, or switch to everything that airs, day by day. Between seasons it
  looks ahead to what comes back next.
- Ctrl+1 to Ctrl+7 for the sections, Ctrl+comma for settings, and the back
  button on your mouse goes back.
- A few cracks for whoever pokes at the ice.
- An installer, next to the zip. No administrator needed.

### Changed

- Posters are just posters. Title and scores sit under them, and the edit
  button waits for your pointer.
- A title's page is one page now, not two panes.
- Your list keeps the switch and the status tabs on one line, and fits more
  posters as the window grows. Sizes you set yourself are left alone.
- Posters lean towards your pointer.
- Settings are grouped, open on About, and glide from one to the next.
- **The wheel glides, everywhere.** It used to on some pages and jump on the
  others.
- **A profile that is yours.** What you scored highest across the top, your list
  in numbers instead of boxes, and one bar for how it stands. It scrolls as one
  page.
- Flat panels. The grey fades and glows are gone, and artwork is shown as it is,
  on a plain field of its own colour.
- Pages you open have one back button, not two.
- Leave it open for days: the calendar and what you're watching catch up when you
  come back.
- Update notices can carry the name of the release.

### Fixed

- The snow stops falling while you're in another app, so it stops using your
  processor too.
- Shows you've finished don't come up as the next thing to watch.
- Opening Hiemal while it's in the tray brings it back instead of starting it
  twice, on the page you left.
- The tray panel sits next to the tray, wherever your taskbar is.
- No more blank window while it starts.
- Starts on a PC without Microsoft's C++ runtime: it comes with the app now.
- Signing out stays signed out.

## 0.0.2-lambda - 2026-12-18

### Added

- **Live search suggestions**: after two characters, live anime and manga
  results appear with poster, title and category. Selecting a row opens the
  title; submitting still opens the full search.
- **Monthly watch panel**: Profile -> Stats now has a 12-month timeline for
  anime or manga, with the selected month's episode or chapter total and top
  title. It sits below the hero stat numbers. Wide cards use a two-panel
  layout with the month summary beside the 12-month bar strip.
- **Profile skeletons**: the profile stats, monthly card and insight sections
  load with shapes that match their final layout instead of spinners.
- **Calendar skeleton**: the schedule loads behind a shimmering skeleton made
  of filter chips, day headings and poster cards, then blurs into the real
  schedule.

### Changed

- **Section switching** now keeps each visited section mounted once. Switching
  is a quick fade and slide with no second page copy and no full-window blur,
  so entrance animations no longer replay and the switch stays responsive.
- **Page transitions** use a rounded card reveal with fade, drift and scale
  instead of a full-screen blur.
- **Anime/manga switch** glides between its two halves instead of swapping
  backgrounds.
- **Anime and manga loading** uses poster-shaped skeletons for every card
  style, and the first list load mirrors the configured grid or list layout.
- **Profile** tint and layers: the Set Background pill is a compact centred
  glass pill, the profile tab strip is a frosted bar, and the banner and title
  fade/blur/scale in.
- **Profile background**: the art-driven wash was removed. The wide desktop
  profile paints its own opaque, static frost and snow canvas instead of
  exposing the app-wide moving backdrop while sections switch.
- **Calendar** rows are poster cards with episode/time, countdown and
  add-to-calendar; filter chips animate when selected.
- **Rail**: one shared rounded rime marker glides across the main list and the
  pinned Profile/Settings rows, with no separate per-list fade and no icon pop;
  hover is a quieter step below selection. Collapsing now blurs, fades and
  swishes the whole rail away, leaving a small edge handle; the restore button
  brings the full rail back with the same transition.
- Visited sections are always kept alive; the old "Keep pages in memory"
  setting and its row are gone (the stored field is kept only so older
  preferences still load).

### Fixed

- Removed the duplicated rail icon ghost during selection.
- Removed the doubled page-entrance motion on section switches.
- Stopped the profile background from overlapping the app-wide moving layer
  during section switches by giving the profile a self-contained canvas.
- Hiding the sidebar now actually removes it; the compact rail no longer
  lingers behind with icons.
- Fixed the monthly-card bar column overflow at narrow widths.
- Fixed the monthly card's favourite caption punctuation.
- Closed the wide-profile stats gap by balancing the playing-chart row and
  keeping the Media legend beside the donut at every wide width.

### Under the hood

- Section stack lives in `lib/widgets/hiemal/home_tab_stack.dart`.
- Skeleton helpers are shared through `lib/widgets/loading/skeleton.dart`
  and `lib/widgets/hiemal/skeleton.dart`.
- Sidebar selection uses a rail-wide measured marker; HomeScreen hides/reveals
  the rail with a custom size, fade, blur and slide switcher.
- `flutter analyze` must stay at 0 errors; the app keeps the monochrome design
  tokens in `lib/theme/design_system.dart`.

## 0.0.1-lambda - 2026-12-16

First public desktop preview for Windows x64. See the git history and the
release page for this version's notes.
