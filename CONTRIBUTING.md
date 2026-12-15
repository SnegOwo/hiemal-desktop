# contributing to hiemal ❄️

thanks for wanting to help. hiemal is a small, focused app — contributions
that keep it calm, fast and monochrome are very welcome.

## before u start

- **Flutter SDK** with the pinned Android toolchain in `android/`
  (Gradle 9.5, AGP 9.3, Kotlin 2.4, compileSdk 36, Java 17).
  `versions` at the repo root lists the exact Flutter/Rust versions.
- On Windows, enable Developer Mode for plugin symlinks:
  `start ms-settings:developers`

## run it locally

```bash
flutter pub get
flutter run -d <device>     # or: flutter emulators --launch <avd>
```

No account or API key is needed to browse or use a local profile.
For MyAnimeList sync/search you need your own MAL panel app credentials:

```text
# create these gitignored files with your own keys
# (copy assets/env.example):
# assets/n8TN5qDG22PAuP50Il   (bundled env, listed in pubspec assets)
# assets/local/env.local      (optional override, takes precedence)
MAL_CLIENT_ID=<yours>
MAL_CLIENT_SECRET=<yours>
```

Never commit these files or any other secret — they are gitignored on purpose.

## checks before opening a PR

```bash
flutter analyze   # must stay at 0 errors
flutter test      # full suite must pass
```

## house rules

- **Read the surrounding code first** and match its style. Small, focused
  diffs win over rewrites.
- **Design system:** monochrome only (frost/drift/snowbank/rime/glacier).
  No accent hues, no decorative gradients, no shadows except the bottom
  pill's. Posters are the only colour. Tokens live in
  `lib/theme/design_system.dart` — screens read tokens, never raw hex.
- **Motion:** springs/opacity/transform only, reduced-motion respected,
  no new looping animations without a reason.
- **UI changes need evidence:** include a before/after screenshot or a
  short screen recording in the PR.
- **Localization:** English copy goes in `lib/l10n/intl_en.arb`, then
  regenerate (`intl generate`). Other locales can stay untouched.
- Keep the MIT license + original copyright notice. No upstream
  hosting/update links from the original project.

## opening a PR

1. Branch from `main`, keep the change focused.
2. Fill in the PR template (what changed, how you verified it).
3. CI should be green: analyze + tests.

## reporting bugs

Open an issue with steps to reproduce, expected vs actual behavior, and a
screenshot/video when it helps. For anything security-sensitive, see
[SECURITY.md](SECURITY.md) instead — don't post secrets in public issues.

Everyone here follows the [code of conduct](CODE_OF_CONDUCT.md). Be kind. ❄️
