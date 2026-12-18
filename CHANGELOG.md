# Changelog

Desktop release notes for Hiemal. Versions follow `pubspec.yaml`; the `+N`
build number identifies a local build. For history before the Hiemal rename,
see the upstream [DailyAL](https://github.com/JICA98/DailyAL) project.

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
