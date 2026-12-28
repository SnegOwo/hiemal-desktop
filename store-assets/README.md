# hiemal — store assets

Finished promotional images for the store listings and README.
Every screen is a real app capture framed in a rounded desktop window on a
flat `#111111` background.

## Files

| File | Size | Screen |
| --- | --- | --- |
| `desktop-01-home.png` | 1600x900 | home: news and popular anime |
| `desktop-02-detail.png` | 1600x900 | anime detail |
| `desktop-03-calendar.png` | 1600x900 | airing calendar with countdowns |
| `desktop-04-explore.png` | 1600x900 | explore: categories, genres, ranking |
| `desktop-06-dig.png` | 1424x890 | dig one up: a show from plan to watch, in ice |
| `desktop-07-year.png` | 1424x890 | your year in ice: the posters around the year |
| `desktop-08-profile.png` | 1424x890 | profile: the shelf and the numbers |
| `desktop-05-settings.png` | 1600x900 | settings: theme, notifications, preferences |
| `feature-graphic.png` | 1024x500 | wordmark left, app window bleeding off right |
| `feature-graphic-black-ice.webp` | 1280x640 | 0.1.0 cover: the ice over the app breaks and freezes again |
| `feature-graphic-black-ice.png` | 1280x640 | one moment of it, for the social preview |

## Captions

1. **this season, sorted** — airing now, ranked by score
2. **know before you start** — scores, studios and reviews
3. **never miss an episode** — airing calendar with countdowns
4. **one search, every answer** — anime, manga, people, clubs
5. **set it once, forget it** — dubs, tabs, themes, storage

Feature graphic: `hiemal` / *anime & manga, without the noise.* / seasonal ·
rankings · lists · forums.

## Rebuild

Captures are 1600x900 window screenshots. Then:

    python store-assets/build.py

Backgrounds are flat `#111111`; no gradients, no accent colour. Posters supply
the only colour.
