<p align="center">
  <img src="assets/timer.svg" width="72" alt="Simmer logo">
</p>

<h1 align="center">Simmer</h1>

<p align="center">
  <strong>A free, offline cooking timer and multi-dish meal planner for iOS and Android.</strong>
</p>

<p align="center">
  <a href="https://github.com/madmax755/cooking-scheduler/actions/workflows/tests.yml"><img src="https://github.com/madmax755/cooking-scheduler/actions/workflows/tests.yml/badge.svg" alt="Tests CI"></a>
  <img src="https://img.shields.io/badge/platform-iOS%20%7C%20Android-28563f" alt="Platforms iOS and Android">
  <a href="https://simmer.maxkendall.com"><img src="https://img.shields.io/badge/website-Simmer-cf4324" alt="Simmer website"></a>
</p>

Pick a serving time and add your dishes. Simmer works backwards to build a step-by-step timeline for prep, preheating, cooking, temperature changes and resting. Start timers to schedule local reminders for the steps ahead.

## Screenshots

<p align="center">
  <a href="docs/screenshots/01-timeline.webp"><img src="docs/screenshots/01-timeline.webp" width="152" alt="Cooking chart showing oven preheating, prep, cooking and resting before a 6 PM serving time"></a>
  <a href="docs/screenshots/02-dishes.webp"><img src="docs/screenshots/02-dishes.webp" width="152" alt="Sunday Roast dish list with several dishes sharing a 200°C oven"></a>
  <a href="docs/screenshots/03-cooking.webp"><img src="docs/screenshots/03-cooking.webp" width="152" alt="Active cooking timeline with a countdown to putting the roast potatoes in the oven"></a>
  <a href="docs/screenshots/04-add-dish.webp"><img src="docs/screenshots/04-add-dish.webp" width="152" alt="Dish editor with the cooking method, temperature, prep, cook and rest times"></a>
  <a href="docs/screenshots/05-meals.webp"><img src="docs/screenshots/05-meals.webp" width="152" alt="My meals sheet listing saved menus and a button to create a new meal"></a>
</p>

## Why Simmer?

- **Start with serving time.** See when to start each dish and where the steps overlap.
- **Plan around your ovens.** Set the oven count, preheat time and time for temperature changes. Dishes at the same temperature can share an oven.
- **Follow the plan your way.** Switch between a chronological step list and an expandable chart with rows for ovens and dishes.
- **Get local step reminders.** Alerts work offline and can reach your lock screen. Steps due together share one alert, and **Stop timers** cancels pending alerts and unlocks editing.
- **Keep meals handy.** Simmer saves meals on your device. Try the editable Sunday Roast example and choose Celsius (°C) or Fahrenheit (°F).

## Get Simmer

- [Simmer website](https://simmer.maxkendall.com)
- [Download on the App Store](https://apps.apple.com/app/id6852441808) for iPhone and iPad (iOS or iPadOS 15.0 or later)
- [Release-signed Android APK (v1.0.1)](https://github.com/madmax755/cooking-scheduler/releases/download/v1.0.1/Simmer-1.0.1-release.apk) on [GitHub Releases](https://github.com/madmax755/cooking-scheduler/releases)
- **Google Play** · Closed testing

Simmer has no account, analytics, tracking or ads. Meals, settings and timer progress are stored on your device. See the [privacy policy](https://simmer.maxkendall.com/privacy).

## Plan dinner

1. Open the editable **Sunday Roast**, or tap the book icon to open **My meals** and choose **New meal**.
2. In **Settings**, set your oven count, preheat time, time for temperature changes and preferred units.
3. Add each dish with its cooking method and prep, cook and rest times. Choose **No cook** for prep-only dishes.
4. Use **Serve at** to pick a date and time, then review the **Timeline**. Choose **Start now** under **Serve at** to begin immediately and let Simmer calculate when to serve.
5. For a chosen serving time, tap **Start timers**. When prompted, allow notifications and, on Android, **Alarms & reminders**.

## Scheduling assumptions

- The planner works backwards from the serving deadline and tries up to 5,000 oven bookings to reduce waiting after dishes finish resting. A large menu may have a better arrangement.
- Check that dishes sharing an oven physically fit. Prep and non-oven appliances can overlap, so check that you have enough burners, equipment and hands.
- Use your own recipes' times and temperatures. The Sunday Roast example is illustrative.
- One meal can run at a time. On iOS, a meal can schedule up to 64 distinct future notification times.
- Device notification settings, power management and Focus modes can affect delivery. Use **Test notification** in **Settings** to check the sound, then try a short meal with the phone locked before relying on the alerts.

## Build from source

Use Flutter 3.50.4, the version pinned in CI. Android builds use SDK platform 37.0. iOS builds require Xcode on macOS.

```sh
flutter pub get --enforce-lockfile
flutter analyze --no-pub
flutter test --no-pub
flutter run
```

Build an installable Android APK with `flutter build apk --release`. Without a local signing configuration, it uses your Android debug key. Switching signing keys requires uninstalling the previous build, which removes local data.

Push a fresh stable `vX.Y.Z` tag from `main` to publish a GitHub Release, send the signed Android bundle to Google Play internal testing, and start the TestFlight upload. See the [release checklist](docs/releases.md) for version numbers, signing and store verification.

## Project layout

| Files | Role |
| --- | --- |
| [main.dart](lib/main.dart) | App entry point, home screen and meal and timer state |
| [model.dart](lib/model.dart), [schedule.dart](lib/schedule.dart), [format.dart](lib/format.dart) | Data models, scheduling, step instructions and the Sunday Roast example |
| [planner.dart](lib/planner.dart), [chart.dart](lib/chart.dart) | Dish cards, timeline list and expandable cooking chart |
| [editors.dart](lib/editors.dart), [design.dart](lib/design.dart) | Editing sheets, settings and shared styling |
| [book.dart](lib/book.dart) | Local storage for meals, settings and timer progress via `shared_preferences` |
| [alerts.dart](lib/alerts.dart) | Local notifications and permissions via `flutter_local_notifications` and `timezone` |
| [site/](site/) | Static Simmer website and privacy policy |

## Credits

- [DM Sans](assets/fonts/DMSans-LICENSE.txt) and [Fraunces](assets/fonts/Fraunces-LICENSE.txt) are bundled under the SIL Open Font License.
- The [dish illustration sheet](assets/dishes.png) was made with the built-in image generation tool. See the [illustration prompt](docs/artwork.md).
- The release helpers under `tool/` and workflow conventions were adapted from [Fall Line](https://github.com/madmax755/fall-line). See the [license for the adapted tooling](tool/LICENSE).
