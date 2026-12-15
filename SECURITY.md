# security policy

## supported version

hiemal is `0.1.1-alpha` and still moving fast. Security fixes land on the
`master` branch; please reproduce issues there.

## reporting a vulnerability

Please report privately — **do not open a public issue** with exploit
details or secrets:

- GitHub: use **Security → "Report a vulnerability"** (private advisory)
  on this repository, or
- contact [@SnegOwo on GitHub](https://github.com/SnegOwo) privately, or
- email **[contact@sneg.dev](mailto:contact@sneg.dev)**.

You'll get an acknowledgement as soon as can be managed. Please give a
fix a reasonable chance to land before disclosing publicly.

## secrets & credentials

- MyAnimeList client id/secret belong in the gitignored `env.local`
  (next to `hiemal.exe`, `%APPDATA%\hiemal\`, or the repo root) — never in git.
- If you ever committed a secret by accident, treat it as compromised:
  rotate it in the MAL panel immediately, then tell us privately so the
  history can be cleaned.
- The app itself stores MAL tokens in secure storage on-device.
