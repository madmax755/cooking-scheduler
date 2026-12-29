# Agent instructions

Guidance for coding agents working in `madmax755/cooking-scheduler` (Simmer).

## Toolchain
- **Flutter / Android:** if `flutter`, `java`, or `ANDROID_HOME` are missing from `PATH`, run `source ~/sdks/env.sh` first (`~/sdks/flutter`, `~/sdks/java`, `~/sdks/android`).
- **iOS builds:** run on GitHub Actions (`ios*.yml`), not on Linux.
- Always work in a dedicated git worktree on a feature branch from `origin/main` and open a PR.

## Commands
```bash
flutter pub get --enforce-lockfile
flutter analyze --no-pub
flutter test --no-pub
flutter build apk --release
```
- Run `flutter analyze --no-pub` and relevant tests before pushing. Avoid high test sharding (`--concurrency=2` max) on constrained hosts.
- Note on signing: without a local signing configuration, `flutter build apk --release` falls back to the debug key (which requires uninstalling prior release-signed installs on a phone).

## Public website (`site/`)
- Plain static files served at `https://simmer.maxkendall.com`.
- Cloudflare caches `/styles.css` (`max-age=1800`) while HTML is dynamic — keep a content-hash query string (`?v=<sha256-prefix>`) on stylesheet links when editing CSS so updates take effect immediately.
- Verify responsive layout at narrow mobile widths (320/360/390px) and desktop widths before opening PRs.

## Hygiene
- Never commit signing keys, credentials, or build artifacts.
